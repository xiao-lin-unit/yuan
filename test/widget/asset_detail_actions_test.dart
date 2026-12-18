import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import 'package:yuan/app_locale.dart';
import 'package:yuan/components/sheet/parts/sheet_primitives.dart';
import 'package:yuan/database/account/account_dao.dart';
import 'package:yuan/database/account/account_entry_dao.dart';
import 'package:yuan/screens/ledger/asset_detail_screen.dart';
import 'package:yuan/service/account/account_controller.dart';
import 'package:yuan/service/ledger/az_asset_loan_service.dart';
import 'package:yuan/service/ledger/az_controller.dart';
import 'package:yuan/service/ledger/az_fund_trade_service.dart';
import 'package:yuan/service/ledger/az_other_invest_service.dart';
import 'package:yuan/service/ledger/az_physical_trade_service.dart';
import 'package:yuan/service/ledger/az_stock_trade_service.dart';
import 'package:yuan/theme.dart';

import '../support/az_flows.dart';

/// 页面入口：资产详情的动作格 → 交易弹层。
///
/// 只验证「按钮点得动、弹层按动作打开、字段按类型给出」这条链路；
/// 交易落库与账务口径由 service 层用例保证。
void main() {
  late AzFlows f;
  late AccountController accounts;
  late AzOtherInvestService otherInvest;
  late AzAssetLoanService loan;

  setUp(() async {
    f = await AzFlows.create();
    accounts = AccountController(
      f.db,
      AccountDao(),
      AccountEntryDao(),
      uow: f.uow,
      lifecycle: f.lifecycle,
    );
    await accounts.load();
    otherInvest = AzOtherInvestService(
      uow: f.uow,
      dao: f.dao,
      catalog: f.catalog,
      ledger: f.ledger,
    );
    loan = AzAssetLoanService(
      uow: f.uow,
      dao: f.dao,
      refresh: () async {},
    );
  });
  tearDown(() async => f.dispose());

  Widget host(int assetId) => MaterialApp(
        locale: const Locale('zh', 'CN'),
        localizationsDelegates: AppLocale.delegates,
        supportedLocales: AppLocale.supportedLocales,
        theme: AppTheme.light(const Color(0xFF6750A4)),
        home: MultiProvider(
          providers: <SingleChildWidget>[
            ChangeNotifierProvider<AzController>.value(value: f.catalog),
            ChangeNotifierProvider<AccountController>.value(value: accounts),
            Provider<AzWriteController>.value(value: f.write),
            Provider<AzStockTradeService>.value(value: f.stock),
            Provider<AzFundTradeService>.value(value: f.fund),
            Provider<AzPhysicalTradeService>.value(value: f.physical),
            Provider<AzOtherInvestService>.value(value: otherInvest),
            Provider<AzAssetLoanService>.value(value: loan),
          ],
          child: Scaffold(body: AssetDetailScreen(assetId: assetId)),
        ),
      );

  testWidgets('股票详情：点「卖出」打开卖出弹层，取消不写库', (WidgetTester tester) async {
    final int id = (await tester.runAsync(() => f.createStock()))!;
    await tester.pumpWidget(host(id));
    await settle(tester);

    expect(find.text('平安银行'), findsWidgets);

    await tapAction(tester, '卖出');
    expect(find.text('卖出单价'), findsOneWidget);
    expect(find.text('到账账户'), findsOneWidget);

    await tester.tap(find.descendant(
      of: find.byType(SheetCancelAction),
      matching: find.byType(GestureDetector),
    ).first);
    await settle(tester);
    expect(find.text('卖出单价'), findsNothing);
    expect(
      await tester.runAsync(() => f.countRows('az_asset_stock_sell')),
      0,
    );
  });

  testWidgets('股票详情：点「再次买入」打开买入弹层', (WidgetTester tester) async {
    final int id = (await tester.runAsync(() => f.createStock()))!;
    await tester.pumpWidget(host(id));
    await settle(tester);

    await tapAction(tester, '再次买入');
    expect(find.text('买入单价'), findsOneWidget);
    expect(find.text('本次买入数量'), findsOneWidget);
  });

  testWidgets('房产详情：出租与卖出分别是两个入口，字段按动作切换', (WidgetTester tester) async {
    final int id = (await tester.runAsync(() => f.createProperty()))!;
    await tester.pumpWidget(host(id));
    await settle(tester);

    await tapAction(tester, '登记出租');
    expect(find.text('租金金额'), findsOneWidget);
    await tester.tap(find.descendant(
      of: find.byType(SheetCancelAction),
      matching: find.byType(GestureDetector),
    ).first);
    await settle(tester);

    await tapAction(tester, '卖出');
    // 房产卖出按成交价录入（策略未声明「按估值卖出」）。
    expect(find.text('卖出金额'), findsOneWidget);
    expect(find.text('到账账户'), findsOneWidget);
  });
}

/// 在详情页的功能格里点动作，必要时先滚到可见区域。
Future<void> tapAction(WidgetTester tester, String label) async {
  final Finder action = find.text(label).first;
  await tester.ensureVisible(action);
  await settle(tester);
  await tester.tap(action);
  await settle(tester);
}

/// 固定时长 pump：表单有光标闪烁等持续动画，pumpAndSettle 不会静止。
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}
