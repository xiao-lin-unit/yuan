import 'package:sqflite/sqflite.dart';

import '../../database/account/account_db.dart';
import '../../database/account/account_record.dart';
import '../../database/ledger/az_dao.dart';
import '../core/account_ledger.dart';
import '../core/az_type_policy.dart';
import '../core/unit_of_work.dart';
import 'az_controller.dart';

/// A5 基金「再次买入」：按买入金额反算份额，按加权平均更新成本净值。
///
/// 【公式】手续费 = 买入金额 × 费率；本次份额 =（买入金额 − 手续费）/ 买入净值；
/// 新成本净值 =（原总成本 + 买入金额）/（原份额 + 本次份额）；
/// 新总成本 = 原总成本 + 买入金额；当前净值更新为本次买入净值。
/// 与新增时的「首次买入」同一套公式，只是把「原持仓」从 0 换成已有值。
///
/// 【所属模块】service/ledger · 基金交易
/// 【实现功能】同事务写一条买入批次、按加权平均更新次表份额 / 成本净值 / 总成本 / 当前净值；选扣款时再写一条 asset_buy 出账流水。
/// 【使用限制】只处理 asset_class='A5'；页面不得分别调用资债与账户两个接口；不自建事务；不在事务 body 内刷新快照；不实现卖出 / 分红。
/// 【入参与结果】构造收 uow / dao / catalog / ledger / refreshAccounts；buyAgain 收 assetId / nav / amount / feeRate / debit / 可选 accountId 与 occurredAt，返回 Future<void>。
/// 【异常与调用方处理】净值、金额 <= 0，费率不在 0 到 1 之间，账户非法或 SQL 失败均抛错并整体回滚；调用方自行 try/catch 提示用户并保持旧快照。
class AzFundTradeService {
  const AzFundTradeService({
    required this.uow,
    required this.dao,
    required this.catalog,
    required this.ledger,
    this.refreshAccounts,
  });

  final UnitOfWork uow;
  final AzDao dao;
  final AzController catalog;
  final AccountLedger ledger;
  final Future<void> Function(int accountId)? refreshAccounts;

  static const String _mainTable = 'az_assets';
  static const String _subTable = 'az_asset_fund';
  static const String _buyTable = 'az_asset_fund_buy';

  /// 再次买入：一次申购的份额、成本与账户出账在同一个事务里落库。
  /// 【所属模块】service/ledger · 基金交易
  /// 【实现功能】按买入金额与费率算出本次份额，写买入批次并更新次表汇总；debit=true 时按买入金额从默认扣款账户出账。
  /// 【使用限制】debit=true 时 accountId 必须是存在、未归档且符合 A5 策略账户种类的账户；debit=false 只补登历史批次，不写账户流水。
  /// 【入参与结果】收 assetId / nav / amount / feeRate / debit / 可选 accountId 与 occurredAt；返回 Future<void>，调用方必须 await。
  /// 【异常与调用方处理】任一步校验或 SQL 失败整体回滚；异常原样上抛，调用方需自行 try/catch。
  Future<void> buyAgain({
    required int assetId,
    required double nav,
    required double amount,
    required double feeRate,
    required bool debit,
    int? accountId,
    DateTime? occurredAt,
  }) async {
    if (nav <= 0) throw ArgumentError('买入净值必须大于 0');
    if (amount <= 0) throw ArgumentError('买入金额必须大于 0');
    if (feeRate < 0 || feeRate >= 1) {
      throw ArgumentError('买入费率须小于 100%');
    }
    final double fee = amount * feeRate;
    final double qty = (amount - fee) / nav;
    if (qty <= 0) throw ArgumentError('买入金额扣完手续费后买不到份额');
    int touchedAccount = 0;
    final DateTime at = occurredAt ?? DateTime.now();
    await uow.run(
      (DatabaseExecutor txn) async {
        final _FundRows rows = await _read(txn, assetId);
        final double oldQty = _num(rows.sub['quantity']);
        final double oldTotal = _num(rows.sub['total_cost']);
        final double newQty = oldQty + qty;
        final double newTotal = oldTotal + amount;
        final double newCostNav = newTotal / newQty;

        await dao.insert(
          txn,
          _buyTable,
          _stamped(<String, Object?>{
            'asset_id': assetId,
            'sub_asset_id': rows.subId,
            'buy_nav': _fmt(nav, 6),
            'buy_quantity': qty,
            'buy_fee_rate': feeRate,
            'debit_account_id': debit ? accountId : null,
          }, at),
        );
        await dao.update(txn, _subTable, rows.subId, <String, Object?>{
          'quantity': newQty,
          'cost_nav': _fmt(newCostNav, 6),
          'total_cost': _fmt(newTotal, 2),
          'current_nav': _fmt(nav, 6),
          'updated_at': at.millisecondsSinceEpoch,
        });

        if (debit) {
          final int id = accountId ?? 0;
          await _assertAccount(txn, id);
          touchedAccount = id;
          await ledger.debit(
            txn,
            accountId: id,
            amount: amount,
            entryType: AccountEntryType.assetBuy,
            occurredAt: at,
            note: '再次买入「${rows.name}」· ${_fmt(qty, 2)} 份',
            refType: 'asset_buy',
            refId: assetId,
          );
        }
      },
      afterCommit: () async {
        await catalog.load();
        if (touchedAccount > 0 && refreshAccounts != null) {
          await refreshAccounts!(touchedAccount);
        }
      },
    );
  }

