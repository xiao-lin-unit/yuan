import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/account/account_db.dart';
import 'package:yuan/database/account/account_record.dart';

/// 账户测试夹具：按 DDL 的真实约束插入账户（信用卡 / 投资账户会自动补次表行）。
Future<int> insertAccountRow(
  DatabaseExecutor db, {
  AccountKind kind = AccountKind.liquid,
  AccountType type = AccountType.bank,
  String name = '工资卡',
  String balance = '0',
  String initialBalance = '0',
  String? creditLimit,
  String netTransferIn = '0',
  DateTime? at,
}) async {
  final int now = (at ?? DateTime(2026, 12, 16, 10)).millisecondsSinceEpoch;
  final bool isCredit = kind == AccountKind.credit;
  final int id = await db.insert(AccountDb.accountsTable, <String, Object?>{
    'kind': kind.dbValue,
    'type': type.dbValue,
    'name': name,
    'balance': balance,
    'initial_balance': initialBalance,
    'is_liquid': kind == AccountKind.liquid ? 1 : 0,
    'include_in_net_worth': isCredit ? 0 : 1,
    'created_at': now,
    'updated_at': now,
  });
  if (isCredit) {
    await db.insert(AccountDb.creditTable, <String, Object?>{
      'account_id': id,
      'credit_limit': creditLimit ?? '20000',
      'statement_day': 5,
      'due_day': 23,
      'min_payment_rate': 0.1,
      'current_period_spent': '0',
      'period_installed_amount': '0',
      'created_at': now,
      'updated_at': now,
    });
  }
  if (kind == AccountKind.investment) {
    await db.insert(AccountDb.investmentTable, <String, Object?>{
      'account_id': id,
      'net_transfer_in': netTransferIn,
      'created_at': now,
      'updated_at': now,
    });
  }
  return id;
}

/// 直接读库里的账户累计值字符串（不做 double 往返，便于校验落库精度）。
Future<String> rawBalanceOf(DatabaseExecutor db, int id) async {
  final List<Map<String, Object?>> rows = await db.query(
    AccountDb.accountsTable,
    columns: <String>['balance'],
    where: 'id = ?',
    whereArgs: <Object?>[id],
  );
  return rows.first['balance'] as String;
}

Future<String> rawNetTransferOf(DatabaseExecutor db, int id) async {
  final List<Map<String, Object?>> rows = await db.query(
    AccountDb.investmentTable,
    columns: <String>['net_transfer_in'],
    where: 'account_id = ?',
    whereArgs: <Object?>[id],
  );
  return rows.first['net_transfer_in'] as String;
}

Future<String> rawPeriodSpentOf(DatabaseExecutor db, int id) async {
  final List<Map<String, Object?>> rows = await db.query(
    AccountDb.creditTable,
    columns: <String>['current_period_spent'],
    where: 'account_id = ?',
    whereArgs: <Object?>[id],
  );
  return rows.first['current_period_spent'] as String;
}
