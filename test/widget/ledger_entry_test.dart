import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:sqflite/sqflite.dart';

import 'package:yuan/app_locale.dart';
import 'package:yuan/components/sheet/parts/sheet_inputs.dart';
import 'package:yuan/components/sheet/parts/sheet_primitives.dart';
import 'package:yuan/database/account/account_dao.dart';
import 'package:yuan/database/account/account_entry_dao.dart';
import 'package:yuan/database/ledger/az_dao.dart';
import 'package:yuan/database/ledger/az_schema.dart';
import 'package:yuan/screens/ledger/ledger_screen.dart';
import 'package:yuan/service/account/account_controller.dart';
import 'package:yuan/service/core/lifecycle_service.dart';
import 'package:yuan/service/core/unit_of_work.dart';
import 'package:yuan/service/core/uniqueness_service.dart';
import 'package:yuan/service/ledger/az_controller.dart';
import 'package:yuan/theme.dart';

import '../support/db_harness.dart';

/// 页面入口：资债首页「＋ 新增」→ 类型选择 → 新增表单 → 保存 / 取消。
///
/// 断言的是页面装配与表单闸门（弹层能开、必填会拦、成功后落库、取消不留数据），
/// 账务口径本身由 foundation / service 两层用例负责。
///
/// 两个测试环境约束：
///  · 表单里有输入光标闪烁等持续动画，pumpAndSettle 永远等不到静止帧，改用固定 pump；
///  · sqflite 是真实异步，widget 测试里任何库操作都要放进 tester.runAsync。
void main() {
  late Database db;
  late AzController az;
  late AccountController accounts;
  late AzWriteController write;

  setUp(() async {
    db = await openTestDb();
    final AzDao azDao = AzDao();
    final AccountDao accountDao = AccountDao();
    final AccountEntryDao entryDao = AccountEntryDao();
    final UnitOfWork uow = UnitOfWork(db);
    final LifecycleService lifecycle =
        LifecycleService(accountDao: accountDao, azDao: azDao);

    az = AzController(db, azDao);
    await az.load();
    accounts = AccountController(db, accountDao, entryDao,
        uow: uow, lifecycle: lifecycle);
    await accounts.load();
    write = AzWriteController(
      db,
      azDao,
      az,
      uow: uow,
      lifecycle: lifecycle,
      uniqueness: const UniquenessService(),
    );
  });
  tearDown(() async => db.close());

  Widget host() => MaterialApp(
        locale: const Locale('zh', 'CN'),
        localizationsDelegates: AppLocale.delegates,
        supportedLocales: AppLocale.supportedLocales,
        theme: AppTheme.light(const Color(0xFF6750A4)),
        home: MultiProvider(
          providers: <SingleChildWidget>[
            ChangeNotifierProvider<AzController>.value(value: az),
            ChangeNotifierProvider<AccountController>.value(value: accounts),
            Provider<AzWriteController>.value(value: write),
          ],
          // 线上页面外层由路由壳提供 Material；单页测试补一层 Scaffold，
          // 否则搜索框等 TextField 会触发 debugCheckHasMaterial。
          child: const Scaffold(body: LedgerScreen()),
        ),
      );

  testWidgets('点＋打开类型选择，选股票进入新增表单，取消不留数据', (WidgetTester tester) async {
    await tester.pumpWidget(host());
    await settle(tester);

    await tester.tap(find.byTooltip('新增资产'));
    await settle(tester);
    expect(find.text('新增资产'), findsOneWidget);
    expect(find.text('请选择类型'), findsOneWidget);
    expect(find.text('投资类 · 股票'), findsOneWidget);
    expect(find.text('实物类 · 房产'), findsOneWidget);

    await tester.tap(find.text('投资类 · 股票'));
    await settle(tester);
    expect(find.text('新增股票'), findsOneWidget);
    expect(find.text('名称'), findsWidgets);

    // 取消后回到列表。
    await tester.tap(find.descendant(
      of: find.byType(SheetCancelAction),
      matching: find.byType(GestureDetector),
    ).first);
    await settle(tester);
    expect(find.text('新增股票'), findsNothing);
    expect(find.text('还没有添加记录'), findsOneWidget);
  });

  testWidgets('新增股票：必填被拦，填完后保存落库并回到列表', (WidgetTester tester) async {
    await tester.pumpWidget(host());
    await settle(tester);
    await openStockForm(tester);
    await switchToBackfill(tester);

    // ① 空表单保存：名称必填，弹层保留。
    await tester.tap(find.text('保存'));
    await settle(tester);
    expect(find.text('名称必填'), findsOneWidget);
    expect(find.text('新增股票'), findsOneWidget);

    // ② 只填名称：代码必填。
    await enterField(tester, '名称', '平安银行');
    await tester.tap(find.text('保存'));
    await settle(tester);
    expect(find.text('证券代码必填'), findsOneWidget);
    expect(find.text('新增股票'), findsOneWidget);

    // ③ 补齐代码与持仓，保存进库。
    await enterField(tester, '证券代码', '000001');
    await enterField(tester, '成本单价', '10');
    await enterField(tester, '持股数量', '100');
    await tester.tap(find.text('保存'));
    await settle(tester);
    await flushAsync(tester);

    expect(find.text('新增股票'), findsNothing, reason: '保存成功后弹层关闭');
    final List<Map<String, Object?>> assets =
        await tester.runAsync(() => db.query('az_assets')) ?? const [];
    expect(assets.length, 1);
    expect(assets.single['name'], '平安银行');
  });

  testWidgets('同代码再新增：表单当场提示已登记，不落第二条', (WidgetTester tester) async {
    await tester.runAsync(() async {
      await write.createEntry(
        AzSchema.byCode('A4')!,
        <String, Object?>{'name': '平安银行'},
        <String, Object?>{
          'code': '000001',
          'cost_price': '10',
          'total_quantity': 100,
        },
      );
      await az.load();
    });

    await tester.pumpWidget(host());
    await settle(tester);
    await openStockForm(tester);
    await switchToBackfill(tester);

    await enterField(tester, '名称', '另一只股票');
    await enterField(tester, '证券代码', '000001');
    await enterField(tester, '成本单价', '12');
    await enterField(tester, '持股数量', '50');
    await tester.tap(find.text('保存'));
    await settle(tester);

    expect(find.text('新增股票'), findsOneWidget, reason: '重复代码不得关闭弹层');
    // 提示口径：代码 000001 已有「平安银行」，请到该资产下再次买入。
    expect(find.textContaining('已有'), findsWidgets);
    final List<Map<String, Object?>> assets =
        await tester.runAsync(() => db.query('az_assets')) ?? const [];
    expect(assets.length, 1);
  });

  testWidgets('负债页签：＋ 进入新增负债并列出贷款 / 分期', (WidgetTester tester) async {
    await tester.pumpWidget(host());
    await settle(tester);

    await tester.tap(find.text('负债'));
    await settle(tester);

    await tester.tap(find.byTooltip('新增负债'));
    await settle(tester);
    expect(find.text('新增负债'), findsOneWidget);
    expect(find.text('贷款 · 贷款'), findsOneWidget);
    expect(find.text('分期 · 分期'), findsOneWidget);

    await tester.tap(find.text('贷款 · 贷款'));
    await settle(tester);
    expect(find.text('新增贷款'), findsOneWidget);
    expect(find.text('合同本金'), findsOneWidget);
  });
}

