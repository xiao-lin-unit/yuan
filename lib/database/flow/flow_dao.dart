import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/flow/flow_db.dart';
import 'package:yuan/database/flow/flow_record.dart';

/// 收支单据的数据访问层。
/// 【所属模块】database/flow · 单据读写
/// 【实现功能】只做 `flow_records` 的插入 / 查询 / 物理删除 / 报销标记更新；第一参数统一收 DatabaseExecutor，不自建事务。
/// 【使用限制】删除是真撤销的物理 `DELETE`，不走软删 / 回收站（F5 / F13）；不认识账户流水，流水侧由 FlowWriteController 在同一事务内处理。
/// 【入参与结果】构造无参；方法首参必填 db，返回 `Future<int>`（id 或影响行数）/ `Future<FlowRecord?>` / `Future<List<FlowRecord>>`。
/// 【异常与调用方处理】SQL / CHECK 异常原样上抛并回滚整个 uow.run 事务，调用方自行 try/catch 提示用户。
class FlowDao {
  const FlowDao();

  String get table => FlowDb.table;

  Future<int> insert(DatabaseExecutor db, FlowRecord record) =>
      db.insert(table, record.toMap());

  Future<FlowRecord?> byId(DatabaseExecutor db, int id) async {
    final List<Map<String, Object?>> rows = await db.query(
      table,
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    return rows.isEmpty ? null : FlowRecord.fromMap(rows.first);
  }

  /// 时间闭区间 [from, to) 内全部单据，按发生时间倒序、同时间按 id 倒序。
  Future<List<FlowRecord>> listRange(
    DatabaseExecutor db,
    int fromMs,
    int toMs, {
    String bookId = 'default',
  }) async {
    final List<Map<String, Object?>> rows = await db.query(
      table,
      where: 'book_id = ? AND occurred_at >= ? AND occurred_at < ?',
      whereArgs: <Object?>[bookId, fromMs, toMs],
      orderBy: 'occurred_at DESC, id DESC',
    );
    return rows.map(FlowRecord.fromMap).toList(growable: false);
  }

  Future<List<FlowRecord>> all(
    DatabaseExecutor db, {
    String bookId = 'default',
    int? limit,
  }) async {
    final List<Map<String, Object?>> rows = await db.query(
      table,
      where: 'book_id = ?',
      whereArgs: <Object?>[bookId],
      orderBy: 'occurred_at DESC, id DESC',
      limit: limit,
    );
    return rows.map(FlowRecord.fromMap).toList(growable: false);
  }

  Future<List<FlowRecord>> reimbursementPending(DatabaseExecutor db) async {
    final List<Map<String, Object?>> rows = await db.query(
      table,
      where: "reimburse_state = 'pending'",
      orderBy: 'occurred_at DESC, id DESC',
    );
    return rows.map(FlowRecord.fromMap).toList(growable: false);
  }

  /// 删除被报销单指向的销账关系（单据物理删时同事务调用）。
  Future<int> clearReimburseOf(DatabaseExecutor db, int recordId) =>
      db.update(
        table,
        <String, Object?>{
          'reimburse_of': null,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        },
        where: 'reimburse_of = ?',
        whereArgs: <Object?>[recordId],
      );

  Future<int> setReimburseState(
    DatabaseExecutor db,
    int recordId,
    FlowReimburseState state,
  ) =>
      db.update(
        table,
        <String, Object?>{
          'reimburse_state': state.dbValue,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        },
        where: 'id = ?',
        whereArgs: <Object?>[recordId],
      );

  /// 物理删除单据行；不写软删标记、不进回收站（F5）。
  Future<int> delete(DatabaseExecutor db, int recordId) => db.delete(
        table,
        where: 'id = ?',
        whereArgs: <Object?>[recordId],
      );
}
