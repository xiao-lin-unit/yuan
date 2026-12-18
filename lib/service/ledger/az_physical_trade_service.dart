import 'package:yuan/database/ledger/az_entry_type.dart';
import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/account/account_db.dart';
import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/database/ledger/az_dao.dart';
import 'package:yuan/database/ledger/az_schema.dart';
import 'package:yuan/service/account/account_ledger.dart';
import 'package:yuan/service/core/entity_registry.dart';
import 'package:yuan/service/core/lifecycle_service.dart';
import 'package:yuan/service/core/unit_of_work.dart';
import 'package:yuan/service/ledger/az_controller.dart';
import 'package:yuan/utils/money.dart';
import 'package:yuan/service/ledger/az_type_policy.dart';

/// A7~A11 实物 / 经营 / 其他资产交易记录的唯一写入口。
/// 【所属模块】service/ledger · 实物经营其他资产交易
/// 【实现功能】单一 record 接口按类型策略分派可用动作；同事务写交易记录、账户资金流水与策略声明的累加列，整笔卖出还软删主表，提交后刷新两侧快照。
/// 【使用限制】只处理 AzTypePolicy.tradeKinds 已登记的类型；不自建事务；不在事务 body 内刷新快照；绝不改写次表估值列与市值现算公式。
/// 【入参与结果】构造收 uow / dao / catalog / ledger / lifecycle / refreshAccounts；record 收 assetId / kind / amount / accountId / 可选 shareRatio 等，返回 `Future<void>`。
/// 【异常与调用方处理】金额 <= 0、动作不被该类型允许、账户非法、资产不存在或 SQL 失败均抛错并整体回滚；调用方自行 try/catch 提示用户。
class AzPhysicalTradeService {
  const AzPhysicalTradeService({
    required this.uow,
    required this.dao,
    required this.catalog,
    required this.ledger,
    required this.lifecycle,
    this.refreshAccounts,
  });

  final UnitOfWork uow;
  final AzDao dao;
  final AzController catalog;
  final AccountLedger ledger;

  /// 资产生命周期唯一入口：整笔卖出后同事务软删主表，不自建事务。
  final LifecycleService lifecycle;

  /// 账户侧快照刷新：提交成功后执行，收发生资金进出的账户 id。
  final Future<void> Function(int accountId)? refreshAccounts;

  static const String _mainTable = 'az_assets';
  static const String _recordTable = 'az_asset_trade_record';

