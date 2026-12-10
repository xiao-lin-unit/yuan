import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/ledger/az_dao.dart';
import 'package:yuan/service/core/unit_of_work.dart';

/// 一次收回的方式。「还本金」只冲本金、往期月息不动；「还本息」先清往期利息、剩下的还本金。
/// 【所属模块】service/ledger · A3 收回
/// 【实现功能】登记收回方式的两种取值，label 与 `az_asset_loan_repay.method` 存库值一致。
/// 【使用限制】不可变；新增方式必须同步改本服务清偿分派与弹层选项。
/// 【入参与结果】无入参；消费方按枚举分派。
/// 【异常与调用方处理】不抛异常。
enum AzLoanRepayMethod {
  principal('还本金'),
  principalInterest('还本息');

  const AzLoanRepayMethod(this.label);

  final String label;
}

/// A3「借出的钱」的收回动作入口（IF-Z06）。
///
/// 【口径】
///  · 正常：`total_gain = 确认收回 + 待还本金 − 借出金额`，即累计已收利息；
///  · 坏账：`total_gain = 确认收回 − 借出金额`，可为负；
///  · `repaid_amount` 只累计本金，`confirmed_repaid` 累计本金 + 利息；
///  · 计息借款新建时只写第一条月息（未生效），还款动作后才按新剩余本金生成下一条，
///    未来永远只有一条未付月息（G9）。
///
/// 【所属模块】service/ledger · A3 收回
/// 【实现功能】同事务写还款记录、更新次表累计值与回收状态、按方式清偿往期月息、写回主表总收益；坏账标记只切换收益公式；新建计息借款时补第一条月息。
/// 【使用限制】只处理 asset_class='A3'；页面不得分别调用多个接口，也不得直调 DAO；不自建事务；不在事务 body 内刷新快照；不写账户流水（收回是冲减，不记收入）。
/// 【入参与结果】构造收 uow / dao / refresh（提交后刷新共享账本）；repay 收 assetId / amount / method / 可选 repaidAt 与 note，返回 Future<void> 必须 await；setBadDebt 收 assetId 与 bad；createFirstInterestIn 收 txn / assetId / subId / 次表值。
/// 【异常与调用方处理】记录不存在或非 A3 抛 StateError / ArgumentError；金额 ≤ 0、超出可收回额、已全部收回且无待收利息抛 ArgumentError / StateError；任一 SQL 失败整体回滚并原样上抛，调用方自行 try/catch 提示用户并保持旧快照。
class AzAssetLoanService {
  const AzAssetLoanService({
    required this.uow,
    required this.dao,
    required this.refresh,
  });

  final UnitOfWork uow;
  final AzDao dao;

  /// 提交成功后刷新资债快照；只在 afterCommit 调用，不在事务 body 内读库。
  final Future<void> Function() refresh;

  static const String _mainTable = 'az_assets';
  static const String _subTable = 'az_asset_loan';
  static const String _interestTable = 'az_asset_loan_interest';
  static const String _repayTable = 'az_asset_loan_repay';

  /// 新建计息借款时写第一条月息记录。只写一条，不预排整年月息。
  /// 【所属模块】service/ledger · A3 收回
  /// 【实现功能】按（借出金额 − 已还）× 年利率 ÷ 12 生成第一条月息，状态「未生效」。
  /// 【使用限制】必须在 createEntry 的同一事务内调用；不计息或利率 ≤ 0 时不写假记录；period 取借出日所在月，未填取当前月。
  /// 【入参与结果】收 txn / assetId / subId / 次表字段 Map；返回 Future<void>，调用方必须 await。
  /// 【异常与调用方处理】SQL 异常上抛并由外层事务整体回滚；调用方需自行 try/catch。
  Future<void> createFirstInterestIn(
    DatabaseExecutor txn, {
    required int assetId,
    required int subId,
    required Map<String, Object?> sub,
  }) async {
    if (_asInt(sub['has_interest']) != 1) return;
    final double rate = _num(sub['annual_rate']);
    if (rate <= 0) return;
    final double principal = _num(sub['amount']);
    if (principal <= 0) return;
    final int now = DateTime.now().millisecondsSinceEpoch;
    final int lentAt = _asInt(sub['lent_at']);
    final DateTime base = lentAt > 0
        ? DateTime.fromMillisecondsSinceEpoch(lentAt)
        : DateTime.fromMillisecondsSinceEpoch(now);
    await dao.insert(
      txn,
      _interestTable,
      _stamped(<String, Object?>{
        'asset_id': assetId,
        'sub_asset_id': subId,
        'period': _period(base),
        'due_at': null,
        'amount': _fmt(principal * rate / 12, 2),
        'state': 'inactive',
      }, now),
    );
  }

