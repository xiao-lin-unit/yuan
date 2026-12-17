import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/ledger/az_dao.dart';
import 'package:yuan/database/ledger/az_db.dart';
import 'package:yuan/database/ledger/az_record.dart';
import 'package:yuan/screens/ledger/liability_detail/az_liability_detail_context.dart';
import 'package:yuan/screens/ledger/liability_detail/loan_sections.dart';
import 'package:yuan/service/ledger/az_liability_service.dart';
import 'package:yuan/utils/money.dart';

import '../support/db_harness.dart';

/// 地基：金额累计列的整数分收口。
///
/// 旧写法 `_fmt(_num(row['col']) + delta, 2)` 把 TEXT 金额转 double 再相加，
/// 半分边界会被 IEEE754 噪声抹掉一分（19.99 + 0.005 → 19.99）。
/// 累计列统一走 Money.addText；6 位净值 / 成本价口径本轮不动。
void main() {
  group('Money 整数分累计出口', () {
    test('addText：半分边界精确到分，旧 double 路径会丢一分', () {
      // 19.99 + 0.005 在 IEEE754 下是 19.994999999999997，
      // toStringAsFixed(2) 会写成 19.99；整数分口径必须给 20.00。
      expect(Money.addText('19.99', 0.005), '20');
      expect(Money.addText('19.99', 0.005, padZeros: true), '20.00');
      expect(Money.addText('128.01', 19.999999999999986), '148.01');
      expect(Money.addText('128.01', 19.999999999999986, padZeros: true),
          '148.01');
    });

    test('两种字符串形态都能被 parse 读回，且与 format 口径一致', () {
      for (final int cents in <int>[0, 1, 5, 99, 100, 1999, 2000, 142000]) {
        final String plain = Money.fromCents(cents);
        final String padded = Money.fromCents(cents, padZeros: true);
        expect(Money.parse(plain), cents);
        expect(Money.parse(padded), cents);
        expect(plain, Money.format(cents));
      }
      expect(Money.fromCents(-199, padZeros: true), '-1.99');
      expect(Money.parse(Money.fromCents(-199, padZeros: true)), -199);
    });

    test('centsOfText 容错与 num 输入', () {
      expect(Money.centsOfText(null), 0);
      expect(Money.centsOfText(''), 0);
      expect(Money.centsOfText('  '), 0);
      expect(Money.centsOfText('abc'), 0);
      expect(Money.centsOfText('19.99'), 1999);
      expect(Money.centsOfText('19.9'), 1990);
      expect(Money.centsOfText('20'), 2000);
      expect(Money.centsOfText(19.99), 1999);
      expect(Money.centsOfText(2000), 200000);
    });

    test('多笔累计：逐笔转分相加，不引入 double 漂移', () {
      // 库内金额列都是 2 位 TEXT，逐笔 parse 成整数分再累加。
      const List<String> amounts = <String>[
        '0.01', '0.02', '0.03', '0.05', '0.15', '0.25', '0.35',
      ];
      int totalCents = Money.centsOfText('128.01');
      for (final String a in amounts) {
        totalCents += Money.centsOfText(a);
      }
      // 128.01 + 0.86 = 128.87，逐分精确，无 double 尾差。
      expect(Money.fromCents(totalCents, padZeros: true), '128.87');
      expect(Money.format(totalCents), '128.87');
    });

    test('addText 的增量走 MoneyGuard 边界校验', () {
      expect(() => Money.addText('0', double.nan), throwsArgumentError);
      expect(() => Money.addText('0', double.infinity), throwsArgumentError);
    });
  });

  group('真 SQLite 写回', () {
    late Database db;
    setUp(() async => db = await openTestDb());
    tearDown(() async => db.close());

    test('库内 TEXT 旧值 + 增量写回后逐分可读', () async {
      final int now = DateTime.now().millisecondsSinceEpoch;
      final int id = await db.insert(AzDb.az_assets, <String, Object?>{
        'book_id': 'default',
        'asset_class': 'A6',
        'name': '累计列测试',
        'total_gain': '19.99',
        'created_at': now,
        'updated_at': now,
      });
      await db.update(
        AzDb.az_assets,
        <String, Object?>{
          'total_gain': Money.addText('19.99', 0.005, padZeros: true),
        },
        where: 'id = ?',
        whereArgs: <Object?>[id],
      );
      final Map<String, Object?> row = (await db.query(AzDb.az_assets,
          where: 'id = ?', whereArgs: <Object?>[id])).first;
      expect(row['total_gain'], '20.00');
      expect(Money.parse(row['total_gain'] as String?), 2000);
    });
  });

  group('展示层与总亏损同源', () {
    test('azLoanRepayTotals 整数分口径与 recomputeTotalLossIn 对齐', () async {
      final Database db = await openTestDb();
      addTearDown(() async => db.close());
      final int now = DateTime.now().millisecondsSinceEpoch;
      const int lid = 7;
      const int subId = 3;
      await db.insert(AzDb.az_liabilities, <String, Object?>{
        'id': lid,
        'book_id': 'default',
        'liability_type': '贷款',
        'name': '同源口径',
        'total_loss': '0',
        'status': 'normal',
        'created_at': now,
        'updated_at': now,
      });
      await db.insert(AzDb.az_liability_loan, <String, Object?>{
        'id': subId,
        'liability_id': lid,
        'loan_amount': '10000',
        'service_fee': '200',
        'remaining_principal': '5000',
        'opening_paid_terms': 0,
        'opening_repaid_total': '4200.01',
        'opening_repaid_principal': '3000.01',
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
      const List<List<String>> paid = <List<String>>[
        <String>['128.01', '108.01'],
        <String>['256.35', '206.35'],
        <String>['512.07', '462.07'],
      ];
      final List<AzRecord> repayRows = <AzRecord>[];
      for (int i = 0; i < paid.length; i++) {
        final Map<String, Object?> m = <String, Object?>{
          'id': 100 + i,
          'liability_id': lid,
          'sub_liability_id': subId,
          'record_source': 'user',
          'term_no': null,
          'due_at': now,
          'principal_part': paid[i][1],
          'interest_part': '0',
          'fee': '0',
          'penalty_amount': '0',
          'state': 'paid',
          'repaid_at': now,
          'repaid_amount': paid[i][0],
          'remaining_after': '0',
          'manual_adjusted': 0,
          'note': '',
          'created_at': now,
          'updated_at': now,
        };
        await db.insert(AzDb.az_liability_loan_repay, m);
        repayRows.add(AzRecord(AzDb.az_liability_loan_repay, m));
      }
      final AzRecord mainRow = AzRecord(AzDb.az_liabilities,
          <String, Object?>{'id': lid, 'total_loss': '0'});
      final AzRecord subRow = AzRecord(AzDb.az_liability_loan,
          <String, Object?>{
            'id': subId,
            'liability_id': lid,
            'opening_paid_terms': 0,
            'opening_repaid_total': '4200.01',
            'opening_repaid_principal': '3000.01',
            'service_fee': '200',
          });
      final AzData data = AzData(
        assets: const <AzRecord>[],
        liabilities: <AzRecord>[mainRow],
        rowsByTable: <String, List<AzRecord>>{
          AzDb.az_liability_loan_repay: repayRows,
          AzDb.az_liability_loan: <AzRecord>[subRow],
        },
        today: DateTime.now(),
      );
      final AzLiabilityDetailContext ctx = AzLiabilityDetailContext(
        data: data,
        row: mainRow,
        spec: null,
        sub: subRow,
        policy: null,
        plan: null,
        dueTotal: 0,
      );
      final Map<String, double> totals = azLoanRepayTotals(ctx);
      // 4200.01 + 128.01 + 256.35 + 512.07 = 5096.44
      // 3000.01 + 108.01 + 206.35 + 462.07 = 3776.44
      expect(totals['repaidTotal'], 5096.44);
      expect(totals['repaidPrincipal'], 3776.44);

      final String loss = await AzLiabilityService(AzDao())
          .recomputeTotalLossIn(db, liabilityId: lid, isInstallment: false);
      // 恒等式：累计实还 + 服务费 − 累计已还本金
      expect(loss, '1520.00');
      expect(
        Money.fromCents(
            Money.centsOf(totals['repaidTotal']!) +
                20000 -
                Money.centsOf(totals['repaidPrincipal']!),
            padZeros: true),
        loss,
        reason: '详情页累计口径与主表总亏损必须同源、不差一分',
      );
    });
  });

  group('静态契约', () {
    test('9 处累计列全部走 Money，6 位净值口径不动', () {
      String rd(String p) => File(p).readAsStringSync();
      final Map<String, String> files = <String, String>{
        'lib/service/ledger/az_stock_trade_service.dart':
            rd('lib/service/ledger/az_stock_trade_service.dart'),
        'lib/service/ledger/az_fund_trade_service.dart':
            rd('lib/service/ledger/az_fund_trade_service.dart'),
        'lib/service/ledger/az_other_invest_service.dart':
            rd('lib/service/ledger/az_other_invest_service.dart'),
        'lib/service/ledger/az_physical_trade_service.dart':
            rd('lib/service/ledger/az_physical_trade_service.dart'),
        'lib/screens/ledger/liability_detail/loan_sections.dart':
            rd('lib/screens/ledger/liability_detail/loan_sections.dart'),
      };
      // 基金文件保留一处 `_fmt(_num(..., 6))` 是 6 位净值口径，本轮不动；
      // 其余文件不应再有「读库值 → double → _fmt 写回」。
      const Map<String, int> allowedFmtNum = <String, int>{
        'lib/service/ledger/az_stock_trade_service.dart': 0,
        'lib/service/ledger/az_fund_trade_service.dart': 1,
        'lib/service/ledger/az_other_invest_service.dart': 0,
        'lib/service/ledger/az_physical_trade_service.dart': 0,
        'lib/screens/ledger/liability_detail/loan_sections.dart': 0,
      };
      int addTextCount = 0;
      for (final MapEntry<String, String> e in files.entries) {
        expect(e.value.contains("import 'package:yuan/utils/money.dart';"),
            isTrue, reason: '${e.key} 需引入 Money');
        addTextCount += 'Money.addText('.allMatches(e.value).length;
        expect('_fmt(_num('.allMatches(e.value).length,
            allowedFmtNum[e.key],
            reason: '${e.key} 不应再有读库值 + 增量的 double 写回');
      }
      expect(addTextCount, 8,
          reason: '股票2 + 基金3 + 其他投资1 + 实物2；第9处用 fromCents');
      expect(files['lib/service/ledger/az_other_invest_service.dart']!
          .contains('Money.fromCents('), isTrue);
      expect(files['lib/service/ledger/az_other_invest_service.dart']!
          .contains('int totalCents = 0;'), isTrue);
      expect(files['lib/screens/ledger/liability_detail/loan_sections.dart']!
          .contains('repaidTotalCents +='), isTrue);
      // 6 位净值 / 成本价仍走原 _fmt(_num(..., 6))，本轮不动。
      expect(files['lib/service/ledger/az_fund_trade_service.dart']!
              .contains("'buy_nav': _fmt(_num(rows.sub['cost_nav']), 6)"),
          isTrue);
      final String money = rd('lib/utils/money.dart');
      for (final String k in <String>[
        'static int centsOfText(Object? v)',
        'static String fromCents(int cents, {bool padZeros = false})',
        'static String addText(Object? oldText, num delta, {bool padZeros = false})',
      ]) {
        expect(money.contains(k), isTrue, reason: k);
      }
    });
  });
}