/// 打开「投资类 · 股票」的新增表单。
Future<void> openStockForm(WidgetTester tester) async {
  await tester.tap(find.byTooltip('新增资产'));
  await settle(tester);
  await tester.tap(find.text('投资类 · 股票'));
  await settle(tester);
  expect(find.text('新增股票'), findsOneWidget);
}

/// 股票默认是「首次买入（扣款）」模式；测试没有绑定账户，
/// 关掉扣款开关切到「历史补录」，避免还要走账户选择器。
Future<void> switchToBackfill(WidgetTester tester) async {
  final Finder sw = find.byType(Switch);
  expect(sw, findsOneWidget, reason: '找不到扣款开关');
  await tester.tap(sw);
  await settle(tester);
  expect(
    find.byWidgetPredicate(
      (Widget w) => w is SheetSingleLineFormField && w.label == '成本单价',
    ),
    findsOneWidget,
    reason: '关闭扣款后应切到历史补录字段',
  );
}

/// 固定时长 pump：避开输入光标闪烁导致 pumpAndSettle 永不静止的问题。
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

/// 让真实异步（sqflite 事务）跑完，再把结果帧画出来。
Future<void> flushAsync(WidgetTester tester) async {
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

/// 按字段标签填文本：表单项没有挂 widget key，用字段组件的 label 属性定位。
Future<void> enterField(
  WidgetTester tester,
  String label,
  String text,
) async {
  final Finder field = find.descendant(
    of: find.byWidgetPredicate(
      (Widget w) => w is SheetSingleLineFormField && w.label == label,
    ),
    matching: find.byType(EditableText),
  );
  expect(field, findsOneWidget, reason: '找不到字段「$label」');
  await tester.enterText(field, text);
  await settle(tester);
}
