import 'package:flutter_test/flutter_test.dart';

import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/service/account/account_kind_policy.dart';
import 'package:yuan/service/account/credit_statement_period.dart';

/// 地基：账户类别策略（转账白名单 / is_liquid 口径）与信用卡账单周期口径。
void main() {
  AccountRecord acc(int id, AccountKind kind) => AccountRecord(
        id: id,
        kind: kind,
        type: AccountType.defaultTypeFor(kind),
        name: '${kind.dbValue}$id',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );

  group('AccountKindPolicy：四类账户的固定口径', () {
    test('只有流动资金计入「能花的钱」，四类都不可手改', () {
      for (final AccountKind kind in AccountKind.values) {
        final AccountKindPolicy p = AccountKindPolicies.of(kind);
        expect(p.isLiquidEditable, isFalse, reason: '${kind.dbValue} 不可手改');
        expect(
          p.isLiquidDefault,
          kind == AccountKind.liquid,
          reason: '${kind.dbValue} 的 is_liquid 默认值',
        );
      }
    });

    test('只有信用卡不参与转账', () {
      for (final AccountKind kind in AccountKind.values) {
        expect(
          AccountKindPolicies.of(kind).supportsTransfer,
          kind != AccountKind.credit,
        );
      }
      expect(
        () => AccountKindPolicies.of(AccountKind.credit).validateTransfer(
              from: acc(1, AccountKind.credit),
              to: acc(2, AccountKind.liquid),
            ),
        throwsA(isA<StateError>()),
      );
    });

    test('K1 ↔ K3 / K4 双向可转；K3 / K4 的转出叫「提现」', () {
      AccountKindPolicies.of(AccountKind.liquid).validateTransfer(
        from: acc(1, AccountKind.liquid),
        to: acc(2, AccountKind.restricted),
      );
      AccountKindPolicies.of(AccountKind.liquid).validateTransfer(
        from: acc(1, AccountKind.liquid),
        to: acc(2, AccountKind.investment),
      );
      AccountKindPolicies.of(AccountKind.investment).validateTransfer(
        from: acc(2, AccountKind.investment),
        to: acc(1, AccountKind.liquid),
      );
      expect(
        AccountKindPolicies.of(AccountKind.investment).transferOutLabel,
        '提现',
      );
      expect(
        AccountKindPolicies.of(AccountKind.restricted).transferOutLabel,
        '提现',
      );
    });

    test('K3 / K4 之间不能互转（必须过储蓄账户）', () {
      expect(
        () => AccountKindPolicies.of(AccountKind.restricted).validateTransfer(
              from: acc(1, AccountKind.restricted),
              to: acc(2, AccountKind.investment),
            ),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('转出与转入不能是同一个账户', () {
      expect(
        () => AccountKindPolicies.of(AccountKind.liquid).validateTransfer(
              from: acc(1, AccountKind.liquid),
              to: acc(1, AccountKind.liquid),
            ),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('类别中文短名穷尽映射', () {
      expect(accountKindLabel(AccountKind.liquid), '储蓄');
      expect(accountKindLabel(AccountKind.credit), '信用卡');
      expect(accountKindLabel(AccountKind.restricted), '其他资金');
      expect(accountKindLabel(AccountKind.investment), '投资');
    });
  });

  group('信用卡账单周期（creditStatementPeriodOf）', () {
    test('账单日未到：取上一个出账日（上月 S 日）', () {
      final CreditStatementPeriod p =
          creditStatementPeriodOf(DateTime(2026, 12, 16), 20);
      expect(p.key, '2026-11');
      expect(p.end, DateTime(2026, 11, 20));
      expect(p.start, DateTime(2026, 10, 20));
      expect(p.label, '2026-10-20 ~ 2026-11-19');
    });

    test('账单日当天及之后：出账日 = 本月 S 日', () {
      final CreditStatementPeriod p =
          creditStatementPeriodOf(DateTime(2026, 12, 20), 20);
      expect(p.key, '2026-12');
      expect(p.end, DateTime(2026, 12, 20));
      expect(p.start, DateTime(2026, 11, 20));
    });

    test('小月把 31 号钳到月末', () {
      final CreditStatementPeriod p =
          creditStatementPeriodOf(DateTime(2026, 3, 1), 31);
      expect(p.key, '2026-02');
      expect(p.end, DateTime(2026, 2, 28));
      expect(p.start, DateTime(2026, 1, 31));
    });

    test('跨年正确回退', () {
      final CreditStatementPeriod p =
          creditStatementPeriodOf(DateTime(2026, 1, 5), 10);
      expect(p.key, '2025-12');
      expect(p.end, DateTime(2025, 12, 10));
      expect(p.start, DateTime(2025, 11, 10));
    });

    test('账单日越界钳到 1..31，不抛异常', () {
      expect(
        creditStatementPeriodOf(DateTime(2026, 6, 1), 0).statementDay,
        1,
      );
      expect(
        creditStatementPeriodOf(DateTime(2026, 6, 30), 99).statementDay,
        31,
      );
    });

    test('剩余待还不为负（已多还时归 0）', () {
      final CreditStatementPeriod p =
          creditStatementPeriodOf(DateTime(2026, 12, 25), 20);
      final CreditStatementDue due = CreditStatementDue(
        period: p,
        billed: 1000,
        paidSinceStatement: 1200,
        currentBalance: -200,
      );
      expect(due.remaining, 0);
      expect(
        CreditStatementDue(
          period: p,
          billed: 1000,
          paidSinceStatement: 400,
          currentBalance: 900,
        ).remaining,
        600,
      );
    });
  });
}
