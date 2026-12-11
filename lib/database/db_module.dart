// db_module.dart
import 'package:sqflite/sqflite.dart';

abstract class DbModule {
  /// 模块名（方便日志 / 调试）
  String get name;

  /// 创建本模块**全部**表 + 初始化数据；全部语句须幂等（IF NOT EXISTS）。
  /// 全新安装由 DatabaseService._onCreate 调用；已发布库升级时只允许复用
  /// 同一份清单补建新增表，禁止在升级路径里手写第二份建表 DDL。
  Future<void> onCreate(DatabaseExecutor db);
}