import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/account/account_dao.dart';
import 'package:yuan/database/account/account_entry_dao.dart';
import 'package:yuan/database/account/account_db.dart';
import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/service/account/account_controller.dart';
import 'package:yuan/service/account/account_ledger.dart';
import 'package:yuan/service/account/credit_statement_period.dart';
import 'package:yuan/service/core/entity_registry.dart';
import 'package:yuan/service/core/uniqueness_service.dart';
import 'package:yuan/utils/money.dart';
import 'package:yuan/service/core/unit_of_work.dart';

/// 信用卡账户的业务处理器（含信用卡 / 花呗 / 借呗等信用形态）。
///
/// 【为什么单独一个 Controller】信用卡的 `balance` 记的是**已用额度**
/// （欠银行 / 平台的钱），不是「卡里有多少钱」。所以：
///   · 消费 = **出账**，已用额度 **增加**；
///   · 还款 = **入账**，已用额度 **减少**；
///   · 恒等式 `已用额度 = Σ出账 − Σ入账`，没有「期初已用额度」。
/// 规则是 [AccountBalanceRule.credit]，与储蓄类正好相反。把它和
/// SavingsAccountController 分开，是为了让每条业务规则都能在一个
/// 文件里读全，不出现「三类账户共用一条公式」的隐式假设。
///
/// 【还款 ≠ 转账，这是本类最重要的边界】转账是「钱从 A 到 B，两边都是
/// 自己的资产」；还款是「自己的钱去抵消一笔欠款」：
///   · 来源账户按 **savings** 规则扣余额；
///   · 信用卡按 **credit** 规则减已用额度；
///   · 两条流水用同一个 group 配对，但类型都是 `creditRepay`，
///     **不标** `transfer_out/in`，避免被当成普通转账计入统计；
///   · 还款金额不得超过当前已用额度（溢缴款属于另一类业务）。
///
/// 【本类只做记录，不算利息】软件不计算任何利息 / 费用：消费记一笔、
/// 还款记一笔。用户若要把息费留痕，在还款表单「其中利息」自行填写，
/// 它只是还款金额的一部分 + 本金上限校验 + 备注留痕，不生成额外流水。
///
/// 【动态逻辑说明，按项目约定写清】本类不是 ChangeNotifier：页面只 watch
/// 共享账本 [AccountController]。每个方法固定 4 步：校验 → `uow.run`
/// 单事务内调 [AccountLedger] 组合接口写入 → 失败整体回滚 →
/// 提交成功后 `catalog.refresh` 通知页面。
class CreditCardAccountController {
  CreditCardAccountController(
    this.db,
    this.dao,
    this.entryDao,
    this.catalog, {
     UnitOfWork? uow,
    AccountLedger? ledger,
    UniquenessService? uniqueness,
  })  : uow = uow ?? UnitOfWork(db),
        ledger = ledger ?? AccountLedger(entryDao),
        uniqueness = uniqueness ?? const UniquenessService();

  final Database db;
  final AccountDao dao;
  final AccountEntryDao entryDao;
  final AccountController catalog;

  /// 与储蓄类处理器共享同一个事务编排入口，跨模块组合才能同事务。
  final UnitOfWork uow;

  /// 启动期契约校验用：暴露实际持有的 UnitOfWork，供装配点做 identical 判定。
  /// 生产代码不要用它取 uow 自己开事务，一律注入装配点那份。
  UnitOfWork get uowForCheck => uow;

  /// 与储蓄类处理器共享同一个记账功能接口：出账 / 入账只有一套。
  final AccountLedger ledger;

  /// 名称查重的写侧真源（与分类 / 资债共用）。
  final UniquenessService uniqueness;

