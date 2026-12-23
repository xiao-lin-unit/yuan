import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/account/account_db.dart';
import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/database/flow/flow_dao.dart';
import 'package:yuan/database/flow/flow_record.dart';
import 'package:yuan/service/account/account_controller.dart';
import 'package:yuan/service/account/account_ledger.dart';
import 'package:yuan/service/core/image_transaction.dart';
import 'package:yuan/service/core/unit_of_work.dart';
import 'package:yuan/service/flow/flow_catalog.dart';
import 'package:yuan/service/image/image_category.dart';
import 'package:yuan/service/image/image_ref.dart';
import 'package:yuan/service/image/image_service.dart';
import 'package:yuan/utils/money.dart';

/// 收支单据的唯一写入口（IF-F01 / F02 / F03）。
/// 【所属模块】service/flow · 写入
/// 【实现功能】记一笔支出 / 收入：单据 INSERT + 1 条账户流水同事务；删除：物理删单据 + 物理删对应流水 + 反向回滚账户累计值，不写 adjustment 冲正。
/// 【使用限制】写动作全部走 UnitOfWork.run；`*In` 方法第一参数收 DatabaseExecutor、不自建事务；删除只作用于 ref_type + ref_id 命中的那一条本模块流水，其它模块 / 动作的流水不删不改（F13）。
/// 【入参与结果】构造收 uow / dao / catalog / ledger / accountController / imageTx；recordExpense / recordIncome 收草稿返回单据 id；deleteRecord 收 id 返回 void；都要 await。
/// 【异常与调用方处理】金额 <= 0 / 账户不存在 / 单据不存在抛 ArgumentError 或 StateError；DAO 异常原样上抛且整条事务回滚，调用方自行 try/catch 提示用户、保持界面旧值。
class FlowWriteController {
  FlowWriteController({
    required this.uow,
    required this.dao,
    required this.catalog,
    required this.ledger,
    required this.accountController,
    required this.imageTx,
  });

  /// 装配点那份事务编排器（启动期唯一性校验用）。
  final UnitOfWork uow;
  final FlowDao dao;
  final FlowCatalog catalog;
  final AccountLedger ledger;
  final AccountController accountController;
  final ImageTransaction imageTx;

  /// 记一笔支出（页面入口，内部开事务，提交后才刷新两侧快照）。
  Future<int> recordExpense(FlowRecordDraft draft) async {
    late int id;
    // 统一走图片两阶段提交（落盘 → 同事务写单据 + 流水 → commit / 回滚
    // discard 删新图）；无图时 entries 为空，plan 只是空计划。
    await imageTx.run<int>(
      category: ImageCategory.receipt,
      entries: draft.imageCandidate == null
          ? const <ImageEntry>[]
          : <ImageEntry>[NewImage(draft.imageCandidate!)],
      existing: const <ImageRef>[],
      body: (ImageCommitPlan plan, DatabaseExecutor txn) async {
        id = await recordExpenseIn(
          txn,
          draft,
          imageRef: plan.refs.isEmpty ? null : plan.refs.first.encode(),
        );
        return id;
      },
      afterCommit: _refresh,
    );
    return id;
  }

  Future<void> _refresh() async {
    await catalog.load();
    await accountController.load();
  }

  /// 记一笔收入（页面入口）。
  Future<int> recordIncome(FlowRecordDraft draft) async {
    late int id;
    await imageTx.run<int>(
      category: ImageCategory.receipt,
      entries: draft.imageCandidate == null
          ? const <ImageEntry>[]
          : <ImageEntry>[NewImage(draft.imageCandidate!)],
      existing: const <ImageRef>[],
      body: (ImageCommitPlan plan, DatabaseExecutor txn) async {
        id = await recordIncomeIn(
          txn,
          draft,
          imageRef: plan.refs.isEmpty ? null : plan.refs.first.encode(),
        );
        return id;
      },
      afterCommit: _refresh,
    );
    return id;
  }

  /// 删除单据（页面入口）：真撤销，不写冲正流水、不进回收站。
  Future<void> deleteRecord(int recordId) => uow.run(
        (DatabaseExecutor txn) => deleteRecordIn(txn, recordId),
        afterCommit: _refresh,
      );

  /// 事务内记一笔支出（IF-F01）。
  /// 【所属模块】service/flow · 写入（IF-F01）
  /// 【实现功能】按账户类别推导 settle_entry_type，同事务插单据 + 写唯一一条账户流水（K2 走 credit_spend，其余 expense）。
  /// 【使用限制】必须在 UnitOfWork.run 内调用；金额必须 > 0；新增表单不填 settle_entry_type（F9-a）。
  /// 【入参与结果】txn / draft 必填；返回 `Future<int>` 单据 id，调用方必须 await 后填 ref_id。
  /// 【异常与调用方处理】金额 / 账户异常原样上抛并回滚整个事务，调用方自行 try/catch。
  Future<int> recordExpenseIn(
    DatabaseExecutor txn,
    FlowRecordDraft draft, {
    String? imageRef,
  }) =>
      _recordIn(txn, draft, expense: true, imageRef: imageRef);

