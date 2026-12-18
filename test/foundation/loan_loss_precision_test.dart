import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/account/account_db.dart';
import 'package:yuan/database/ledger/az_dao.dart';
import 'package:yuan/database/ledger/az_db.dart';
import 'package:yuan/service/ledger/az_liability_service.dart';

import '../support/db_harness.dart';

/// 地基：总亏损分精度回归。
///
/// 旧写法用 double 累加（`128.01 − 108.01 = 19.999999999999996`）再经
/// `_s` 的 floor 截断，违约金 20 / 50 / 60 时亏损只涨 19.99 / 49.99 /
/// 59.99。现全程整数分 + 十进制字面量归位，任意时点精确到分。
void main() {
  late Database db;
  final AzLiabilityService liability = AzLiabilityService(AzDao());
  final int now = DateTime.now().millisecondsSinceEpoch;

  setUp(() async => db = await openTestDb());
  tearDown(() async => db.close());

  // 负债名称在账本内唯一，同一用例里可能连续建多笔；用序号区分。
  int loanSeq = 0;

  Future<int> newLoan({
    String openingTotal = '0',
    String openingPrincipal = '0',
    String fee = '0',
  }) async {
    final int id = await db.insert(AzDb.az_liabilities, <String, Object?>{
      'book_id': 'default',
      'liability_type': '贷款',
      'name': '精度测试 ${++loanSeq}',
      'total_loss': '0',
      'status': 'normal',
      'created_at': now,
      'updated_at': now,
    });
    await db.insert(AzDb.az_liability_loan, <String, Object?>{
      'liability_id': id,
      'loan_amount': '10000.00',
      'service_fee': fee,
      'remaining_principal': '7000.00',
      'opening_paid_terms': 0,
      'opening_repaid_total': openingTotal,
      'opening_repaid_principal': openingPrincipal,
      'repay_method': 'equal_installment',
      'annual_rate': 0.06,
      'total_terms': 36,
      'term_unit': 'month',
      'repay_day': 15,
      'overdue_penalty_rate': 0,
      'prepay_penalty_rate': 0,
      'has_collateral': 0,
      'paid_terms': 0,
      'created_at': now,
      'updated_at': now,
    });
    return id;
  }

  Future<void> insertPaid(
    int id, {
    required String repaid,
    required String principal,
    String penalty = '0',
    String state = 'paid',
  }) async {
    final int subId = (await db.query(AzDb.az_liability_loan,
        columns: <String>['id'],
        where: 'liability_id = ?', whereArgs: <Object?>[id])).first['id']! as int;
    await db.insert(AzDb.az_liability_loan_repay, <String, Object?>{
      'liability_id': id,
      'sub_liability_id': subId,
      'record_source': 'user',
      'due_at': now,
      'principal_part': principal,
      'interest_part': '0',
      'fee': '0',
      'penalty_amount': penalty,
      'state': state,
      'repaid_at': now,
      'repaid_amount': repaid,
      'remaining_after': '0',
      'manual_adjusted': 0,
      'note': '',
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<String> loss(int id) => liability.recomputeTotalLossIn(
        db,
        liabilityId: id,
        isInstallment: false,
      );

  test('违约金 20 / 50 / 60 → 亏损增量精确到分（旧写法少 0.01）', () async {
    // 128.01 − 108.01 在 IEEE754 下是 19.999999999999996，
    // 被 floor 截断即 19.99，正是用户看到的现象。
    const Map<int, String> principalByPenalty = <int, String>{
      20: '108.01',
      50: '78.01',
      60: '68.01',
    };
    for (final MapEntry<int, String> e in principalByPenalty.entries) {
      final int id = await newLoan();
      await insertPaid(id, repaid: '128.01', principal: e.value,
          penalty: '${e.key}.00');
      expect(await loss(id), '${e.key}.00',
          reason: '违约金 ${e.key} 时亏损增量必须恰好 ${e.key}.00');
    }
  });

  test('叠加期初快照与服务费，恒等式仍精确到分', () async {
    for (final int pen in <int>[20, 50, 60]) {
      final int id = await newLoan(
        openingTotal: '4200.00',
        openingPrincipal: '3000.00',
        fee: '200.00',
      );
      await insertPaid(id,
          repaid: '128.01',
          principal: (128.01 - pen).toStringAsFixed(2),
          penalty: '$pen.00');
      expect(await loss(id), '${1400 + pen}.00');
    }
  });

  test('多笔累计与逾期罚息不引入浮点漂移', () async {
    final int id = await newLoan(openingTotal: '4200.00',
        openingPrincipal: '3000.00', fee: '200.00');
    for (final MapEntry<String, String> e in <MapEntry<String, String>>[
      const MapEntry<String, String>('128.01', '108.01'),
      const MapEntry<String, String>('256.35', '206.35'),
      const MapEntry<String, String>('512.07', '462.07'),
    ]) {
      await insertPaid(id, repaid: e.key, principal: e.value);
    }
    await insertPaid(id, repaid: '0', principal: '0',
        penalty: '30.00', state: 'overdue');
    // (4200+128.01+256.35+512.07) + 200 − (3000+108.01+206.35+462.07) + 30
    expect(await loss(id), '1550.00');
  });

  test('提前还款完整链路：金额列与亏损同时精确到分', () async {
    final int accountId = await db.insert(AccountDb.accountsTable, <String, Object?>{
      'kind': 'liquid',
      'type': 'cash',
      'name': '还款卡',
      'is_liquid': 1,
      'include_in_net_worth': 1,
      'created_at': now,
      'updated_at': now,
    });
    final int id = await newLoan();
    await db.update(AzDb.az_liabilities,
        <String, Object?>{'link_account_id': accountId},
        where: 'id = ?', whereArgs: <Object?>[id]);
    await liability.createFirstPendingIn(
      db,
      liabilityId: id,
      subId: (await db.query(AzDb.az_liability_loan,
          columns: <String>['id'],
          where: 'liability_id = ?', whereArgs: <Object?>[id])).first['id']! as int,
      isInstallment: false,
      sub: (await db.query(AzDb.az_liability_loan,
          where: 'liability_id = ?', whereArgs: <Object?>[id])).first,
      main: <String, Object?>{'start_date': now},
    );
    for (final int pen in <int>[20, 50, 60]) {
      await liability.prepayLoanIn(
        db,
        liabilityId: id,
        repaidAmount: 128.01,
        repaidAt: DateTime.now(),
        repayAccountId: accountId,
        payCurrentTerm: false,
        hasPenalty: true,
        penaltyOverride: pen.toDouble(),
      );
    }
    expect(await loss(id), '130.00', reason: '20 + 50 + 60 逐分累加');
    final List<Map<String, Object?>> rows = await db.query(
      AzDb.az_liability_loan_repay,
      where: 'liability_id = ? AND state = ?',
      whereArgs: <Object?>[id, 'paid'],
    );
    for (final Map<String, Object?> r in rows) {
      expect(double.parse(r['repaid_amount'] as String) -
          double.parse(r['principal_part'] as String),
          closeTo(double.parse(r['penalty_amount'] as String), 0.000001),
          reason: '实还 − 本金必须恰好等于违约金，不留浮点尾差');
    }
  });

  test('撤回后亏损逐分回溯', () async {
    final int id = await newLoan();
    await insertPaid(id, repaid: '128.01', principal: '108.01',
        penalty: '20.00');
    expect(await loss(id), '20.00');
    final AzWithdrawOutcome undo =
        await liability.withdrawLastRepayIn(db, liabilityId: id);
    expect(undo.amount, 128.01);
    expect(await loss(id), '0.00');
  });

  test('既有金额口径不变：参考值、两位小数形态、静态结构', () {
    // _floor2 加 epsilon 只是抗乘法噪声，参考值仍是 21.39。
    expect(AzLiabilityService.penaltyEstimate(4300, 0.005), 21.39);
    final String svc = File('lib/service/ledger/az_liability_service.dart')
        .readAsStringSync();
    expect(svc.contains("import 'package:yuan/utils/money.dart';"), isTrue);
    expect(svc.contains('(v * 100 + 1e-6).floorToDouble() / 100'), isTrue,
        reason: '_floor2 抗 (v*100) 的 IEEE754 噪声');
    expect(svc.contains('static int _cents(Object? v)'), isTrue);
    expect(svc.contains('static String _formatCents(int cents)'), isTrue);
    expect(svc.contains('_formatCents(Money.parse(Money.fromYuan('), isTrue,
        reason: '_s 按十进制字面量归位到分');
    expect(svc.contains('int totalCents = 0;'), isTrue,
        reason: '总亏损累加全程整数分');
    expect(svc.contains('return _formatCents(totalCents < 0 ? 0 : totalCents);'),
        isTrue);
    expect(svc.contains('total += _num('), isFalse,
        reason: '不再用 double 累加金额');
  });
}