  /// 新增 / 编辑信用卡账户。
  ///
  /// 【本类别专属校验】
  ///   · [type] 必须出现在 `AccountType.allowedTypesFor(credit)` 清单里
  ///     （信用卡 / 花呗 / 借呗，不含「其他」）；
  ///   · 总额度、账单日、还款日必填且合法；
  ///   · 关联还款账户若填写，必须是流动资金账户（受限账户不能自由取钱）；
  ///   · 信用卡**不允许开户初始余额**，也不写 `opening` 流水；
  ///   · `is_liquid` / `include_in_net_worth` 恒 false（欠款不是资产）。
  /// 借呗是现金贷，放款应「流动资金账户入账 + 负债增加」两笔联动；
  /// 本轮只登记形态，不开放「借呗直接消费」，等负债模块一起做。
  Future<int> save({
    int? id,
    required AccountType type,
    required String name,
    required double creditLimit,
    required int statementDay,
    required int dueDay,
    int? repayAccountId,
    double minPaymentRate = 0.1,
    String note = '',
    String bookId = AccountDao.defaultBookId,
  }) async {
    if (name.trim().isEmpty) throw ArgumentError('账户名称不能为空');
    if (!type.supports(AccountKind.credit)) {
      throw ArgumentError('账户形态与信用卡账户不匹配');
    }
    if (creditLimit <= 0) throw ArgumentError('请填写信用卡总额度');
    if (statementDay < 1 || statementDay > 31 || dueDay < 1 || dueDay > 31) {
      throw ArgumentError('请填写账单日与还款日（1 ~ 31）');
    }
    if (minPaymentRate < 0 || minPaymentRate > 1) {
      throw ArgumentError('最低还款比例需在 0 ~ 1 之间');
    }
    if (repayAccountId != null) {
      final AccountRecord? repay = await dao.byId(db, repayAccountId);
      if (repay == null || repay.kind != AccountKind.liquid) {
        throw ArgumentError('还款账户需选择流动资金账户');
      }
    }

    final AccountRecord? old = id == null ? null : await dao.byId(db, id);
    if (old != null && old.kind != AccountKind.credit) {
      throw StateError('不能把储蓄类账户改成信用卡账户');
    }
    final DateTime now = DateTime.now();
    final AccountRecord record = AccountRecord(
      id: id,
      bookId: old?.bookId ?? bookId,
      kind: AccountKind.credit,
      type: type,
      name: name.trim(),
      // 已用额度恒由流水写；insert/update 都不覆写。
      balance: old?.balance ?? 0,
      initialBalance: 0,
      creditLimit: creditLimit,
      statementDay: statementDay,
      dueDay: dueDay,
      repayAccountId: repayAccountId,
      minPaymentRate: minPaymentRate,
      note: note,
      isLiquid: false,
      includeInNetWorth: false,
      sortOrder: old?.sortOrder ?? catalog.all.length,
      archived: old?.archived ?? false,
      deletedAt: old?.deletedAt,
      deleteReason: old?.deleteReason,
      createdAt: old?.createdAt ?? now,
      updatedAt: now,
      revision: (old?.revision ?? 0) + 1,
    );

    int savedId = 0;
    await uow.run(
      (txn) async {
        await uniqueness.assertUnique(
          txn,
          EntityKind.account,
          name: name,
          excludeId: id,
          bookId: record.bookId,
        );
        if (id == null) {
          savedId = await dao.insert(txn, record);
          if (savedId <= 0) throw StateError('账户写入未生效');
        } else {
          final int affected = await dao.update(txn, record);
          if (affected == 0) throw StateError('账户更新未生效');
          savedId = id;
        }
      },
      afterCommit: () => catalog.refresh(touched: <int>{savedId}),
    );
    return savedId;
  }

  /// 消费出账：direction = `out`，信用卡规则下已用额度 **+amount**。
  /// 这是「信用卡已用金额是出账金额」的入口，但底层**复用统一的
  /// [AccountLedger.debit] 出账接口**；规则由门面按账户类别推导，
  /// 不再在本类另写一套出账逻辑。
  ///
  /// 边界：金额 > 0、账户必须是信用卡。额度不足不硬拦（4.7 的口径是
  /// 提示而不是拦住），界面会显示可用额度供用户核对。
  Future<void> spend({
    required int accountId,
    required double amount,
    String note = '',
    int? categoryId,
    String payee = '',
    DateTime? occurredAt,
  }) async {
    if (amount <= 0) throw ArgumentError('消费金额必须大于 0');
    final AccountRecord? account = await dao.byId(db, accountId);
    if (account == null || account.kind != AccountKind.credit) {
      throw StateError('仅信用卡账户支持消费出账');
    }
    final DateTime at = occurredAt ?? DateTime.now();
    await uow.run(
      (txn) async {
        // 先归零再记本期消费（枚-10）：按**打开 / 操作时的当前日**判跨账单日，
        // 与启动装配的 rollAllStatements 同一时点口径；不用 occurredAt，
        // 否则补记历史消费会把周期键倒回旧月份、下次打开又归零一次，
        // 把这笔补记消费静默清掉。三列只是当期缓存，不按发生日分周期。
        await rollStatement(accountId);
        // 消费与还款共用同一个出账接口 [AccountLedger.debit]。
        await ledger.spend(
          txn,
          accountId: accountId,
          amount: amount,
          note: note,
          categoryId: categoryId,
          payee: payee,
          occurredAt: at,
        );
      },
      afterCommit: () => catalog.refresh(touched: <int>{accountId}),
    );
  }