  /// 事务内记一笔收入（IF-F02）。
  /// 【所属模块】service/flow · 写入（IF-F02）
  /// 【实现功能】同事务插单据 + 写一条 income 入账流水；不属于收入的进账走各自模块，不写收支单据（F10）。
  /// 【使用限制】必须在 UnitOfWork.run 内调用；金额必须 > 0。
  /// 【入参与结果】txn / draft 必填；返回 `Future<int>` 单据 id。
  /// 【异常与调用方处理】同 recordExpenseIn。
  Future<int> recordIncomeIn(
    DatabaseExecutor txn,
    FlowRecordDraft draft, {
    String? imageRef,
  }) =>
      _recordIn(txn, draft, expense: false, imageRef: imageRef);

  Future<int> _recordIn(
    DatabaseExecutor txn,
    FlowRecordDraft draft, {
    required bool expense,
    String? imageRef,
  }) async {
    if (draft.amount <= 0) throw ArgumentError('金额必须大于 0');
    final List<Map<String, Object?>> rows = await txn.query(
      AccountDb.accountsTable,
      columns: <String>['kind'],
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[draft.accountId],
      limit: 1,
    );
    if (rows.isEmpty) throw StateError('账户不存在，不能记这笔收支');
    final AccountKind accountKind =
        AccountKind.fromDb(rows.first['kind'] as String?);
    final bool isCredit = accountKind == AccountKind.credit;
    final String settleType = !expense
        ? 'income'
        : (isCredit ? 'credit_spend' : 'expense');

    final int recordId = await dao.insert(
      txn,
      FlowRecord(
        kind: draft.kind,
        amount: draft.amount,
        categoryId: draft.categoryId,
        accountId: draft.accountId,
        occurredAt: draft.occurredAt,
        counterparty: draft.counterparty,
        note: draft.note,
        imageRef: imageRef,
        taxable: draft.taxable,
        reimburseState: expense
            ? draft.reimburseState
            : FlowReimburseState.none,
        settleEntryType: settleType,
        createdAt: DateTime.now(),
      ),
    );
    if (recordId <= 0) throw StateError('收支单据写入未生效');

    final bool nonBinding = expense &&
        accountKind == AccountKind.restricted &&
        !accountController
            .payableAccountsFor(draft.categoryId)
            .any((AccountRecord a) => a.id == draft.accountId);

    if (expense && isCredit) {
      // 信用卡消费当天不计进「这个月一共花了多少」，还款月由 credit_repay 计一次。
      await ledger.spend(
        txn,
        accountId: draft.accountId,
        amount: draft.amount,
        categoryId: draft.categoryId,
        payee: draft.counterparty,
        note: draft.note,
        occurredAt: draft.occurredAt,
        imageRef: imageRef,
        refType: draft.kind.refType,
        refId: recordId,
      );
    } else if (expense) {
      await ledger.debit(
        txn,
        accountId: draft.accountId,
        amount: draft.amount,
        entryType: AccountEntryType.expense,
        occurredAt: draft.occurredAt,
        categoryId: draft.categoryId,
        payee: draft.counterparty,
        note: draft.note,
        imageRef: imageRef,
        nonBinding: nonBinding,
        refType: draft.kind.refType,
        refId: recordId,
      );
    } else {
      await ledger.credit(
        txn,
        accountId: draft.accountId,
        amount: draft.amount,
        entryType: AccountEntryType.income,
        occurredAt: draft.occurredAt,
        categoryId: draft.categoryId,
        payee: draft.counterparty,
        note: draft.note,
        imageRef: imageRef,
        refType: draft.kind.refType,
        refId: recordId,
      );
    }
    return recordId;
  }

