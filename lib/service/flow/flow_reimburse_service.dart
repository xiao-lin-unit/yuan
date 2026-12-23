import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/flow/flow_dao.dart';
import 'package:yuan/database/flow/flow_record.dart';
import 'package:yuan/service/core/unit_of_work.dart';
import 'package:yuan/service/flow/flow_catalog.dart';

/// 报销到账销账（IF-F04 / F10-a）。
/// 【所属模块】service/flow · 报销
/// 【实现功能】把一条待报销支出整体销账：写一条带 reimburse_of 的冲减留痕单、支出单 pending→settled；不计收入统计、不写第二条收入流水。
/// 【使用限制】资金回账由账户侧入口记录，靠 ref_id 对齐；本服务不碰账户余额、不做部分销账（E-F01 选项 A）。
/// 【入参与结果】构造收 uow / dao / catalog；settleReimbursement 收支出单 id、到账账户 id 与到账日，返回新留痕单 id。
/// 【异常与调用方处理】支出单不存在 / 不是待报销状态抛 StateError 并整体回滚；调用方自行 try/catch 提示用户。
class FlowReimburseService {
  const FlowReimburseService({
    required this.uow,
    required this.dao,
    required this.catalog,
  });

  final UnitOfWork uow;
  final FlowDao dao;
  final FlowCatalog catalog;

  Future<int> settleReimbursement({
    required int expenseRecordId,
    required int accountId,
    DateTime? occurredAt,
  }) async {
    late int id;
    await uow.run(
      (DatabaseExecutor txn) async {
        id = await settleReimbursementIn(
          txn,
          expenseRecordId: expenseRecordId,
          accountId: accountId,
          occurredAt: occurredAt,
        );
      },
      afterCommit: () => catalog.load(),
    );
    return id;
  }

  /// 事务内销账：冲减单的 settle_entry_type 留空，因此不进收入拆解与统计。
  Future<int> settleReimbursementIn(
    DatabaseExecutor txn, {
    required int expenseRecordId,
    required int accountId,
    DateTime? occurredAt,
  }) async {
    final FlowRecord? expense = await dao.byId(txn, expenseRecordId);
    if (expense == null) throw StateError('待报销支出不存在');
    if (expense.reimburseState != FlowReimburseState.pending) {
      throw StateError('这笔支出不是待报销状态');
    }
    final int id = await dao.insert(
      txn,
      FlowRecord(
        kind: FlowKind.income,
        amount: expense.amount,
        categoryId: expense.categoryId,
        accountId: accountId,
        occurredAt: occurredAt ?? DateTime.now(),
        note: '报销到账（冲减支出）',
        reimburseOf: expenseRecordId,
        settleEntryType: '',
        createdAt: DateTime.now(),
      ),
    );
    await dao.setReimburseState(
      txn,
      expenseRecordId,
      FlowReimburseState.settled,
    );
    return id;
  }
}