  /// 立即还款：**独立实现，不调用 SavingsAccountController.transfer**。
  ///
  /// 【只记录，不算利息】软件不计算任何利息 / 费用。[amount] 是这次从
  /// 储蓄卡一共出去的钱，[interest] 是**用户按银行账单自行填写**的
  /// 「其中利息」——它只是 amount 的一部分，不额外生成流水。
  ///
  /// 还款恒定 **2 条等值流水**（C9-c）：来源储蓄卡 `credit_repay/out`、
  /// 信用卡 `credit_repay/in`，金额都等于 amount，同事务、
  /// `transfer_group_id` 配对；`interest=0` 不退化。
  ///
  /// 【工作逻辑】
  ///   1. 校验：目标是信用卡、来源是流动资金账户、0 ≤ interest < amount；
  ///      principal = amount − interest 不得超过当前已用额度
  ///      （本息合计允许大于已用额度，差额就是用户填的息费）；
  ///   2. interest > 0 时把它拼进两条流水的备注，作为用户自己填的息费
  ///      留痕，日后可查；软件不据此算任何数、不生成第三条流水；
  ///   3. `uow.run` 单事务内写两条流水，任一腿失败整体回滚；
  ///   4. 提交后刷新两个账户快照。
  ///
  /// 【边界】息费金额由用户按账单填，软件不替银行算、不联网查；支出统计
  /// 按还款类 `credit_repay` 对 amount 计一次（硬-16），不双计。
  Future<void> repay({
    required int creditCardId,
    required int fromAccountId,
    required double amount,
    double interest = 0,
    String note = '',
    DateTime? occurredAt,
  }) async {
    if (amount <= 0) throw ArgumentError('还款金额必须大于 0');
    if (interest < 0) throw ArgumentError('利息金额不得为负数');
    if (interest >= amount) {
      throw ArgumentError('利息金额需小于还款金额（本金必须大于 0）');
    }
    // principal 只用于「本金不超过已用额度」的上限校验，不再拆成多条流水。
    final double principal = amount - interest;
    final AccountRecord? card = await dao.byId(db, creditCardId);
    final AccountRecord? from = await dao.byId(db, fromAccountId);
    if (card == null || card.kind != AccountKind.credit) {
      throw StateError('还款目标需为信用卡账户');
    }
    if (from == null || from.kind != AccountKind.liquid) {
      throw StateError('还款来源需为流动资金账户');
    }
    // 只对「本金」做上限校验：本息合计可以大于已用额度（差额是利息）。
    if (principal > card.balance + 0.000001) {
      throw ArgumentError('本金不能超过当前已用额度');
    }

    final DateTime at = occurredAt ?? DateTime.now();
    // 用户填的「其中利息」是唯一的息费来源：软件不算利息，只把它写进
    // 两条等值流水的备注，供日后按「借钱的成本」核对，不生成第三条流水。
    final String interestTag = '其中利息 ${interest.toStringAsFixed(2)} 元';
    final String entryNote = interest > 0
        ? (note.trim().isEmpty
            ? interestTag
            : '${note.trim()}（$interestTag）')
        : note;
    await uow.run(
      (txn) async {
        // 2 条等值流水由门面组合「出账 + 入账」生成，与消费共用根接口。
        await ledger.repay(
          txn,
          creditCardId: creditCardId,
          fromAccountId: fromAccountId,
          amount: amount,
          note: entryNote,
          occurredAt: at,
        );
      },
      afterCommit: () =>
          catalog.refresh(touched: <int>{fromAccountId, creditCardId}),
    );
  }

  /// 已用额度校准（信用卡专属，与储蓄类的「余额调整」分开）。
  ///
  /// 【方向判断相反】`delta > 0` 表示已用额度要增加，对应**出账**；
  /// `delta < 0` 表示要减少，对应**入账**。两条判断刻意不抽公共函数，
  /// 免得以后有人「顺手复用」把两套规则又合回去。
  /// 必须填原因（DDL 对 `adjustment` 有 CHECK），差额为 0 不写流水。
  Future<void> adjustUsedAmount({
    required int accountId,
    required double actualUsed,
    required String reason,
    DateTime? occurredAt,
  }) async {
    if (reason.trim().isEmpty) throw ArgumentError('请填写校准原因');
    final AccountRecord? account = await dao.byId(db, accountId);
    if (account == null || account.kind != AccountKind.credit) {
      throw StateError('仅信用卡账户支持已用额度校准');
    }
    final double delta = actualUsed - account.balance;
    if (delta == 0) return;
    final DateTime at = occurredAt ?? DateTime.now();
    await uow.run(
      (txn) async {
        // 信用卡「已用额度增加 = 出账」与储蓄类方向相反，
        // 由门面按账户类别统一推导规则，本类不另写一套。
        await ledger.adjust(
          txn,
          accountId: accountId,
          delta: -delta,
          reason: reason.trim(),
          occurredAt: at,
        );
      },
      afterCommit: () => catalog.refresh(touched: <int>{accountId}),
    );
  }