  /// 登记一次收回。金额拆分、月息清偿、累计值、状态与总收益都在同一事务里完成。
  /// 【所属模块】service/ledger · A3 收回
  /// 【实现功能】按方式拆分本金 / 利息：还本金只累加本金且往期月息不动；还本息按周期从早到晚清偿未付月息，剩余再还本金。写 1 条还款记录、更新次表与主表 total_gain；未还清且没有未付月息时按新剩余本金生成下一条。
  /// 【使用限制】只处理 A3；金额不得超出「待还本金 + 未付利息」；本金已清时只允许还本息收尾利息；坏账标记由用户切换，软件不擅自改。
  /// 【入参与结果】收 assetId / amount / method / 可选 repaidAt 与 note；返回 Future<void>，调用方必须 await。
  /// 【异常与调用方处理】非法输入与 SQL 失败均抛错并整体回滚；调用方自行 try/catch 提示「收回未生效」。
  Future<void> repay({
    required int assetId,
    required double amount,
    required AzLoanRepayMethod method,
    DateTime? repaidAt,
    String note = '',
  }) async {
    if (amount <= 0) throw ArgumentError('收回金额必须大于 0');
    final DateTime at = repaidAt ?? DateTime.now();
    final int atMs = at.millisecondsSinceEpoch;
    await uow.run(
      (DatabaseExecutor txn) async {
        final _LoanRows rows = await _read(txn, assetId);
        final double principalTotal = _num(rows.sub['amount']);
        final double repaidPrincipal = _num(rows.sub['repaid_amount']);
        final double confirmed = _num(rows.sub['confirmed_repaid']);
        final double remaining = principalTotal - repaidPrincipal;
        final List<Map<String, Object?>> unpaid = await _unpaidInterest(txn, assetId);

        if (remaining <= 0 &&
            (method != AzLoanRepayMethod.principalInterest ||
                unpaid.isEmpty)) {
          throw StateError('这笔借款已全部收回');
        }

        double leftover = amount;
        double interestPart = 0;
        if (method == AzLoanRepayMethod.principalInterest) {
          for (final Map<String, Object?> row in unpaid) {
            if (leftover <= 0) break;
            final int rowId = (row['id'] as num).toInt();
            final double due = _num(row['amount']);
            if (leftover + 0.000001 >= due) {
              leftover -= due;
              interestPart += due;
              await dao.update(txn, _interestTable, rowId, <String, Object?>{
                'state': 'paid',
                'updated_at': atMs,
              });
            } else {
              // 部分清偿：这一期剩下的应收继续挂在同一行，其它期金额不动。
              await dao.update(txn, _interestTable, rowId, <String, Object?>{
                'amount': _fmt(due - leftover, 2),
                'state': 'pending',
                'updated_at': atMs,
              });
              interestPart += leftover;
              leftover = 0;
            }
          }
        }

        final double principalPart = leftover;
        if (principalPart > remaining + 0.000001) {
          throw ArgumentError('本次金额超出待还本金');
        }
        if (principalPart <= 0 && interestPart <= 0) {
          throw ArgumentError('本次金额未覆盖任何待收回款项');
        }

        final double newRepaid = repaidPrincipal + principalPart;
        final double newConfirmed = confirmed + principalPart + interestPart;
        final bool fully = newRepaid + 0.000001 >= principalTotal;
        // 坏账是用户主动标记的状态，软件只按当前值算收益，不擅自取消。
        final String state = rows.bad
            ? 'bad'
            : (fully ? 'collected' : 'partial');

        await dao.insert(
          txn,
          _repayTable,
          _stamped(<String, Object?>{
            'asset_id': assetId,
            'sub_asset_id': rows.subId,
            'repaid_at': atMs,
            'method': method.label,
            'principal_part': _fmt(principalPart, 2),
            'interest_part': _fmt(interestPart, 2),
            'note': note,
          }, atMs),
        );
        await dao.update(txn, _subTable, rows.subId, <String, Object?>{
          'repaid_amount': _fmt(newRepaid, 2),
          'confirmed_repaid': _fmt(newConfirmed, 2),
          'repay_state': state,
          'updated_at': atMs,
        });
        await _writeGain(
          txn,
          assetId: assetId,
          confirmed: newConfirmed,
          repaid: newRepaid,
          principalTotal: principalTotal,
          bad: rows.bad,
          atMs: atMs,
        );

        // G9：只在还款动作后生成下一条，且未来永远只有一条未付月息。
        if (!fully && _asInt(rows.sub['has_interest']) == 1 &&
            _num(rows.sub['annual_rate']) > 0) {
          final List<Map<String, Object?>> stillUnpaid =
              await _unpaidInterest(txn, assetId);
          if (stillUnpaid.isEmpty) {
            final String lastPeriod = await _lastPeriod(txn, assetId);
            await dao.insert(
              txn,
              _interestTable,
              _stamped(<String, Object?>{
                'asset_id': assetId,
                'sub_asset_id': rows.subId,
                'period': _nextPeriod(lastPeriod),
                'due_at': null,
                'amount': _fmt(
                    (principalTotal - newRepaid) *
                        _num(rows.sub['annual_rate']) /
                        12,
                    2),
                'state': 'inactive',
              }, atMs),
            );
          }
        }
      },
      afterCommit: () => refresh(),
    );
  }

