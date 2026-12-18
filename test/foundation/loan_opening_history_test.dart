import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/ledger/az_db.dart';
import 'package:yuan/database/ledger/az_dao.dart';
import 'package:yuan/screens/ledger/liability_detail/az_liability_detail_shared.dart';
import 'package:yuan/service/ledger/az_liability_service.dart';
import 'package:yuan/service/ledger/az_type_policy.dart';

import '../support/db_harness.dart';

/// 地基：贷款「上线前已还」期初快照、还本期与提前还款分工、总亏损恒等式。
///
/// 期初三列是聚合快照而非历史流水，因此运行模型硬-2（未来只有一条 pending）
/// 不变；后续仍由 markPlanPaidIn 逐期生成。分期侧本轮不改，见另两组断言。
void main() {
  late Database db;
  final AzLiabilityService liability = AzLiabilityService(AzDao());

  setUp(() async => db = await openTestDb());
  tearDown(() async => db.close());

  const int startMs = 1704067200000; // 2024-01-01，固定日期便于顺推断言

  Map<String, Object?> loanSub({
    String loan = '10000',
    String fee = '200',
    String method = 'equal_installment',
    String terms = '36',
    String unit = 'month',
    String openingTerms = '12',
    String openingTotal = '4200',
    String openingPrincipal = '3000',
  }) =>
      <String, Object?>{
        'loan_amount': loan,
        'service_fee': fee,
        'repay_method': method,
        'total_terms': int.parse(terms),
        'term_unit': unit,
        'annual_rate': 0.06,
        'repay_day': 15,
        'opening_paid_terms': int.parse(openingTerms),
        'opening_repaid_total': openingTotal,
        'opening_repaid_principal': openingPrincipal,
      };

  Map<String, Object?> loanMain() =>
      <String, Object?>{'start_date': startMs};

  Future<int> insertLoan({
    required Map<String, Object?> sub,
    String name = '房贷',
  }) async {
    final int now = DateTime.now().millisecondsSinceEpoch;
    final int id = await db.insert(AzDb.az_liabilities, <String, Object?>{
      'book_id': 'default',
      'liability_type': '贷款',
      'name': name,
      'created_at': now,
      'updated_at': now,
    });
    await db.insert(AzDb.az_liability_loan, <String, Object?>{
      'liability_id': id,
      'remaining_principal': sub['remaining_principal'],
      'paid_terms': sub['paid_terms'],
      'opening_paid_terms': sub['opening_paid_terms'],
      'opening_repaid_total': sub['opening_repaid_total'],
      'opening_repaid_principal': sub['opening_repaid_principal'],
      'service_fee': sub['service_fee'],
      'loan_amount': sub['loan_amount'],
      'actual_received_amount': '9800',
      'repay_method': sub['repay_method'],
      'annual_rate': sub['annual_rate'],
      'total_terms': sub['total_terms'],
      'term_unit': sub['term_unit'],
      'repay_day': sub['repay_day'],
      'overdue_penalty_rate': 0,
      'prepay_penalty_rate': 0,
      'has_collateral': 0,
      'created_at': now,
      'updated_at': now,
    });
    return id;
  }

  Future<void> insertPaid(int id, int subId,
          {required String repaid,
          required String principal,
          int termNo = 13}) async {
    final int now = DateTime.now().millisecondsSinceEpoch;
    await db.insert(AzDb.az_liability_loan_repay, <String, Object?>{
      'liability_id': id,
      'sub_liability_id': subId,
      'record_source': 'auto',
      'term_no': termNo,
      'due_at': now,
      'principal_part': principal,
      'interest_part': '35',
      'fee': '0',
      'penalty_amount': '0',
      'state': 'paid',
      'repaid_at': now,
      'repaid_amount': repaid,
      'remaining_after': '0',
      'manual_adjusted': 0,
      'note': '',
      'created_at': now,
      'updated_at': now,
    });
  }

  test('normalizeLoan：期初快照推出运行态起点，且拒绝越界输入', () {
    final Map<String, Object?> normalized =
        liability.normalizeLoan(loanMain(), loanSub());
    final Map<String, Object?> sub =
        normalized['sub']! as Map<String, Object?>;
    expect(sub['opening_paid_terms'], 12);
    expect(sub['opening_repaid_total'], '4200.00');
    expect(sub['opening_repaid_principal'], '3000.00');
    expect(sub['remaining_principal'], '7000.00');
    expect(sub['paid_terms'], 12);
    // 服务费口径不变：实际到账 = 合同本金 − 服务费。
    expect(sub['actual_received_amount'], '9800.00');

    expect(() => liability.normalizeLoan(
        loanMain(), loanSub(openingTerms: '36')), throwsArgumentError);
    expect(() => liability.normalizeLoan(
        loanMain(), loanSub(openingPrincipal: '10001')), throwsArgumentError);
    expect(() => liability.normalizeLoan(
        loanMain(), loanSub(openingTotal: '2999')), throwsArgumentError);
    // 全新录入（期初全 0）与旧行为逐字一致。
    final Map<String, Object?> plain = (liability.normalizeLoan(
        loanMain(), loanSub(openingTerms: '0', openingTotal: '0',
            openingPrincipal: '0'))['sub']! as Map<String, Object?>);
    expect(plain['remaining_principal'], '10000.00');
    expect(plain['paid_terms'], 0);
  });

  test('createFirstPendingIn：从第 13 期起算，本息按剩余本金与剩余期数', () async {
    final Map<String, Object?> normalized =
        liability.normalizeLoan(loanMain(), loanSub());
    final Map<String, Object?> sub =
        normalized['sub']! as Map<String, Object?>;
    final int id = await insertLoan(sub: sub);
    final int subId = (await db.query(AzDb.az_liability_loan,
        columns: <String>['id'],
        where: 'liability_id = ?',
        whereArgs: <Object?>[id])).first['id']! as int;
    int firstId = 0;
    await db.transaction((Transaction txn) async {
      firstId = await liability.createFirstPendingIn(
        txn,
        liabilityId: id,
        subId: subId,
        isInstallment: false,
        sub: sub,
        main: normalized['main']! as Map<String, Object?>,
      );
    });
    final List<Map<String, Object?>> all =
        await db.query(AzDb.az_liability_loan_repay);
    expect(all.length, 1, reason: '硬-2：新建只生成一条 pending');
    final Map<String, Object?> plan = all.first;
    expect(plan['id'], firstId);
    expect(plan['term_no'], 13);
    // 等额本息按剩余本金 7000 / 剩余 24 期算，不是 10000 / 36。
    final double r = 0.06 / 12;
    double pow = 1;
    for (int i = 0; i < 24; i++) {
      pow *= 1 + r;
    }
    final double factor = r * pow / (pow - 1);
    final double interest = (7000 * r * 100).floorToDouble() / 100;
    final double monthly = (7000 * factor * 100).floorToDouble() / 100;
    final double principal =
        ((monthly - interest) * 100).floorToDouble() / 100;
    expect(double.parse(plan['interest_part'] as String), interest);
    expect(double.parse(plan['principal_part'] as String), principal);
    // 应还日顺推 12 个周期：首期 2024-02-15 → 第 13 期 2025-02-15。
    final DateTime due = DateTime.fromMillisecondsSinceEpoch(
        plan['due_at']! as int);
    expect('${due.year}-${due.month}-${due.day}', '2025-2-15');
  });

  test('总亏损恒等式：累计实还 + 服务费 − 累计已还本金，任意时点成立', () async {
    final Map<String, Object?> normalized =
        liability.normalizeLoan(loanMain(), loanSub());
    final Map<String, Object?> sub =
        normalized['sub']! as Map<String, Object?>;
    final int id = await insertLoan(sub: sub);
    final int subId = (await db.query(AzDb.az_liability_loan,
        columns: <String>['id'],
        where: 'liability_id = ?',
        whereArgs: <Object?>[id])).first['id']! as int;

    Future<String> totalLoss() => db.transaction((Transaction txn) =>
        liability.recomputeTotalLossIn(txn,
            liabilityId: id, isInstallment: false));

    // 时点 0：只有期初，亏损 = 4200 + 200 − 3000 = 1400。
    expect(await totalLoss(), '1400.00');
    // 做一次还款：实还 500（本金 465 + 利息 35），本金部分必须计入累计。
    await insertPaid(id, subId, repaid: '500', principal: '465');
    expect(await totalLoss(), '1435.00',
        reason: '本次实还 − 本次本金 = 35 的利息计入亏损，累计本金同时 +465');
    // 结清口径的用户例子：累计实还 16000、累计已还本金 10000、服务费 200 → 6200。
    await db.delete(AzDb.az_liability_loan_repay);
    await insertPaid(id, subId, repaid: '11800', principal: '7000');
    expect(await totalLoss(), '6200.00');
  });

  test('v8→v9：旧库补三列并回填 0，全新安装已含列', () async {
    final List<String> cols = (await db.rawQuery(
            'PRAGMA table_info(${AzDb.az_liability_loan})'))
        .map((Map<String, Object?> r) => r['name'] as String)
        .toList();
    for (final String c in <String>[
      'opening_paid_terms',
      'opening_repaid_total',
      'opening_repaid_principal'
    ]) {
      expect(cols.contains(c), isTrue, reason: '全新安装必须建出 $c');
    }
    // 复现 v8 旧库：另建一张只含旧列的表，跑与 _onUpgrade 同一组 ALTER。
    await db.execute('CREATE TABLE az_liability_loan_v8 (liability_id INTEGER)');
    await db.insert('az_liability_loan_v8',
        <String, Object?>{'liability_id': 1});
    await db.transaction((Transaction txn) async {
      for (final String col in const <String>[
        'opening_paid_terms INTEGER NOT NULL DEFAULT 0',
        "opening_repaid_total TEXT NOT NULL DEFAULT '0'",
        "opening_repaid_principal TEXT NOT NULL DEFAULT '0'",
      ]) {
        await txn.execute(
            'ALTER TABLE az_liability_loan_v8 ADD COLUMN $col');
      }
    });
    final Map<String, Object?> old =
        (await db.query('az_liability_loan_v8')).first;
    expect(old['opening_paid_terms'], 0);
    expect(old['opening_repaid_total'], '0');
    expect(old['opening_repaid_principal'], '0');
  });

  test('迁移块与收口约束仍挂在对应文件上', () {
    final String shell =
        File('lib/database/database_shell.dart').readAsStringSync();
    expect(shell.contains('static const _dbVersion = 9;'), isTrue);
    expect(shell.contains('if (oldV < 9)'), isTrue);
    expect(shell.contains('AzDb.az_liability_loan} ADD COLUMN'), isTrue);

    final String service = File('lib/service/ledger/az_liability_service.dart')
        .readAsStringSync();
    // 架-2：还本期不得再顺带冲本金（extra 分支已删）。
    expect(service.contains('多还的部分全部冲本金'), isFalse);
    expect(service.contains('多出部分请走「提前还款」'), isTrue);
    // 分期仍走逐项累加，本轮不套新恒等式。
    expect(service.contains('分期本轮不动'), isTrue);
  });
  test('字段顺序：金额一组、期数一组，不把期初三项拆散', () {
    final AzTypePolicy policy = AzTypePolicies.of('贷款');
    final List<String> cols = policy.fields
        .map((AzFieldSpec f) => f.column)
        .toList(growable: false);
    int idx(String c) => cols.indexOf(c);
    // 已还总额 / 已还本金紧贴合同本金与服务费。
    expect(idx('opening_repaid_total'), idx('loan_amount') + 2);
    expect(idx('opening_repaid_principal'), idx('loan_amount') + 3);
    // 上线前已还期数紧挨总期数。
    expect(idx('opening_paid_terms'), idx('total_terms') + 1);
    // 抵押资产紧跟是否有抵押。
    expect(idx('link_asset_id'), idx('has_collateral') + 1);
    // 详情专属信息的顺序也按同一组收敛。
    expect(policy.infoColumns.indexOf('opening_repaid_total'),
        policy.infoColumns.indexOf('loan_amount') + 2);
  });

  test('抵押资产条件显隐：声明、渲染判据、收集判据三处同源', () {
    final AzTypePolicy policy = AzTypePolicies.of('贷款');
    final AzFieldSpec link = policy.fields.firstWhere(
        (AzFieldSpec f) => f.column == 'link_asset_id');
    expect(link.visibleWhenToggle, 'has_collateral');
    final AzFieldSpec toggle = policy.fields.firstWhere(
        (AzFieldSpec f) => f.column == 'has_collateral');
    expect(toggle.kind, AzFieldKind.toggle);

    final String form = File('lib/screens/ledger/az_sheets/az_policy_form.dart')
        .readAsStringSync();
    expect(form.contains('f.visibleWhenToggle == null'), isTrue,
        reason: '渲染按声明过滤');
    expect(form.contains("!values.flag(f.visibleWhenToggle!)"), isTrue,
        reason: '收集按同一声明过滤，隐藏项不进 draft');
    final String body = File('lib/screens/ledger/az_sheets/az_entry_sheet.dart')
        .readAsStringSync();
    expect(body.contains('_toggleValues'), isTrue,
        reason: '开关变化要重建表单项');
  });

  test('normalizeLoan：选「否」时即便带出缓存资产 id 也强制不指定', () {
    final Map<String, Object?> normalized = liability.normalizeLoan(
        loanMain(),
        <String, Object?>{
          ...loanSub(),
          'has_collateral': 0,
          'link_asset_id': 42, // 模拟上一次勾选残留的缓存值
        });
    final Map<String, Object?> sub =
        normalized['sub']! as Map<String, Object?>;
    expect(sub['link_asset_id'], isNull,
        reason: '是否抵押=否 → 抵押资产一律 NULL（不指定）');
    // 选「是」且给出资产时原样保留；选「是」不给资产仍拦下。
    final Map<String, Object?> yes = (liability.normalizeLoan(
        loanMain(),
        <String, Object?>{
          ...loanSub(),
          'has_collateral': 1,
          'link_asset_id': 42,
        })['sub']! as Map<String, Object?>);
    expect(yes['link_asset_id'], 42);
    expect(
        () => liability.normalizeLoan(
            loanMain(), <String, Object?>{
              ...loanSub(),
              'has_collateral': 1,
              'link_asset_id': 0,
            }),
        throwsArgumentError);
  });

  test('主表状态中文：normal / settled 不再摆给用户', () {
    expect(azLiabilityStateLabel('normal'), '正常');
    expect(azLiabilityStateLabel('settled'), '已结清');
    expect(azLiabilityStateLabel('overdue'), '逾期');
    final String screen =
        File('lib/screens/ledger/liability_detail_screen.dart')
            .readAsStringSync();
    expect(screen.contains("value: azLiabilityStateLabel(status)"), isTrue);
    expect(screen.contains("status.isEmpty ? '正常' : status"), isFalse);
  });

  test('新建时按同一恒等式写回 total_loss（等价 SQL 实跑）', () async {
    // 复现 createEntry 的顺序：主表 insert（total_loss 默认 0）→ 次表 insert
    // → 首条 pending → 同事务按恒等式 update 主表。
    final int now = DateTime.now().millisecondsSinceEpoch;
    final int id = await db.insert(AzDb.az_liabilities, <String, Object?>{
      'book_id': 'default', 'liability_type': '贷款', 'name': '房贷',
      'created_at': now, 'updated_at': now,
    });
    expect((await db.query(AzDb.az_liabilities,
        where: 'id = ?', whereArgs: <Object?>[id])).first['total_loss'], '0');
    await db.insert(AzDb.az_liability_loan, <String, Object?>{
      'liability_id': id, 'loan_amount': '10000', 'service_fee': '200',
      'actual_received_amount': '9800', 'remaining_principal': '7000',
      'repay_method': 'equal_installment', 'annual_rate': 0.06,
      'total_terms': 36, 'term_unit': 'month', 'repay_day': 15,
      'paid_terms': 12,
      'opening_paid_terms': 12,
      'opening_repaid_total': '4200',
      'opening_repaid_principal': '3000',
      'has_collateral': 0, 'link_asset_id': null,
      'overdue_penalty_rate': 0, 'prepay_penalty_rate': 0,
      'created_at': now, 'updated_at': now,
    });
    await db.transaction((Transaction txn) async {
      final String value = await liability.recomputeTotalLossIn(txn,
          liabilityId: id, isInstallment: false);
      await txn.update(AzDb.az_liabilities, <String, Object?>{
        'total_loss': value, 'updated_at': now,
      }, where: 'id = ?', whereArgs: <Object?>[id]);
    });
    final Map<String, Object?> row = (await db.query(AzDb.az_liabilities,
        where: 'id = ?', whereArgs: <Object?>[id])).first;
    expect(row['total_loss'], '1400.00',
        reason: '4200 已还 + 200 服务费 − 3000 已还本金 = 1400，不能再是 0');
    final String controller =
        File('lib/service/ledger/az_controller.dart').readAsStringSync();
    expect(controller.contains("'total_loss': await liability.recomputeTotalLossIn"),
        isTrue);
  });

  test('债务类型 × 还款方式 = 四个独立弹层，一个对应一个', () {
    const String dir = 'lib/screens/ledger/az_sheets/';
    final String loanCurrent =
        File('${dir}az_loan_current_repay_sheet.dart').readAsStringSync();
    final String instCurrent =
        File('${dir}az_installment_current_repay_sheet.dart')
            .readAsStringSync();
    final String loanPrepay =
        File('${dir}az_loan_prepay_sheet.dart').readAsStringSync();
    final String instPrepay =
        File('${dir}az_installment_prepay_sheet.dart').readAsStringSync();
    final String barrel =
        File('lib/screens/ledger/az_sheets.dart').readAsStringSync();
    // 四个 part 各自登记，旧的一体组件已删除。
    for (final String p in <String>[
      'az_loan_current_repay_sheet.dart',
      'az_installment_current_repay_sheet.dart',
      'az_loan_prepay_sheet.dart',
      'az_installment_prepay_sheet.dart',
    ]) {
      expect(barrel.contains("part 'az_sheets/$p';"), isTrue, reason: p);
    }
    expect(barrel.contains("part 'az_sheets/az_repay_sheet.dart';"), isFalse);
    // 每个弹层只带自己的表单项，没有形态标记与别的形态的内容。
    for (final String body in <String>[loanCurrent, instCurrent]) {
      expect(body.contains("key: 'amount'"), isTrue);
      expect(body.contains("key: 'repayAccountId'"), isTrue);
      expect(body.contains("key: 'prepay'"), isFalse,
          reason: '弹层里不再有「是否是提前还款」开关，入口已决定');
      expect(body.contains('prepayMode'), isFalse);
      expect(body.contains('isInstallment'), isFalse);
      expect(body.contains('SheetFormDynamicRow'), isFalse,
          reason: '还本期不挂实时构成行');
      expect(body.contains('penaltyAmount'), isFalse);
      expect(body.contains('settleRule'), isFalse);
    }
    expect(loanPrepay.contains('SheetFormDynamicRow'), isTrue);
    expect(loanPrepay.contains('settleRule'), isFalse);
    expect(instPrepay.contains("key: 'settleRule'"), isTrue);
    expect(instPrepay.contains('SheetFormDynamicRow'), isFalse,
        reason: '分期结清实还额由服务算定覆盖，不是构成行那个等式');
    expect(instPrepay.contains('penaltyAmount'), isFalse);
    // 入口分发：四个分支各自直连对应弹层，不再有 usePrepay 标记。
    final String screen =
        File('lib/screens/ledger/liability_detail_screen.dart')
            .readAsStringSync();
    for (final String fn in <String>[
      'showLoanCurrentRepaySheet(',
      'showInstallmentCurrentRepaySheet(',
      'showLoanPrepaySheet(',
      'showInstallmentPrepaySheet(',
    ]) {
      expect(screen.contains(fn), isTrue, reason: fn);
    }
    expect(screen.contains('final bool usePrepay = prepayMode;'), isFalse);
    expect(screen.contains('showAzRepaySheet('), isFalse);
    expect(screen.contains('result.prepay || plan == null'), isFalse);
    expect(screen.contains('penaltyOverride: result.penaltyOverride'), isTrue);
    expect(screen.contains('penaltyRate: penaltyRate'), isTrue);
  });

  test('列表卡片状态徽章走中文映射，不再摆 normal', () {
    final String card =
        File('lib/screens/ledger/widgets/az_cards/az_entry_card.dart')
            .readAsStringSync();
    expect(card.contains('final String statusLabel = _kDetailLabels[status] ?? status;'),
        isTrue);
    expect(card.contains('                status,\n                color: overdue'),
        isFalse, reason: '徽章不能再直接摆英文 code');
    final String labels =
        File('lib/screens/ledger/widgets/az_cards/az_entry_card.dart')
            .readAsStringSync();
    expect(labels.contains("'normal': '正常'"), isTrue);
    expect(labels.contains("'overdue': '逾期'"), isTrue);
  });

  test('检查逾期撤出功能格，改为打开详情自动现算现标', () {
    final String screen =
        File('lib/screens/ledger/liability_detail_screen.dart')
            .readAsStringSync();
    expect(screen.contains("case 'overdue'"), isFalse);
    expect(screen.contains("label: '检查逾期'"), isFalse);
    expect(screen.contains('extends StatefulWidget'), isTrue);
    expect(screen.contains('addPostFrameCallback'), isTrue);
    expect(screen.contains('_openingScanned'), isTrue,
        reason: '只自动扫一次，避免 load 触发 rebuild 再排一帧');
    expect(screen.contains('_scanOpeningOverdue(row.id, isInstallment)'), isTrue,
        reason: '跨帧不捕获 build 参数 context，用 State 自己的 context');
    // _repay 里的还款前 quiet 扫描仍在，作为第二个触发时机。
    expect(screen.contains('await _scanOverdue(context, row.id, isInstallment, quiet: true);'),
        isTrue);
    final String policy =
        File('lib/service/ledger/az_type_policy.dart').readAsStringSync();
    expect(policy.contains("'repay', 'prepay', 'overdue', 'edit', 'delete'"),
        isFalse, reason: '贷款 / 分期策略都不再登记 overdue 动作');
    expect(policy.contains("'repay', 'prepay', 'edit', 'delete'"), isTrue);
  });

  test('提前还款弹层文案：先还本期 / 是否有违约金', () {
    final String repay =
        File('lib/screens/ledger/az_sheets/az_loan_prepay_sheet.dart')
            .readAsStringSync();
    expect(repay.contains("label: '先还本期'"), isTrue);
    expect(repay.contains("label: '是否有违约金'"), isTrue);
    expect(repay.contains('先还完本期本金 + 利息 + 费用'), isFalse);
    expect(repay.contains('本次有提前还款违约金'), isFalse);
  });

  test('违约金金额输入接通 penaltyOverride，且已含在本次实还中', () {
    final String sheet =
        File('lib/screens/ledger/az_sheets/az_loan_prepay_sheet.dart')
            .readAsStringSync();
    expect(sheet.contains("key: 'penaltyAmount'"), isTrue);
    expect(sheet.contains("label: '违约金（已含在本次实还中）'"), isTrue);
    expect(sheet.contains('penaltyOverride: penaltyOverride'), isTrue);
    expect(sheet.contains('final double? penaltyOverride;'), isTrue,
        reason: '结果类与弹层同文件，一个形态一个结果');
    final String drafts =
        File('lib/screens/ledger/az_sheets/az_drafts.dart').readAsStringSync();
    expect(drafts.contains('class AzRepaySheetResult'), isFalse,
        reason: '四形态共用大结果类已删除');
    final String screen =
        File('lib/screens/ledger/liability_detail_screen.dart')
            .readAsStringSync();
    expect(screen.contains('penaltyOverride: result.penaltyOverride'), isTrue);
    expect(screen.contains('penaltyRate: penaltyRate'), isTrue);
    // 费率只作参考提示，弹层不拿它做唯一真源。
    expect(screen.contains("sub?.money('prepay_penalty_rate')"), isTrue);
  });

  test('动态构成行与条件显隐走复制出的新公共组件，原组件不动', () {
    final String dyn =
        File('lib/components/sheet/contents/form_sheet_dynamic_content.dart')
            .readAsStringSync();
    expect(dyn.contains('class FormSheetDynamicContent'), isTrue);
    expect(dyn.contains('class FormSheetDynamicController'), isTrue);
    expect(dyn.contains('class SheetFormDynamicRow'), isTrue);
    expect(dyn.contains('class SheetBreakdownRow'), isTrue);
    // 文本输入变化要触发重建，构成行才跟得上输入。
    expect(dyn.contains('..addListener(_onFieldChanged)'), isTrue);
    expect(dyn.contains('removeListener(_onFieldChanged)'), isTrue);
    // 显隐与值收集共用一份判据，隐藏项连草稿都不写。
    expect(dyn.contains('Set<String> _hidden()'), isTrue);
    expect(dyn.contains('if (!hidden.contains(item.key)) map[item.key]'), isTrue);
    final String barrel =
        File('lib/components/components.dart').readAsStringSync();
    expect(
        barrel.contains(
            "export 'package:yuan/components/sheet/contents/form_sheet_dynamic_content.dart';"),
        isTrue);
    final String sheet =
        File('lib/screens/ledger/az_sheets/az_loan_prepay_sheet.dart')
            .readAsStringSync();
    expect(sheet.contains('FormSheetDynamicContent('), isTrue);
    expect(sheet.contains("afterKey: 'amount'"), isTrue);
    expect(sheet.contains("if (!v.flag('hasPenalty')) 'penaltyAmount'"), isTrue);
  });

  test('口径提示：ⓘ 白话 + 动态等式 + 差额软校验确认后放行', () {
    final String sheet =
        File('lib/screens/ledger/az_sheets/az_loan_prepay_sheet.dart')
            .readAsStringSync();
    expect(sheet.contains('infoMessage:'), isTrue);
    // 5675d7c「描述简化」：ⓘ 由用户改成一句，补丁不得加回长解释。
    expect(sheet.contains('这笔违约金已含在「本次实还金额」里'), isTrue);
    expect(sheet.contains('各家合同都不一样'), isFalse,
        reason: '不覆盖用户简化后的提示信息');
    expect(sheet.contains("hint: '默认 0，可按合同修改'"), isTrue);
    expect(sheet.contains("initialValue: '0'"), isTrue);
    expect(sheet.contains(r'参考值 ${estimate.toStringAsFixed(2)} 元，仅供参考；默认 0，可按合同修改。'),
        isTrue);
    expect(sheet.contains('本次实还 = 本期应还 + 本次还本金 + 违约金'), isTrue);
    expect(sheet.contains("title: '核对本次实还'"), isTrue);
    expect(sheet.contains("primaryLabel: '确认按此记录'"), isTrue);
    expect(sheet.contains('if (!confirmed) return null;'), isTrue,
        reason: '取消则不记，确认才照常放行');
    expect(sheet.contains('按当前填法，本次没有金额用于提前还本金'), isTrue);
    expect(sheet.contains("SheetBreakdownPart('还本金', principal)"), isTrue,
        reason: '差额时显示真实负数，不夹成 0 造假等式');
  });

  test('参考值 = r×A/(1+r)：语义、公式、位置、只供展示', () {
    final String sheet =
        File('lib/screens/ledger/az_sheets/az_loan_prepay_sheet.dart')
            .readAsStringSync();
    final String svc =
        File('lib/service/ledger/az_liability_service.dart').readAsStringSync();
    final String dyn =
        File('lib/components/sheet/contents/form_sheet_dynamic_content.dart')
            .readAsStringSync();
    // 公式：A = P + F、F = P×r ⇒ F = r×A/(1+r)，基数只由 A 与 r 决定。
    expect(svc.contains('return _floor2(prepayPrincipal * rate / (1 + rate));'),
        isTrue);
    expect(svc.contains('static double penaltyEstimate('), isTrue);
    expect(sheet.contains('AzLiabilityService.penaltyEstimate('), isTrue,
        reason: '弹层调用服务层纯函数算参考值，不另写一份取整');
    // be7fc41：参考值不能因为是算出来的就当实际可用值。
    expect(svc.contains('penalty = _floor2(hasPenalty ? (penaltyOverride ?? 0) : 0);'),
        isTrue, reason: '服务留空按 0，不拿参考值当默认值');
    expect(svc.contains('penaltyOverride ?? penaltyEstimate('), isFalse,
        reason: 'penaltyEstimate 绝不进写库路径');
    expect(sheet.contains('final double penalty = penaltyOverride ?? 0;'), isTrue,
        reason: '软校验只按用户实际填的金额判断');
    expect(sheet.contains('final double penalty = typed ?? 0;'), isTrue,
        reason: '构成行留空按 0，不用参考值兜底');
    // 参考值不参与扣除推导：不能减去用户填的违约金再乘费率。
    expect(sheet.contains('按当前还本金 × 费率参考'), isFalse);
    expect(sheet.contains('principal * rate'), isFalse);
    expect(sheet.contains('prepayPrincipal * rate)'), isFalse);
    expect(sheet.contains('实际还本金 = 本次实还 [− 本期] − 实际违约金'), isTrue);
    // 位置：挂在违约金输入框之后，不是实还金额之后。
    expect(sheet.contains("afterKey: 'penaltyAmount'"), isTrue);
    expect(sheet.contains('dynamicRows: <SheetFormDynamicRow>['), isTrue);
    expect(dyn.contains('final List<SheetFormDynamicRow> dynamicRows;'), isTrue);
    expect(sheet.contains("'参考值 "), isTrue);
    expect(sheet.contains('仅供参考；默认 0'), isTrue);
    expect(sheet.contains('return SheetCaption(text: text'), isTrue);
    // _repayEstimate 只被参考值行调用，不进构成行与软校验。
    expect(sheet.contains('_repayEstimate(amount, currentTotal, penaltyRate)'),
        isFalse);
  });

  test('服务层违约金边界：越界拒绝，超出提前还本部分只夹住不硬拦', () {
    final String svc =
        File('lib/service/ledger/az_liability_service.dart').readAsStringSync();
    expect(svc.contains("throw ArgumentError('违约金金额不能小于 0')"), isTrue);
    expect(
        svc.contains('违约金金额不能超过本次实还金额（它含在这一笔里）'), isTrue);
    expect(
        svc.contains(
            'final double remainingPayPrincipal = payPrincipal > 0 ? payPrincipal : 0;'),
        isTrue,
        reason: '确认放行后不能让 after 变大、剩余本金不降反升');
    expect(svc.contains("'note': feeNotes.join('；')"), isTrue);
    expect(svc.contains('承接当期罚费'), isTrue);
    // 贷款侧总亏损仍走恒等式（整数分），不重复累加 penalty_amount。
    expect(svc.contains('totalCents = repaidTotal + feeCents - repaidPrincipal;'),
        isTrue);
  });

}
