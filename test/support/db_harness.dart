import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:yuan/database/account/account_db.dart';
import 'package:yuan/database/category/category_db.dart';
import 'package:yuan/database/ledger/az_db.dart';
import 'package:yuan/database/flow/flow_db.dart';
import 'package:yuan/database/user/user_db.dart';

/// 测试用内存库：与 DatabaseService._onCreate 同一份模块清单、同一次事务。
///
/// 不直接调 DatabaseService（它用 path_provider 落磁盘），但建表顺序与
/// 生产完全一致，所以表结构 / 索引 / CHECK / 种子都按真库口径校验。
Future<Database> openTestDb() async {
  sqfliteFfiInit();
  final Database db = await databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
  );
  await db.transaction((Transaction txn) async {
    await UserDb().onCreate(txn);
    await CategoryDb().onCreate(txn);
    await AccountDb().onCreate(txn);
    await AzDb().onCreate(txn);
    await FlowDb().onCreate(txn);
  });
  return db;
}

/// 断言 [action] 会抛出 [T] 类型异常（SQLite 约束 / 业务校验都走它）。
Future<T> expectThrows<T extends Object>(
  Future<void> Function() action,
) async {
  try {
    await action();
  } catch (e) {
    if (e is T) return e;
    throw StateError('期望抛 $T，实际抛 ${e.runtimeType}: $e');
  }
  throw StateError('期望抛 $T，实际没有抛异常');
}
