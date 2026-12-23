import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/flow/flow_dao.dart';
import 'package:yuan/service/flow/flow_query_facade.dart';

/// 收支共享账本（ChangeNotifier，页面 watch）。
/// 【所属模块】service/flow · 快照
/// 【实现功能】load 一次读库拿首页快照，notifyListeners 通知页面；不写库、不算业务口径。
/// 【使用限制】只由 components.dart 建且只建一份；写动作统一由 FlowWriteController 在 afterCommit 调 load；页面不得直接读 DAO。
/// 【入参与结果】构造收 Database / FlowDao / FlowQueryFacade；load 返回 Future<void>；snapshot 首屏前为 null（页面显示空态骨架）。
/// 【异常与调用方处理】查询异常原样上抛，调用方自行 try/catch；失败时保留上一次快照，不置空冒充 0。
class FlowCatalog extends ChangeNotifier {
  FlowCatalog(this.db, this.dao, this.queries);

  final Database db;
  final FlowDao dao;
  final FlowQueryFacade queries;

  FlowHomeSnapshot? _snapshot;

  FlowHomeSnapshot? get snapshot => _snapshot;

  Future<void> load() async {
    final FlowHomeSnapshot next = await queries.homeSnapshot(db);
    _snapshot = next;
    notifyListeners();
  }
}
