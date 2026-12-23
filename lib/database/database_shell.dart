
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:yuan/database/account/account_db.dart';
import 'package:yuan/database/ledger/az_db.dart';
import 'package:yuan/database/ledger/az_entry_type.dart';
import 'package:yuan/database/db_module.dart';
import 'package:yuan/database/category/category_db.dart';
import 'package:yuan/database/flow/flow_db.dart';
import 'package:yuan/database/user/user_db.dart';

/// 数据库服务：只负责建库建表，不存任何业务表。
///
/// ══════════════════════════════════════════════════════════════════
/// 【建表装配：只走 onCreate，不走 update】
/// ══════════════════════════════════════════════════════════════════
/// 此前每加一张新业务表都要在 `_onUpgrade` 手写一段逐版本补建，
/// 那条路径有四个问题：两条真源会漂移、发布后全是死代码、建表/灌种子/
/// 改结构/修数据口径挤在一个方法里、种子被重复执行。开发期靠它复用历史
/// 数据合理，但**不是最终方案**。
///
/// 现在收口成一条规则：
///   · **全新安装**：`_onCreate` 遍历 [_modules]，一次建完全部表 + 种子，
///     这是所有表的唯一建表路径；
///   · **升级**：`_onUpgrade` 只追加「改结构 / 订正数据」脚本；新增表若
///     需要补建，复用同一份模块 `onCreate`（全部 IF NOT EXISTS），不手写
///     第二份 DDL，也不重建已有表；
///   · 新增表只登记进对应模块的 `onCreate`，`_onUpgrade` 里不复制建表语句。
///
/// 【发布基线】全新安装走完整 `_onCreate`，之后每个版本只追加迁移脚本。
/// v1→v2 把 `az_asset_fund.quantity` 的 CHECK 从 `>0` 放宽到 `>=0`（基金清仓
/// 能写出 0 份额，逐列搬运不删库）；v2→v3 给 `az_assets` 补 `start_date`
/// 并用 `created_at` 回填；v3→v4 起缺表统一走各模块 `onCreate` 的
/// IF NOT EXISTS 幂等补建；v7→v8 与 v9→v10 分别撤掉资产 / 负债的名称唯一
/// 索引。开发机上版本号高于 `_dbVersion` 的库仍由 `onDowngrade` 删库重建。
///
/// 【硬约束】`az_assets.link_account_id` / `az_liabilities.link_account_id`
/// 单向指向 `accounts.id`，资债侧现按《资产表结构草案.md》共 34 张表一次建齐，
/// 因此**全库一次性重建**，禁止分模块先后执行。
/// 一旦有真实用户，立即切换纪律：已发布迁移脚本只读、只追加，禁止压平。
class DatabaseService {
  DatabaseService._internal();
  static final DatabaseService instance = DatabaseService._internal();

  static const _dbName = 'yuan.db';

  /// 发布基线：所有表由 `_onCreate` 一次建齐，之后每个版本只追加迁移。
  static const _dbVersion = 11;
  Database? _db;

