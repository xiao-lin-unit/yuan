import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/db_module.dart';

/// 收支模块唯一一张表（《收支表结构草案.md》2.2 定稿）。
///
/// 【本模块只在 onCreate 建表】DatabaseService._onCreate 遍历模块清单
/// 调用本方法；升级路径复用同一份 IF NOT EXISTS 幂等补建，不手写第二份 DDL。
/// 单据是实际物理删除，不带 deleted_at / delete_reason、不进回收站（F5）。
/// 【金额一律 TEXT】落库十进制串、计算走 `Money` 的 int 分，禁止 double 累加。
/// 【枚举不写 CHECK】kind / reimburse_state / settle_entry_type 的允许值
/// 由业务层校验；数值范围与布尔列 CHECK 保留（F3）。
class FlowDb implements DbModule {
  static const String table = 'flow_records';

  /// 列真源（按草案顺序），供 DDL 校验 / 插入构造使用。
  static const List<String> columns = <String>[
    'id', 'book_id', 'kind', 'amount', 'category_id', 'account_id',
    'occurred_at', 'counterparty', 'note', 'image_ref', 'taxable',
    'reimburse_state', 'reimburse_of', 'settle_entry_type',
    'created_at', 'updated_at', 'revision',
  ];

  static const String createSql = 'CREATE TABLE IF NOT EXISTS $table ('
      'id                 INTEGER PRIMARY KEY AUTOINCREMENT,'
      ' book_id           TEXT    NOT NULL DEFAULT \'default\','
      ' kind              TEXT    NOT NULL,'
      ' amount            TEXT    NOT NULL CHECK (CAST(amount AS REAL) > 0),'
      ' category_id       INTEGER NOT NULL,'
      ' account_id        INTEGER NOT NULL,'
      ' occurred_at       INTEGER NOT NULL,'
      ' counterparty      TEXT    NOT NULL DEFAULT \'\','
      ' note              TEXT    NOT NULL DEFAULT \'\','
      ' image_ref         TEXT,'
      ' taxable           INTEGER NOT NULL DEFAULT 0 CHECK (taxable IN (0,1)),'
      ' reimburse_state   TEXT    NOT NULL DEFAULT \'none\','
      ' reimburse_of      INTEGER,'
      ' settle_entry_type TEXT    NOT NULL DEFAULT \'\','
      ' created_at        INTEGER NOT NULL,'
      ' updated_at        INTEGER NOT NULL,'
      ' revision          INTEGER NOT NULL DEFAULT 1'
      ')';

  static const List<String> createIndexes = <String>[
    'CREATE INDEX IF NOT EXISTS idx_flow_records_list '
        'ON flow_records (book_id, kind, occurred_at DESC, id DESC)',
    'CREATE INDEX IF NOT EXISTS idx_flow_records_category '
        'ON flow_records (category_id, occurred_at)',
    'CREATE INDEX IF NOT EXISTS idx_flow_records_account '
        'ON flow_records (account_id, occurred_at)',
    'CREATE INDEX IF NOT EXISTS idx_flow_records_reimburse '
        'ON flow_records (reimburse_state, reimburse_of)',
  ];

  @override
  String get name => 'flow';

  @override
  Future<void> onCreate(DatabaseExecutor db) async {
    await db.execute(createSql);
    for (final String sql in createIndexes) {
      await db.execute(sql);
    }
  }
}