  /// 事务内读主表 + 次表，避免用到提交前的旧内存快照。
  /// 【所属模块】service/ledger · 基金交易
  /// 【实现功能】按 assetId 取一条未删除的 A5 主表行与对应次表行，供加权计算。
  /// 【使用限制】必须在 uow.run 事务内调用；不读内存快照、不刷新页面。
  /// 【入参与结果】收 txn / assetId；返回 _FundRows，调用方必须 await。
  /// 【异常与调用方处理】记录不存在抛 StateError；不是 A5 抛 ArgumentError；DAO 异常上抛并整体回滚。
  Future<_FundRows> _read(DatabaseExecutor txn, int assetId) async {
    final List<Map<String, Object?>> mains = await txn.query(
      _mainTable,
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[assetId],
      limit: 1,
    );
    if (mains.isEmpty) throw StateError('基金记录不存在');
    if (mains.first['asset_class'] != 'A5') {
      throw ArgumentError('该记录不是基金，不能执行基金买入');
    }
    final List<Map<String, Object?>> subs = await txn.query(
      _subTable,
      where: 'asset_id = ?',
      whereArgs: <Object?>[assetId],
      limit: 1,
    );
    if (subs.isEmpty) throw StateError('基金次表不存在');
    return _FundRows(
      subs.first,
      (subs.first['id'] as num).toInt(),
      (mains.first['name'] as String?) ?? '',
    );
  }

  /// 扣款账户必须是存在、未归档且符合 A5 策略登记种类的账户。
  /// 【所属模块】service/ledger · 基金交易
  /// 【实现功能】事务内校验账户，账户种类按 AzTypePolicies 的 accountKinds 读，不在服务里写死。
  /// 【使用限制】只在 debit=true 时调用；必须在 uow.run 事务内；不写库。
  /// 【入参与结果】收 txn / accountId；返回 Future<void>，无异常即合法。
  /// 【异常与调用方处理】账户不存在、已归档或种类不符抛 ArgumentError，整笔买入回滚。
  Future<void> _assertAccount(DatabaseExecutor txn, int id) async {
    if (id <= 0) throw ArgumentError('请选择扣款账户');
    final List<Map<String, Object?>> rows = await txn.query(
      AccountDb.accountsTable,
      columns: <String>['kind', 'archived'],
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty || (rows.first['archived'] as int? ?? 0) != 0) {
      throw ArgumentError('扣款账户不存在或已归档');
    }
    // 账户种类按 A5 策略登记（流动资金账户），不在服务里写死类型。
    final AzTypePolicy policy = AzTypePolicies.of('A5');
    for (final AzFieldSpec f in policy.fields) {
      if (f.column != policy.debitAccountColumn ||
          f.accountKinds.isEmpty) {
        continue;
      }
      final String kind = (rows.first['kind'] as String?) ?? '';
      if (!f.accountKinds.contains(kind)) {
        throw ArgumentError('扣款账户类型不符合「基金」的要求');
      }
    }
  }

  static double _num(Object? v) {
    if (v == null) return 0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString().trim()) ?? 0;
  }

  static String _fmt(double v, int digits) {
    final String s = v.toStringAsFixed(digits);
    return s.contains('.')
        ? s.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '')
        : s;
  }

  /// 给批次记录补留痕三件套。
  /// 【所属模块】service/ledger · 基金交易
  /// 【实现功能】按动作发生时间补 created_at / updated_at / revision，不覆盖业务列。
  /// 【使用限制】只在事务内、insert 之前调用；时间戳取动作时间，不是写库时刻。
  /// 【入参与结果】收业务列 Map 与 DateTime；返回补齐后的新 Map。
  /// 【异常与调用方处理】不抛异常；调用方需保证业务列名都在目标表 DDL 中。
  static Map<String, Object?> _stamped(
    Map<String, Object?> values,
    DateTime at,
  ) =>
      <String, Object?>{
        ...values,
        'created_at': at.millisecondsSinceEpoch,
        'updated_at': at.millisecondsSinceEpoch,
        'revision': 1,
      };
}

class _FundRows {
  const _FundRows(this.sub, this.subId, this.name);

  final Map<String, Object?> sub;
  final int subId;
  final String name;
}