  /// 调整总额度：只改属性，不动累计值、不写流水（额度不是余额）。
  Future<void> setCreditLimit(int accountId, double limit) async {
    if (limit <= 0) throw ArgumentError('信用额度必须大于 0');
    final AccountRecord? old = await dao.byId(db, accountId);
    if (old == null || old.kind != AccountKind.credit) {
      throw StateError('仅信用卡账户支持调整额度');
    }
    await uow.run(
      (txn) async {
        final int affected = await dao.update(
          txn,
          old.copyWith(
            creditLimit: limit,
            updatedAt: DateTime.now(),
            revision: old.revision + 1,
          ),
        );
        if (affected == 0) throw StateError('额度写入未生效');
      },
      afterCommit: () => catalog.refresh(touched: <int>{accountId}),
    );
  }

  /// IF-A09 / 契-13：账单周期滚动的唯一入口。打开应用（启动时）或
  /// 登记挂卡分期（IF-A12）时按 `last_period_key` 判跨账单日：
  /// 只归零方案 A 两列、再进新周期，**不写任何流水、不算息费**。
  ///
  /// 【边界】软件不计算利息 / 费用，也不生成自动息费流水；本期应还是
  /// 打开时按流水现算的展示值（G9 / 契-13）。息费若发生，由用户在还款
  /// 表单「其中利息」自行填写，不在本动作里补记。
  /// 【所属模块】service/account · 信用卡账单周期
  /// 【实现功能】按 statement_day 推导周期键，跨期时同事务归零
  ///             current_period_spent / period_installed_amount 并更新键。
  /// 【使用限制】全库唯一入口，嵌套调用自动并入外层事务；不做定时归零；
  ///             归零只清两列快照，不写流水、不改 balance。
  /// 【入参与结果】收信用卡账户 id 与可选 at（测试注入）；返回 Future<void>。
  /// 【异常与调用方处理】非信用卡抛 StateError；DB 异常上抛并整体回滚。
  Future<void> rollStatement(
    int creditCardId, {
    DateTime? at,
  }) async {
    final DateTime now = at ?? DateTime.now();
    await uow.run(
      (txn) async {
        final AccountRecord? card = await dao.byId(txn, creditCardId);
        if (card == null || card.kind != AccountKind.credit) {
          throw StateError('仅信用卡账户支持账单出账');
        }
        final List<Map<String, Object?>> sub = await txn.query(
          AccountDb.creditTable,
          columns: <String>['last_period_key', 'statement_day'],
          where: 'account_id = ?',
          whereArgs: <Object?>[creditCardId],
          limit: 1,
        );
        if (sub.isEmpty) return;
        // 【修复】旧实现只比 now 的 YYYY-MM，账单日形同虚设（设 20 号却在
        // 每月 1 号就归零）。周期键改由 statement_day 推导：只有真的跨过
        // 账单日才换 key，与草案 4 节第 3 条「账单日所在自然月」一致。
        final int statementDay =
            (sub.first['statement_day'] as num?)?.toInt() ?? 1;
        final String period = creditStatementPeriodOf(now, statementDay).key;
        if (sub.first['last_period_key'] == period) return;  // 本周期已滚动

        final int stamp = now.millisecondsSinceEpoch;
        await txn.rawUpdate(
          'UPDATE ${AccountDb.creditTable} SET current_period_spent = ?, '
          'period_installed_amount = ?, last_period_key = ?, '
          'updated_at = ?, revision = revision + 1 WHERE account_id = ?',
          <Object?>['0', '0', period, stamp, creditCardId],
        );
      },
      afterCommit: () => catalog.refresh(touched: <int>{creditCardId}),
    );
  }

  /// 启动打开应用时对所有未软删信用卡跑一次 [rollStatement]。
  /// 与「登记挂卡分期前先归零」共用同一接口，不是第二套归零逻辑。
  Future<void> rollAllStatements({DateTime? at}) async {
    for (final AccountRecord a in catalog.all) {
      final int? id = a.id;
      if (id == null ||
          a.kind != AccountKind.credit ||
          a.isDeleted ||
          a.archived) {
        continue;
      }
      await rollStatement(id, at: at);
    }
  }