  /// 事务内删除单据（IF-F03 / F13）：真撤销五步。
  /// 【所属模块】service/flow · 写入（IF-F03）
  /// 【实现功能】① 按 ref_type + ref_id 删本模块那一条流水；② 反向回滚 accounts.balance 与 current_period_spent；③ 平移该账户后续 balance_after；④ 清理指向本单的 reimburse_of；⑤ 物理删单据行。
  /// 【使用限制】必须在 UnitOfWork.run 内调用；不写 adjustment 冲正记录；只删 entry_type 为 expense / credit_spend / income 且 ref_id = 本单的那一条流水。
  /// 【入参与结果】txn / recordId 必填；返回 Future<void>，调用方必须 await。
  /// 【异常与调用方处理】单据不存在 / 关联流水缺失抛 StateError 并整体回滚；SQL 异常原样上抛。
  Future<void> deleteRecordIn(DatabaseExecutor txn, int recordId) async {
    final FlowRecord? record = await dao.byId(txn, recordId);
    if (record == null) throw StateError('收支单据不存在');
    final List<Map<String, Object?>> entries = await txn.query(
      AccountDb.entriesTable,
      where: 'ref_type = ? AND ref_id = ? '
          "AND entry_type IN ('expense','credit_spend','income')",
      whereArgs: <Object?>[record.kind.refType, recordId],
      orderBy: 'id ASC',
      limit: 1,
    );
    if (entries.isEmpty) throw StateError('找不到对应的账户流水，不能删除单据');
    final Map<String, Object?> entry = entries.first;
    final int entryId = entry['id'] as int;
    final int accountId = entry['account_id'] as int;
    final int amountCents = Money.centsOfText(entry['amount']);
    final AccountDirection direction =
        AccountDirection.fromDb(entry['direction'] as String?);
    final String entryType = entry['entry_type'] as String;
    final int occurredAt = entry['occurred_at'] as int;

    final List<Map<String, Object?>> accounts = await txn.query(
      AccountDb.accountsTable,
      columns: <String>['kind', 'balance'],
      where: 'id = ?',
      whereArgs: <Object?>[accountId],
      limit: 1,
    );
    if (accounts.isEmpty) throw StateError('账户不存在，不能回滚余额');
    final AccountBalanceRule rule = AccountBalanceRule.of(
      AccountKind.fromDb(accounts.first['kind'] as String?),
    );
    // 该笔带来的累计值增量；删掉它 = 减回这个增量（支出加回、收入扣回、
    // 信用卡消费把已用额度减回），与 append 的 deltaCents 同源。
    final int delta = rule.deltaCents(direction, amountCents);
    final int now = DateTime.now().millisecondsSinceEpoch;

    // ① 删流水；② 反向回滚 accounts.balance（同步 revision / updated_at）。
    await txn.delete(
      AccountDb.entriesTable,
      where: 'id = ?',
      whereArgs: <Object?>[entryId],
    );
    final int balanceCents =
        Money.centsOfText(accounts.first['balance']) - delta;
    final int affected = await txn.rawUpdate(
      'UPDATE ${AccountDb.accountsTable} SET balance = ?, updated_at = ?, '
      'revision = revision + 1 WHERE id = ? AND deleted_at IS NULL',
      <Object?>[Money.fromCents(balanceCents, padZeros: true), now, accountId],
    );
    if (affected == 0) throw StateError('账户余额回滚未生效');

    // 信用卡消费还累加过本期消费额，一并减回（只减本笔，夹到 0）。
    if (entryType == 'credit_spend') {
      final List<Map<String, Object?>> credit = await txn.query(
        AccountDb.creditTable,
        columns: <String>['current_period_spent'],
        where: 'account_id = ?',
        whereArgs: <Object?>[accountId],
        limit: 1,
      );
      if (credit.isNotEmpty) {
        final int spent =
            Money.centsOfText(credit.first['current_period_spent']) -
                amountCents;
        await txn.rawUpdate(
          'UPDATE ${AccountDb.creditTable} SET current_period_spent = ?, '
          'updated_at = ?, revision = revision + 1 WHERE account_id = ?',
          <Object?>[
            Money.fromCents(spent < 0 ? 0 : spent, padZeros: true),
            now,
            accountId,
          ],
        );
      }
    }

    // ③ 时间晚于被删流水的逐笔时点快照整体平移，保持 balance_after 链自洽。
    final List<Map<String, Object?>> later = await txn.query(
      AccountDb.entriesTable,
      columns: <String>['id', 'balance_after'],
      where: 'account_id = ? AND (occurred_at > ? '
          'OR (occurred_at = ? AND id > ?))',
      whereArgs: <Object?>[accountId, occurredAt, occurredAt, entryId],
    );
    for (final Map<String, Object?> row in later) {
      final int afterCents =
          Money.centsOfText(row['balance_after']) - delta;
      await txn.update(
        AccountDb.entriesTable,
        <String, Object?>{
          'balance_after': Money.fromCents(afterCents, padZeros: true),
        },
        where: 'id = ?',
        whereArgs: <Object?>[row['id']],
      );
    }

    // ④ 销账关系随单据消失：只清引用，不动金额与流水。
    await dao.clearReimburseOf(txn, recordId);

    // ⑤ 物理删单据行，不进回收站、不可恢复。
    await dao.delete(txn, recordId);
  }
}