  /// 登记一次已发生的买入 / 卖出 / 出租。
  /// 【所属模块】service/ledger · 实物经营其他资产交易
  /// 【实现功能】读主表取 asset_class → 由策略校验 kind → 按策略声明定出本次金额 → 写交易记录与账户流水 → 买入累加投入/占比、出租累加总收益、整笔卖出软删主表。
  /// 【使用限制】必须在 uow.run 之外调用；accountId 必须是存在、未归档的储蓄账户；只改策略声明的累加列，不改写估值列。
  /// 【入参与结果】收 assetId / 动作 code / 金额 / 账户 id / 可选本次买入占比 / 发生日 / 出租期间 / 备注；返回 `Future<void>`。
  /// 【异常与调用方处理】任一步校验或 SQL 失败整体回滚；异常原样上抛。
  Future<void> record({
    required int assetId,
    required String kind,
    required double amount,
    required int accountId,
    double? shareRatio,
    DateTime? occurredAt,
    String? period,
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
        // 房产 / 车辆每买一次都是新资产：策略不给 buyAgain 就不许在本资产下追加买入。
        if (kind == 'buy' && !policy.actions.contains('buyAgain')) {
          throw ArgumentError('「${policy.label}」每次买入都是新资产，请走新增录入');
        }
        final AzTypeSpec? spec = AzSchema.byCode(rows.assetClass);
        if (spec == null) throw StateError('资产类型未登记次表');
        final Map<String, Object?> sub = await _readSub(txn, spec, assetId);
        double effectiveAmount = amount;
        if (kind == 'sell' && policy.sellAtValuationColumn.isNotEmpty) {
          // 经营资产按当时估值卖出：金额真源在次表估值列，页面传值只作提示。
          final double valuation = _num(sub[policy.sellAtValuationColumn]);
          if (valuation <= 0) throw ArgumentError('请先录入当前估值再卖出');
          effectiveAmount = valuation;
        }
        double? ratioToWrite;
        if (kind == 'buy' && policy.buyAccumulateRatioColumn.isNotEmpty) {
          if (shareRatio == null || shareRatio <= 0) {
            throw ArgumentError('请填写大于 0 的本次买入占比');
          }
          ratioToWrite = _num(sub[policy.buyAccumulateRatioColumn]) + shareRatio;
        }
        await _assertAccount(txn, accountId);
        final int recordId = await dao.insert(
          txn,
          _recordTable,
          _stamped(<String, Object?>{
            'asset_id': assetId,
            'asset_class': rows.assetClass,
            'kind': kind,
            'entry_type': AzEntryType.trade,
            'amount': _fmt(effectiveAmount, 2),
            'occurred_at': at.millisecondsSinceEpoch,
            // 只有 rent 写期间：用户实际收到多久租金就登记多久，
            // 期间文本由弹层 rentPeriodText 从起止日算出，不在这里另拼。
            'period': kind == 'rent' ? period?.trim() : null,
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
              amount: effectiveAmount,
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
              amount: effectiveAmount,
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
              amount: effectiveAmount,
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
        // 经营资产再次买入：本次金额累加投入、本次占比与已有占比相加，
        // 与交易记录、账户流水同一事务；估值仍由用户自己维护（目-3）。
        if (kind == 'buy' && policy.buyAccumulateAmountColumn.isNotEmpty) {
          final int subId = _num(sub['id']).toInt();
          final Map<String, Object?> patch = <String, Object?>{
            policy.buyAccumulateAmountColumn: Money.addText(
                sub[policy.buyAccumulateAmountColumn], effectiveAmount,
                padZeros: true),
            'updated_at': DateTime.now().millisecondsSinceEpoch,
          };
          if (ratioToWrite != null) {
            patch[policy.buyAccumulateRatioColumn] = ratioToWrite;
          }
          await dao.update(txn, spec.subTable, subId, patch);
        }
        // 房产 / 车辆：出租收入即收益，累加主表 total_gain；
        // 钱已由上面的 income 流水转入流动账户，资产侧只做记录与收益归集。
        if (kind == 'rent' && policy.rentGainColumn.isNotEmpty) {
          await dao.update(txn, _mainTable, assetId, <String, Object?>{
            policy.rentGainColumn: Money.addText(
                rows.main[policy.rentGainColumn], effectiveAmount,
                padZeros: true),
            'updated_at': DateTime.now().millisecondsSinceEpoch,
          });
        }
        // 房产 / 车辆：一套房 / 一辆车不能卖一半，卖出即整笔处置，资产不再存在。
        // 软删只改主表删除标记，次表与历史记录都保留，可追溯累计收益与资金流水。
        if (kind == 'sell' && policy.sellDisposesAsset) {
          await lifecycle.softDelete(
            txn,
            EntityKind.asset,
            assetId,
            reason: '卖出「${rows.name}」',
          );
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
  /// 【入参与结果】收 txn / 账户 id；返回 `Future<void>`。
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
      main: mains.first,
      assetClass: code,
      name: (mains.first['name'] ?? '').toString(),
    );
  }

  /// 事务内读该资产的次表行，供策略声明的累加列与估值列取值。
  /// 【所属模块】service/ledger · 实物经营其他资产交易
  /// 【实现功能】按 AzTypeSpec.subTable 与 asset_id 取唯一一行；缺行抛错，不让累加落到空数据上。
  /// 【使用限制】必须在 uow.run 事务内调用；纯读。
  /// 【入参与结果】收 txn / 类型元数据 / assetId；返回该次表行 Map。
  /// 【异常与调用方处理】次表缺行抛 StateError 并整体回滚。
  Future<Map<String, Object?>> _readSub(
    DatabaseExecutor txn,
    AzTypeSpec spec,
    int assetId,
  ) async {
    final List<Map<String, Object?>> subs = await txn.query(
      spec.subTable,
      where: 'asset_id = ?',
      whereArgs: <Object?>[assetId],
      limit: 1,
    );
    if (subs.isEmpty) throw StateError('资产次表不存在');
    return subs.first;
  }

  static double _num(Object? v) {
    if (v == null) return 0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0;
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
  const _Rows({
    required this.main,
    required this.assetClass,
    required this.name,
  });

  final Map<String, Object?> main;
  final String assetClass;
  final String name;
}