  /// IF-A12：登记挂卡分期**写入负债侧之前**的方案 A 校验与累加（契-9 / 枚-10）。
  /// 【所属模块】service/account · 信用卡方案 A
  /// 【实现功能】先调 rollStatement 判跨账单日归零，再校验
  ///             `installment_amount ≤ current_period_spent − period_installed_amount`，
  ///             通过后同事务累加 period_installed_amount。
  /// 【使用限制】必须在负债侧写入口的事务内调用；三列只是当期缓存、不是第二真源；
  ///             金额全程走 Money 整数分；不挂卡分期由调用方跳过，不进本接口。
  /// 【入参与结果】收 txn / 信用卡 id / 分期总额（元）；返回 Future<void>。
  /// 【异常与调用方处理】非信用卡、次表缺行、超可分期额抛 ArgumentError / StateError，
  ///             由外层事务整体回滚；DB 异常上抛。
  Future<void> validateInstallmentIn(
    DatabaseExecutor txn, {
    required int creditCardId,
    required double installmentAmount,
  }) async {
    if (installmentAmount <= 0) throw ArgumentError('分期总额必须大于 0');
    // 先归零再记本期消费：打开 / 操作时判跨账单日，不另做定时归零。
    await rollStatement(creditCardId);
    final List<Map<String, Object?>> rows = await txn.query(
      AccountDb.creditTable,
      columns: <String>['current_period_spent', 'period_installed_amount'],
      where: 'account_id = ?',
      whereArgs: <Object?>[creditCardId],
      limit: 1,
    );
    if (rows.isEmpty) throw StateError('找不到这张信用卡的次表记录');
    final int spent = Money.parse(
        rows.first['current_period_spent'] as String?);
    final int installed = Money.parse(
        rows.first['period_installed_amount'] as String?);
    final int available = spent - installed;
    final int amountCents = Money.centsOf(installmentAmount);
    if (amountCents > available) {
      throw ArgumentError('本期可分期额只有 '
          '${Money.format(available < 0 ? 0 : available)} 元，'
          '这笔分期 ${Money.format(amountCents)} 元超出本期消费额');
    }
    await txn.rawUpdate(
      'UPDATE ${AccountDb.creditTable} SET period_installed_amount = ?, '
      'updated_at = ?, revision = revision + 1 WHERE account_id = ?',
      <Object?>[
        Money.fromCents(installed + amountCents),
        DateTime.now().millisecondsSinceEpoch,
        creditCardId,
      ],
    );
  }

  /// 本期应还（G9 / 契-13：打开时现算的展示值，不落表、不预生成计划行）。
  /// 【所属模块】service/credit_card · 账单展示值（组合读取）
  /// 【实现功能】按 `statement_day` 切出账单周期，取「出账日 00:00 时的
  ///             累计欠款」作本期账单应还额，再算出账后已还与剩余待还；
  ///             不建账单表、不写流水、不改 `last_period_key`。
  /// 【使用限制】只读。息费以用户按银行账单填的为准，本方法不替银行计息；
  ///             `due_day` 只影响还款提醒日期，不参与本期应还金额计算；
  ///             周期边界只认 `statement_day`。
  /// 【入参与结果】accountId 必填，`at` 可选（测试注入）；返回
  ///             `CreditStatementDue`（单位元），调用方必须 await，
  ///             界面须标注「以账单为准」。
  /// 【异常与调用方处理】账户不存在或不是信用卡抛 StateError；DB 异常
  ///             原样上抛。调用方需自行 try/catch 提示用户，并处理
  ///             「账单金额为 0」「出账后又有新消费」两种展示边界。
  Future<CreditStatementDue> statementDue(
    int accountId, {
    DateTime? at,
  }) async {
    final AccountRecord? card = await dao.byId(db, accountId);
    if (card == null || card.kind != AccountKind.credit) {
      throw StateError('仅信用卡账户支持本期应还');
    }
    final DateTime now = at ?? DateTime.now();
    final CreditStatementPeriod period =
        creditStatementPeriodOf(now, card.statementDay ?? 1);
    final double billed =
        await entryDao.balanceBefore(db, accountId, period.end);
    final double paid = await entryDao.repaidSince(db, accountId, period.end);
    return CreditStatementDue(
      period: period,
      billed: billed,
      paidSinceStatement: paid,
      currentBalance: card.balance,
    );
  }
}
