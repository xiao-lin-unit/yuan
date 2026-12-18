import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 地基：业务弹层「一个形态一个组件」的结构契约（统-20）。
///
/// 防的是「一个组件用 kind / mode / 布尔标记切多种业务」回潮：每种业务
/// 形态有自己的入口与结果类，复用的只允许是抽象公共组件。
void main() {
  String rd(String p) => File(p).readAsStringSync();

  const String azDir = 'lib/screens/ledger/az_sheets/';
  const String accDir = 'lib/screens/accounts/widgets/account_sheets/';
  const String catDir = 'lib/screens/category/widgets/category_editor_sheet/';

  final Map<String, String> entries = <String, String>{
    'showAzOtherInvestBuySheet': '${azDir}az_other_invest_buy_sheet.dart',
    'showAzOtherInvestSellSheet': '${azDir}az_other_invest_sell_sheet.dart',
    'showAzPhysicalBuySheet': '${azDir}az_physical_buy_sheet.dart',
    'showAzPhysicalSellSheet': '${azDir}az_physical_sell_sheet.dart',
    'showAzPhysicalRentSheet': '${azDir}az_physical_rent_sheet.dart',
    'showAzStockBuySheet': '${azDir}az_stock_buy_sheet.dart',
    'showAzStockSellSheet': '${azDir}az_stock_sell_sheet.dart',
    'showAzStockPriceSheet': '${azDir}az_stock_price_sheet.dart',
    'showLiquidAccountEditorSheet': '${accDir}account_liquid_editor_sheet.dart',
    'showInvestmentAccountEditorSheet':
        '${accDir}account_investment_editor_sheet.dart',
    'showRestrictedAccountEditorSheet':
        '${accDir}account_restricted_editor_sheet.dart',
    'showCreditAccountEditorSheet': '${accDir}account_credit_editor_sheet.dart',
    'showExpenseCategoryEditorSheet':
        '${catDir}category_expense_editor_sheet.dart',
    'showIncomeCategoryEditorSheet':
        '${catDir}category_income_editor_sheet.dart',
  };

  test('14 个入口各在自己的文件里定义一次', () {
    for (final MapEntry<String, String> e in entries.entries) {
      final String src = rd(e.value);
      expect(
          RegExp(r'Future<[^>]*>\s+' + e.key + r'\s*\(').hasMatch(src),
          isTrue,
          reason: '${e.key} 应在 ${e.value} 定义');
    }
  });

  test('旧的业务复用组件与跨形态结果类全部删除', () {
    for (final String p in <String>[
      '${azDir}az_other_invest_sheets.dart',
      '${azDir}az_physical_trade_sheets.dart',
      '${accDir}account_editor_sheet.dart',
      '${catDir}category_editor_core.dart',
    ]) {
      expect(File(p).existsSync(), isFalse, reason: '$p 应已删除');
    }
    final String stock = rd('${azDir}az_stock_buy_sheet.dart');
    expect(stock.contains('_showAzStockActionSheet'), isFalse,
        reason: '股票动作弹层骨架不再复用');
    expect(stock.contains('withDebit'), isFalse);
    final String drafts = rd('${azDir}az_drafts.dart');
    for (final String k in <String>[
      'AzStockActionDraft',
      'showAzOtherInvestActionSheet',
      'showAzPhysicalTradeSheet',
    ]) {
      expect(drafts.contains(k), isFalse, reason: k);
    }
  });

  test('各业务弹层文件里没有形态标记字段', () {
    final List<String> bodies = <String>[
      for (final String p in entries.values.toSet()) rd(p),
    ];
    for (final String s in bodies) {
      // 股票文件含三个并列入口，但不得出现按 kind 切字段的写法。
      expect(s.contains('required String kind'), isFalse,
          reason: '不允许动作类型字符串切形态');
      expect(s.contains('isBuy'), isFalse);
      expect(s.contains('withDebit'), isFalse);
      expect(s.contains('required AccountKind kind'), isFalse);
      expect(s.contains('required CategoryKind kind'), isFalse);
    }
  });

  test('结果类各自独立，不把多形态字段塞进一个类', () {
    final Map<String, List<String>> must = <String, List<String>>{
      '${azDir}az_other_invest_buy_sheet.dart': <String>[
        'class AzOtherInvestBuyDraft',
        'final bool debit;'
      ],
      '${azDir}az_other_invest_sell_sheet.dart': <String>[
        'class AzOtherInvestSellDraft',
        'final bool allowOver;'
      ],
      '${azDir}az_physical_buy_sheet.dart': <String>[
        'class AzPhysicalBuyDraft',
        'final double? shareRatio;'
      ],
      '${azDir}az_physical_sell_sheet.dart': <String>[
        'class AzPhysicalSellDraft'
      ],
      '${azDir}az_physical_rent_sheet.dart': <String>[
        'class AzPhysicalRentDraft'
      ],
      '${azDir}az_drafts.dart': <String>[
        'class AzStockBuyDraft',
        'class AzStockSellDraft',
      ],
    };
    for (final MapEntry<String, List<String>> e in must.entries) {
      final String src = rd(e.key);
      for (final String k in e.value) {
        expect(src.contains(k), isTrue, reason: '${e.key} 应含 $k');
      }
    }
    // 卖出 / 出租不再带只在买入有意义的字段。
    for (final String p in <String>[
      '${azDir}az_physical_sell_sheet.dart',
      '${azDir}az_physical_rent_sheet.dart',
    ]) {
      expect(rd(p).contains('shareRatio'), isFalse, reason: p);
    }
    expect(rd('${azDir}az_other_invest_buy_sheet.dart').contains('allowOver'),
        isFalse, reason: '买入不挂卖出专属的超额确认标记');
    expect(rd('${azDir}az_other_invest_sell_sheet.dart').contains('debit'),
        isFalse, reason: '卖出不挂买入专属的扣款开关');
  });

  test('入口分发由页面穷尽 switch 完成', () {
    final String asset = rd('lib/screens/ledger/asset_detail_screen.dart');
    for (final String fn in <String>[
      '_a6Buy(',
      '_a6Sell(',
      '_physicalBuy(',
      '_physicalSell(',
      '_physicalRent(',
      'showAzStockBuySheet(',
      'showAzStockSellSheet(',
      'showAzStockPriceSheet(',
    ]) {
      expect(asset.contains(fn), isTrue, reason: fn);
    }
    final String add = rd('lib/screens/accounts/accounts_screen.dart');
    final String edit = rd('lib/screens/accounts/account_detail_screen.dart');
    for (final String fn in <String>[
      'showLiquidAccountEditorSheet(',
      'showInvestmentAccountEditorSheet(',
      'showRestrictedAccountEditorSheet(',
      'showCreditAccountEditorSheet(',
    ]) {
      expect(add.contains(fn), isTrue, reason: fn);
      expect(edit.contains(fn), isTrue, reason: fn);
    }
    expect(add.contains('await switch (kind)'), isTrue);
    expect(edit.contains('switch (account.kind)'), isTrue);
    final String cat = rd('lib/screens/category/category_management_screen.dart');
    expect('showExpenseCategoryEditorSheet('.allMatches(cat).length, 2);
    expect('showIncomeCategoryEditorSheet('.allMatches(cat).length, 2);
    expect(cat.contains('showCategoryEditorSheet('), isFalse);
  });

  test('三个 barrel 的 part 列表与新文件一一对应', () {
    final Map<String, List<String>> barrels = <String, List<String>>{
      'lib/screens/ledger/az_sheets.dart': <String>[
        'az_other_invest_buy_sheet.dart',
        'az_other_invest_sell_sheet.dart',
        'az_physical_buy_sheet.dart',
        'az_physical_sell_sheet.dart',
        'az_physical_rent_sheet.dart',
      ],
      'lib/screens/accounts/widgets/account_sheets.dart': <String>[
        'account_liquid_editor_sheet.dart',
        'account_investment_editor_sheet.dart',
        'account_restricted_editor_sheet.dart',
        'account_credit_editor_sheet.dart',
      ],
      'lib/screens/category/widgets/category_editor_sheet.dart': <String>[
        'category_expense_editor_sheet.dart',
        'category_income_editor_sheet.dart',
      ],
    };
    for (final MapEntry<String, List<String>> e in barrels.entries) {
      final String src = rd(e.key);
      for (final String p in e.value) {
        expect(src.contains("part '"), isTrue);
        expect(src.contains(p), isTrue, reason: '${e.key} 应登记 $p');
      }
    }
  });

  test('声明式策略装配器与抽象公共组件本轮不动', () {
    expect(rd('${azDir}az_policy_form.dart').contains('_policyItems('), isTrue);
    expect(rd('${azDir}az_entry_sheet.dart').contains('showAzEntrySheet('),
        isTrue);
    expect(
        rd('lib/components/sheet/contents/form_sheet_content.dart')
            .contains('class FormSheetContent'),
        isTrue);
    expect(rd('doc/项目规范与契约.md').contains('统-20'), isTrue);
    expect(rd('doc/项目规范与契约.md').contains('E27'), isTrue);
    // 三份文档用同一句口径描述本轮拆分；提交号已从正文移除（只由 git 管理）。
    for (final String p in <String>[
      'doc/项目规范与契约.md',
      'doc/资产表结构草案.md',
      'doc/软件设计想法.md',
    ]) {
      expect(rd(p).contains('按形态拆成独立组件'), isTrue, reason: p);
      expect(RegExp(r'基线\s*`[0-9a-f]{6,40}`').hasMatch(rd(p)), isFalse,
          reason: p);
    }
  });
}
