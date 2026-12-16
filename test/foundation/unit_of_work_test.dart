import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/account/account_db.dart';
import 'package:yuan/service/core/unit_of_work.dart';

import '../support/account_fixtures.dart';
import '../support/db_harness.dart';

/// 地基：全库唯一事务入口（跨接口事务一致性 / 提交后刷新 / 回滚补偿）。
void main() {
  late Database db;
  late UnitOfWork uow;

  setUp(() async {
    db = await openTestDb();
    uow = UnitOfWork(db);
  });
  tearDown(() async => db.close());

  test('提交后数据真实落库，afterCommit 在提交之后执行', () async {
    int? insideId;
    int? seenAfter;
    await uow.run(
      (DatabaseExecutor txn) async {
        insideId = await insertAccountRow(txn, name: '事务内');
      },
      afterCommit: () async {
        seenAfter = (await db.query(AccountDb.accountsTable)).length;
      },
    );
    expect(insideId, isNotNull);
    expect(seenAfter, 1);
  });

  test('body 抛异常 → 整体回滚，且 afterCommit 不执行', () async {
    var afterCommitCalled = false;
    await expectThrows<StateError>(
      () => uow.run(
        (DatabaseExecutor txn) async {
          await insertAccountRow(txn, name: '不该留下');
          throw StateError('业务失败');
        },
        afterCommit: () async => afterCommitCalled = true,
      ),
    );
    expect(afterCommitCalled, isFalse);
    expect(await db.query(AccountDb.accountsTable), isEmpty);
  });

  test('回滚时执行 onRollback（补偿动作），提交时不执行', () async {
    var rolledBack = false;
    await uow.run(
      (DatabaseExecutor txn) async => insertAccountRow(txn, name: '正常'),
      onRollback: () async => rolledBack = true,
    );
    expect(rolledBack, isFalse);

    await expectThrows<StateError>(
      () => uow.run(
        (DatabaseExecutor txn) async => throw StateError('x'),
        onRollback: () async => rolledBack = true,
      ),
    );
    expect(rolledBack, isTrue);
  });

  test('嵌套调用复用外层事务，任一层抛错整体回滚', () async {
    await expectThrows<StateError>(
      () => uow.run((DatabaseExecutor outer) async {
        await insertAccountRow(outer, name: '外层');
        await uow.run((DatabaseExecutor inner) async {
          expect(identical(inner, outer), isTrue, reason: '嵌套必须复用同一 txn');
          await insertAccountRow(inner, name: '内层');
        });
        throw StateError('外层失败');
      }),
    );
    expect(await db.query(AccountDb.accountsTable), isEmpty);
  });

  test('嵌套层登记的 afterCommit 也只在最外层提交后执行一次', () async {
    final List<String> order = <String>[];
    await uow.run(
      (DatabaseExecutor outer) async {
        await uow.run(
          (DatabaseExecutor inner) async {
            await insertAccountRow(inner, name: '内层');
          },
          afterCommit: () async => order.add('inner'),
        );
        order.add('body');
      },
      afterCommit: () async => order.add('outer'),
    );
    // 外层先登记、内层后登记，都在事务提交后按登记顺序执行。
    expect(order, <String>['body', 'outer', 'inner']);
  });

  test('currentTxn：事务内非空，事务外为 null', () async {
    expect(uow.currentTxn, isNull);
    late bool inside;
    await uow.run((DatabaseExecutor txn) async {
      inside = uow.currentTxn != null;
    });
    expect(inside, isTrue);
    expect(uow.currentTxn, isNull);
  });

  test('executor：显式传入优先，其次当前事务，最后回落 db', () async {
    expect(uow.executor(null), same(db));
    await uow.run((DatabaseExecutor txn) async {
      expect(uow.executor(null), same(txn));
      expect(uow.executor(db), same(db));
    });
  });
}