  /// 切换坏账标记。只改状态与收益公式，不改累计值、不改「是否计入总账」。
  /// 【所属模块】service/ledger · A3 收回
  /// 【实现功能】标「可能收不回」时 `total_gain = 确认收回 − 借出金额`（可为负）；取消标记时按当前收回进度恢复状态并切回累计已收利息公式。
  /// 【使用限制】由用户主动触发；软件不擅自标坏账，也不擅自把该笔移出总账。
  /// 【入参与结果】收 assetId 与 bad；返回 Future<void>，调用方必须 await。
  /// 【异常与调用方处理】记录不存在或非 A3 抛错；SQL 失败整体回滚并原样上抛。
  Future<void> setBadDebt({
    required int assetId,
    required bool bad,
  }) async {
    await uow.run(
      (DatabaseExecutor txn) async {
        final _LoanRows rows = await _read(txn, assetId);
        final double principalTotal = _num(rows.sub['amount']);
        final double repaid = _num(rows.sub['repaid_amount']);
        final double confirmed = _num(rows.sub['confirmed_repaid']);
        if (bad && repaid + 0.000001 >= principalTotal) {
          throw StateError('这笔借款已全部收回，无需标记坏账');
        }
        final String state = bad
            ? 'bad'
            : (repaid > 0
                ? (repaid + 0.000001 >= principalTotal
                    ? 'collected'
                    : 'partial')
                : 'normal');
        final int now = DateTime.now().millisecondsSinceEpoch;
        await dao.update(txn, _subTable, rows.subId, <String, Object?>{
          'repay_state': state,
          'updated_at': now,
        });
        await _writeGain(
          txn,
          assetId: assetId,
          confirmed: confirmed,
          repaid: repaid,
          principalTotal: principalTotal,
          bad: bad,
          atMs: now,
        );
      },
      afterCommit: () => refresh(),
    );
  }

  Future<void> _writeGain(
    DatabaseExecutor txn, {
    required int assetId,
    required double confirmed,
    required double repaid,
    required double principalTotal,
    required bool bad,
    required int atMs,
  }) async {
    final double gain = bad
        ? confirmed - principalTotal
        : confirmed + (principalTotal - repaid) - principalTotal;
    await dao.update(txn, _mainTable, assetId, <String, Object?>{
      'total_gain': _fmt(gain, 2),
      'updated_at': atMs,
    });
  }

  Future<_LoanRows> _read(DatabaseExecutor txn, int assetId) async {
    final List<Map<String, Object?>> mains = await txn.query(
      _mainTable,
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[assetId],
      limit: 1,
    );
    if (mains.isEmpty) throw StateError('借出的钱记录不存在');
    if (mains.first['asset_class'] != 'A3') {
      throw ArgumentError('该记录不是借出的钱，不能登记收回');
    }
    final List<Map<String, Object?>> subs = await txn.query(
      _subTable,
      where: 'asset_id = ?',
      whereArgs: <Object?>[assetId],
      limit: 1,
    );
    if (subs.isEmpty) throw StateError('借出的钱次表不存在');
    return _LoanRows(subs.first, (subs.first['id'] as num).toInt());
  }

  Future<List<Map<String, Object?>>> _unpaidInterest(
    DatabaseExecutor txn,
    int assetId,
  ) =>
      txn.query(
        _interestTable,
        where: "asset_id = ? AND state IN ('inactive', 'pending')",
        whereArgs: <Object?>[assetId],
        orderBy: 'period ASC, id ASC',
      );

  Future<String> _lastPeriod(DatabaseExecutor txn, int assetId) async {
    final List<Map<String, Object?>> rows = await txn.query(
      _interestTable,
      columns: <String>['period'],
      where: 'asset_id = ?',
      whereArgs: <Object?>[assetId],
      orderBy: 'period DESC, id DESC',
      limit: 1,
    );
    if (rows.isEmpty) return _period(DateTime.now());
    return (rows.first['period'] as String?) ?? _period(DateTime.now());
  }

  static String _period(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';

  static String _nextPeriod(String last) {
    final List<String> parts = last.split('-');
    final int year = parts.length == 2 ? int.tryParse(parts[0]) ?? 0 : 0;
    final int month = parts.length == 2 ? int.tryParse(parts[1]) ?? 0 : 0;
    if (year <= 0 || month < 1 || month > 12) return _period(DateTime.now());
    return month == 12
        ? '${(year + 1).toString().padLeft(4, '0')}-01'
        : '$year-${(month + 1).toString().padLeft(2, '0')}';
  }

  static int _asInt(Object? v) {
    if (v == null) return 0;
    if (v is num) return v.toInt();
    return int.tryParse(v.toString().trim()) ?? 0;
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

  static Map<String, Object?> _stamped(
    Map<String, Object?> values,
    int atMs,
  ) =>
      <String, Object?>{
        ...values,
        'created_at': atMs,
        'updated_at': atMs,
        'revision': 1,
      };
}

class _LoanRows {
  const _LoanRows(this.sub, this.subId);

  final Map<String, Object?> sub;
  final int subId;

  bool get bad => sub['repay_state']?.toString() == 'bad';
}
