import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuan/database/ledger/az_math.dart';
import 'package:yuan/database/ledger/az_record.dart';
import 'package:yuan/service/core/entity_registry.dart';

import '../support/az_flows.dart';

/// 负债归档 / 恢复：登记层开放、全生命周期唯一入口、主表只改标记、
/// 总账页归档段与详情页功能格同步（IF-03 / IF-Z12 / 统-22）。
void main() {
  String rd(String p) => File(p).readAsStringSync();

  group('登记层与生命周期入口', () {
    test('负债 supportsArchive，与资产并列', () {
      expect(EntityKind.liability.supportsArchive, isTrue);
      expect(EntityKind.asset.supportsArchive, isTrue);
      expect(EntityKind.category.supportsArchive, isFalse);
      expect(EntityKind.liability.isLedger, isTrue);
      expect(EntityKind.fromTable('az_liabilities'), EntityKind.liability);
    });

    test('静态契约：没有第二套表名 switch', () {
      expect(rd('lib/service/core/entity_registry.dart')
          .contains('supportsArchive: true, supportsReorder: true'), isTrue);
      final String ctl = rd('lib/service/ledger/az_controller.dart');
      expect(ctl.contains('setLiabilityArchived'), isTrue);
      expect(ctl.contains('lifecycle.setArchived'), isTrue);
      expect(ctl.contains('EntityKind.liability, id'), isTrue);
      expect(
          rd('lib/service/core/lifecycle_service.dart')
              .contains('account / asset / liability'),
          isTrue);
      expect(
          rd('lib/database/ledger/az_dao.dart').contains('az_liabilities'),
          isTrue);
    });
  });

  group('真库：归档只改主表标记，可恢复', () {
    late AzFlows f;
    setUp(() async => f = await AzFlows.create());
    tearDown(() async => f.dispose());

    test('贷款归档 → 恢复，次表与还款附表不受影响', () async {
      final int account = await f.liquidAccount();
      final int id = await f.createLoan(accountId: account);
      final int subCount = await f.countRows('az_liability_loan');
      final int planCount =
          await f.countRows('az_liability_loan_repay');
      final Map<String, Object?> before = await f.debtRow(id);
      final Map<String, Object?> subBefore =
          await f.debtSubRow('az_liability_loan', debtId: id);

      await f.write.setLiabilityArchived(id, true);
      final Map<String, Object?> archived = await f.debtRow(id);
      expect(archived['archived'], 1);
      expect(archived['status'], before['status'],
          reason: '归档是生命周期，不改变结清 / 正常状态');
      expect(archived['total_loss'], before['total_loss']);
      expect(
          await f.debtSubRow('az_liability_loan', debtId: id), subBefore,
          reason: '次表一行都不动');
      expect(await f.countRows('az_liability_loan'), subCount);
      expect(await f.countRows('az_liability_loan_repay'), planCount);
      expect(f.catalog.data.liabilities
          .where((AzRecord r) => r.id == id)
          .single
          .boolOf('archived'), isTrue, reason: 'afterCommit 已刷新快照');

      await f.write.setLiabilityArchived(id, false);
      expect((await f.debtRow(id))['archived'], 0);
      expect(f.catalog.data.liabilities
          .where((AzRecord r) => r.id == id)
          .single
          .boolOf('archived'), isFalse);
      expect(await f.countRows('az_liability_loan'), subCount);
    });

    test('分期归档后与挂卡分期一样不进负债合计', () async {
      final int id = await f.createInstallment();
      expect(AzMath.liabilitiesTotal(f.catalog.data), isNot(0));
      await f.write.setLiabilityArchived(id, true);
      // 页面构造 activeData 时滤掉归档行，与资产侧同一套。
      final AzData active = AzData(
        assets: f.catalog.data.assets,
        liabilities: f.catalog.data.liabilities
            .where((AzRecord r) => !r.boolOf('archived'))
            .toList(growable: false),
        rowsByTable: f.catalog.data.rowsByTable,
        today: f.catalog.data.today,
      );
      expect(AzMath.liabilitiesTotal(active), 0);
      expect(active.liabilities.where((AzRecord r) => r.id == id).length, 0);
    });
  });

  group('静态契约：页面、策略与文档', () {
    test('贷款 / 分期策略都登记归档动作', () {
      final String policy = rd('lib/service/ledger/az_type_policy.dart');
      expect(policy
              .contains("actions: <String>['repay', 'prepay', 'withdraw', 'archive', 'edit', 'delete']"),
          isTrue);
      expect(policy
              .contains("actions: <String>['repay', 'prepay', 'archive', 'edit', 'delete']"),
          isTrue);
    });

    test('负债详情页给归档 / 恢复，且结清与归档态不摆死按钮', () {
      final String s = rd('lib/screens/ledger/liability_detail_screen.dart');
      expect(s.contains("case 'archive':"), isTrue);
      expect(s.contains("label: archived ? '恢复' : '归档'"), isTrue);
      expect(s.contains('setLiabilityArchived'), isTrue);
      expect(s.contains('archived && code != \'archive\''), isTrue);
      expect(s.contains("status == 'settled' && (code == 'repay' || code == 'prepay')"), isTrue);
      expect(s.contains('撤回最后一次还款必须留着'), isTrue);
    });

    test('总账页归档段资产与负债共用一套路径', () {
      final String s = rd('lib/screens/ledger/ledger_screen.dart');
      expect(s.contains("for (final AzRecord r in side == 'asset' ? raw.assets : raw.liabilities)"),
          isTrue);
      expect(s.contains('AzMath.valueOf'), isTrue);
      expect(s.contains("key: 'archived'"), isTrue);
      expect(s.contains('for (final AzRecord r in raw.assets)'), isFalse,
          reason: '不再只给资产侧生成归档段');
    });

    test('文档口径同步', () {
      expect(rd('doc/项目规范与契约.md').contains('统-22'), isTrue);
      expect(rd('doc/项目规范与契约.md').contains('E30'), isTrue);
      expect(rd('doc/软件设计想法.md').contains('account / asset / liability'), isTrue);
      expect(rd('doc/资产表结构草案.md').contains('E30'), isTrue);
    });
  });
}
