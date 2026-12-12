import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/account/account_db.dart';
import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/database/ledger/az_dao.dart';
import 'package:yuan/service/account/account_ledger.dart';
import 'package:yuan/service/core/unit_of_work.dart';
import 'package:yuan/service/ledger/az_controller.dart';
import 'package:yuan/service/ledger/az_type_policy.dart';

/// A7~A11 实物 / 经营 / 其他资产交易记录的唯一写入口。
/// 【所属模块】service/ledger · 实物经营其他资产交易
/// 【实现功能】单一 record 接口按类型策略分派可用动作；同事务写交易记录与账户资金流水，提交后刷新两侧快照。
/// 【使用限制】只处理 AzTypePolicy.tradeKinds 已登记的类型；不自建事务；不在事务 body 内刷新快照；只记资金动作，不改次表与汇总列。
/// 【入参与结果】构造收 uow / dao / catalog / ledger / refreshAccounts；record 收 assetId / kind / amount / accountId 等，返回 Future<void>。
/// 【异常与调用方处理】金额 <= 0、动作不被该类型允许、账户非法、资产不存在或 SQL 失败均抛错并整体回滚；调用方自行 try/catch 提示用户。
class AzPhysicalTradeService {
  const AzPhysicalTradeService({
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

  /// 账户侧快照刷新：提交成功后执行，收发生资金进出的账户 id。
  final Future<void> Function(int accountId)? refreshAccounts;

  static const String _mainTable = 'az_assets';
  static const String _recordTable = 'az_asset_trade_record';

  /// 登记一次已发生的买入 / 卖出 / 出租。
  /// 【所属模块】service/ledger · 实物经营其他资产交易
  /// 【实现功能】读主表取 asset_class → 由策略校验 kind → 写交易记录 → 按 kind 写账户流水（买入出账、卖出与出租入账）。
  /// 【使用限制】必须在 uow.run 之外调用；accountId 必须是存在、未归档的储蓄账户；不改写次表与汇总列。
  /// 【入参与结果】收 assetId / 动作 code / 金额 / 账户 id / 发生日 / 备注；返回 Future<void>。
  /// 【异常与调用方处理】任一步校验或 SQL 失败整体回滚；异常原样上抛。
  Future<void> record({
    required int assetId,
    required String kind,
    required double amount,
    required int accountId,
    DateTime? occurredAt,
    String note = '',
  }) async {
    if (amount <= 0) throw ArgumentError('金额必须大于 0');
    final DateTime at = occurredAt ?? DateTime.now();
    await uow.run(
      (DatabaseExecutor txn) async {
        final _Rows rows = await _read(txn, assetId);
        final AzTypePolicy policy = AzTypePolicies.of(rows.assetClass);
        if (!policy.tradeKinds.contains(kind)) {
          throw ArgumentError('「${policy.label}」不支持${policy.tradeLabelOf(kind)}记录');
        }
        await _assertAccount(txn, accountId);
        final int recordId = await dao.insert(
          txn,
          _recordTable,
          _stamped(<String, Object?>{
            'asset_id': assetId,
            'asset_class': rows.assetClass,
            'kind': kind,
            'amount': _fmt(amount, 2),
            'occurred_at': at.millisecondsSinceEpoch,
            'account_id': accountId,
            'note': note.trim(),
          }, at),
        );
        final String moneyNote =
            '${policy.tradeLabelOf(kind)}「${rows.name}」';
        switch (kind) {
          case 'buy':
            await ledger.debit(
              txn,
              accountId: accountId,
              amount: amount,
              entryType: AccountEntryType.assetBuy,
              occurredAt: at,
              note: moneyNote,
              refType: 'asset_buy',
              refId: recordId,
            );
            break;
          case 'sell':
            await ledger.credit(
              txn,
              accountId: accountId,
              amount: amount,
              entryType: AccountEntryType.assetSell,
              occurredAt: at,
              note: moneyNote,
              refType: 'asset_sell',
              refId: recordId,
            );
            break;
          case 'rent':
            await ledger.credit(
              txn,
              accountId: accountId,
              amount: amount,
              entryType: AccountEntryType.income,
              occurredAt: at,
              note: moneyNote,
              refType: 'income',
              refId: recordId,
            );
            break;
          default:
            throw ArgumentError('未知的记录类型');
        }
      },
      afterCommit: () async {
        await catalog.load();
        if (refreshAccounts != null) await refreshAccounts!(accountId);
      },
    );
  }

  /// 事务内校验资金账户：存在、未软删、未归档、且是储蓄账户。
  /// 【所属模块】service/ledger · 实物经营其他资产交易
  /// 【实现功能】与账户侧入账 / 出账接口共用一套账户前置条件，避免写流水时才失败。
  /// 【使用限制】必须在 uow.run 事务内调用；纯读。
  /// 【入参与结果】收 txn / 账户 id；返回 Future<void>。
  /// 【异常与调用方处理】账户非法抛 ArgumentError 并整体回滚。
  Future<void> _assertAccount(DatabaseExecutor txn, int id) async {
    if (id <= 0) throw ArgumentError('请选择资金账户');
    final List<Map<String, Object?>> rows = await txn.query(
      AccountDb.accountsTable,
      columns: <String>['kind', 'archived'],
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty || (rows.first['archived'] as int? ?? 0) != 0) {
      throw ArgumentError('资金账户不存在或已归档');
    }
    if ((rows.first['kind'] as String? ?? '') != 'liquid') {
      throw ArgumentError('资金账户必须是储蓄账户');
    }
  }

  /// 读主表行，确认资产属于已登记交易记录的类型。
  /// 【所属模块】service/ledger · 实物经营其他资产交易
  /// 【实现功能】按 id 取未软删主表行并读出 asset_class / name，供策略分派与流水备注。
  /// 【使用限制】必须在 uow.run 事务内调用；纯读。
  /// 【入参与结果】收 txn / assetId；返回 _Rows。
  /// 【异常与调用方处理】资产不存在抛 StateError；类型未登记策略抛 ArgumentError。
  Future<_Rows> _read(DatabaseExecutor txn, int assetId) async {
    final List<Map<String, Object?>> mains = await txn.query(
      _mainTable,
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[assetId],
      limit: 1,
    );
    if (mains.isEmpty) throw StateError('资产不存在或已删除');
    final String code = (mains.first['asset_class'] ?? '').toString();
    final AzTypePolicy? policy = AzTypePolicies.maybeOf(code);
    if (policy == null || policy.tradeKinds.isEmpty) {
      throw ArgumentError('该资产类型不支持交易记录');
    }
    return _Rows(
      assetClass: code,
      name: (mains.first['name'] ?? '').toString(),
    );
  }

  static String _fmt(double v, int digits) => v.toStringAsFixed(digits);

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

class _Rows {
  const _Rows({required this.assetClass, required this.name});

  final String assetClass;
  final String name;
}