  /// 全新安装的**唯一 Schema 清单**。新增模块只需登记在这里，
  /// 并让它的 `onCreate` 建好自己全部的表与种子。
  final List<DbModule> _modules = <DbModule>[
    UserDb(),
    CategoryDb(),
    AccountDb(),
    AzDb(),
    FlowDb(),
  ];

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _open();
    return _db!;
  }

  Future<Database> _open() async {
    // Web 没有文件系统：`getDatabasesPath()`（path_provider）在 Web 上不可用，
    // 由 sqflite_common_ffi_web 用库名作为 IndexedDB 键，故只在非 Web 拼路径。
    final String dbPath =
        kIsWeb ? _dbName : join(await getDatabasesPath(), _dbName);
    debugPrint('📱 DB PATH = $dbPath');
    final bool exists = await databaseFactory.databaseExists(dbPath);
    debugPrint('📱 DB EXISTS = $exists');
    return await openDatabase(
      dbPath,
      version: _dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
      // 开发期 v1~v9 旧库（版本号高于发布基线）直接删库重建：
      // 重建仍走完整的 _onCreate，升级路径不会补建任何表。
      onDowngrade: onDatabaseDowngradeDelete,
    );
  }

  /// 全新安装：一个事务里按模块清单建全部表 + 种子。
  /// 【本轮】这是全库仅有的两处「非业务事务」之一（另一处在 UnitOfWork）：
  /// 建表是 Schema 装配，不参与功能接口组合，故保留独立的 db.transaction。
  Future<void> _onCreate(Database db, int version) async {
    try {
      await db.transaction((txn) async {
        for (final DbModule module in _modules) {
          await module.onCreate(txn);
        }
      });
    } catch (e, st) {
      debugPrint('❌ 数据库初始化失败: $e');
      debugPrint(st.toString());
      rethrow;
    }
  }

  /// 升级：只按版本追加「改结构 / 订正数据」脚本；新增表复用模块 onCreate
  /// 的 IF NOT EXISTS 幂等补建，不手写第二份 DDL、不灌种子。
  /// v1→v2：基金次表 quantity 允许 0（清仓）。SQLite 无法就地改 CHECK，
  /// 按「建临时表 → 逐列搬运 → 删旧表 → 改名」重建，建表 SQL 复用
  /// AzDb.fundCreateSql，与 _onCreate 同一份列定义。
  /// v2→v3：资产主表补起始日期，历史行按创建时间回填，不丢数据。
  /// v3→v4：新增 A6 记录表；复用唯一 Schema 清单里 AzDb.onCreate，
  /// 全部语句 IF NOT EXISTS，只补建缺失表，不重建已有表。
  /// v4→v5：A6 取消独立「提现」，历史 withdraw 记录按业务含义订正为 sell，
  /// 金额与资金流水不变，避免旧库市值因不识别旧 kind 而虚高。
  /// v6→v7：两张记录表补 entry_type（记录来源：期初 / 补录 / 交易 / 派生）。
  ///   SQLite 不能就地改 CHECK 枚举，这里只加列，取值由 AzEntryType 常量约束；
  ///   历史行靠 DEFAULT 落 trade（交易动作），全新安装走 _onCreate 已含新列。
  /// v7→v8：资产查重口径改为「只有股票 / 基金按编码查重」，
  ///   因此撤掉 `az_assets` 的名称唯一索引，允许房产 / 车辆等同名；
  ///   股票 / 基金的编码唯一由 AzWriteController 事务内断言保证。
  /// v9→v10：负债查重口径与资产对齐，撤掉 `az_liabilities` 的名称唯一索引，
  ///   归档行不再占名字，同名贷款 / 分期可以共存。
  /// v5→v6：新增 A7~A11 通用历史记录表；复用 AzDb.onCreate 的 IF NOT EXISTS
  /// 幂等补建，只补缺失表，不重建已有表、不丢数据。
  /// v10→v11：收支模块 1 张 flow_records 表 + 4 个索引；复用同一份
  /// FlowDb.onCreate 的 IF NOT EXISTS，不手写第二份 DDL、不灌种子。
  Future<void> _onUpgrade(Database db, int oldV, int newV) async {
    if (oldV < 2) {
      await db.transaction((Transaction txn) async {
        const String tmp = 'az_asset_fund_v2';
        final String cols = AzDb.fundColumns.join(', ');
        await txn.execute(
            AzDb.fundCreateSql(table: tmp, ifNotExists: false));
        await txn.execute(
            'INSERT INTO $tmp ($cols) SELECT $cols FROM ${AzDb.az_asset_fund}');
        await txn.execute('DROP TABLE ${AzDb.az_asset_fund}');
        await txn.execute('ALTER TABLE $tmp RENAME TO ${AzDb.az_asset_fund}');
      });
    }
    if (oldV < 3) {
      await db.transaction((Transaction txn) async {
        await txn.execute(
            'ALTER TABLE ${AzDb.az_assets} ADD COLUMN start_date INTEGER');
        await txn.execute('UPDATE ${AzDb.az_assets} '
            'SET start_date = created_at WHERE start_date IS NULL');
      });
    }
    if (oldV < 4) {
      await db.transaction((Transaction txn) async {
        await AzDb().onCreate(txn);
      });
    }
    if (oldV < 5) {
      await db.transaction((Transaction txn) async {
        await txn.execute(
            "UPDATE ${AzDb.az_asset_other_invest_record} "
            "SET kind = 'sell' WHERE kind = 'withdraw'");
      });
    }
    if (oldV < 6) {
      await db.transaction((Transaction txn) async {
        await AzDb().onCreate(txn);
      });
    }
    if (oldV < 7) {
      await db.transaction((Transaction txn) async {
        for (final String t in const <String>[
          AzDb.az_asset_trade_record,
          AzDb.az_asset_other_invest_record,
        ]) {
          await txn.execute('ALTER TABLE $t ADD COLUMN entry_type TEXT NOT NULL '
              "DEFAULT '${AzEntryType.trade}'");
        }
        await txn.execute(
            'CREATE INDEX IF NOT EXISTS idx_az_asset_trade_record_src '
            'ON ${AzDb.az_asset_trade_record} (asset_id, entry_type, kind)');
        await txn.execute(
            'CREATE INDEX IF NOT EXISTS idx_az_other_invest_record_src '
            'ON ${AzDb.az_asset_other_invest_record} '
            '(asset_id, entry_type, kind, state)');
      });
    }
    if (oldV < 8) {
      await db.transaction((Transaction txn) async {
        // 资产不再按名称查重，撤掉旧库里的名称唯一索引（同名的房产 /
        // 车辆 / 生意是合法数据）；编码唯一由写入口的事务内断言承担。
        await txn.execute('DROP INDEX IF EXISTS uq_az_assets_active_name');
      });
    }
    if (oldV < 9) {
      await db.transaction((Transaction txn) async {
        // 贷款期初快照三列：旧库全部按 0 回填（原本没有补录口径），
        // 与 DEFAULT 一致，不动既有 remaining_principal / paid_terms。
        for (final String col in const <String>[
          'opening_paid_terms INTEGER NOT NULL DEFAULT 0',
          "opening_repaid_total TEXT NOT NULL DEFAULT '0'",
          "opening_repaid_principal TEXT NOT NULL DEFAULT '0'",
        ]) {
          await txn.execute(
              'ALTER TABLE ${AzDb.az_liability_loan} ADD COLUMN $col');
        }
      });
    }
    if (oldV < 10) {
      await db.transaction((Transaction txn) async {
        // 负债不再按名称查重，撤掉旧库里的名称唯一索引：归档行不再占名字，
        // 同名贷款 / 分期可以共存；与 v7→v8 资产侧同一套处置。
        await txn.execute('DROP INDEX IF EXISTS uq_az_liabilities_active_name');
      });
    }
    if (oldV < 11) {
      await db.transaction((Transaction txn) async {
        // 收支模块开工：复用唯一 Schema 清单里的 FlowDb.onCreate 幂等补建。
        await FlowDb().onCreate(txn);
      });
    }
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
