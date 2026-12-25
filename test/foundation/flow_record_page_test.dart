import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuan/components/function/app_amount_keypad.dart';

/// 地基：原型形态的记账录入页与抽象金额键盘。
///
/// 键盘只做表达式变换与求值，页面各自持有状态、只产出 FlowRecordDraft；
/// 两个业务页面不共享业务组件，也不用形态标记切类型。
void main() {
  String rd(String p) => File(p).readAsStringSync();

  const String expense = 'lib/screens/entry/expense_record_page.dart';
  const String income = 'lib/screens/entry/income_record_page.dart';
  const String keypad = 'lib/components/function/app_amount_keypad.dart';

  test('金额键盘求值：左结合加减、尾部运算符、空表达式', () {
    expect(AppAmountKeypad.evaluate(''), 0);
    expect(AppAmountKeypad.evaluate('17'), 17);
    expect(AppAmountKeypad.evaluate('12.5+3'), 15.5);
    expect(AppAmountKeypad.evaluate('12+3-4'), 11);
    expect(AppAmountKeypad.evaluate('12+'), 12);
    expect(AppAmountKeypad.evaluate('3-10'), -7,
        reason: '负结果原样交给页面提示，不由键盘夹成 0');
  });

  test('键盘按键表与求值同源，只有加减没有乘除', () {
    final String src = rd(keypad);
    expect(src.contains("const List<List<String>> rows"), isTrue);
    for (final String key in <String>['AC', '×', '+', '-', '.', '保存']) {
      expect(src.contains("'$key'"), isTrue, reason: '$key 应在按键表里');
    }
    expect(src.contains("'*'"), isFalse);
    expect(src.contains("'/'"), isFalse);
    expect(src.contains('static double evaluate(String expression)'), isTrue);
    expect(src.contains('onSubmit(double.parse(evaluate(expression)'), isTrue,
        reason: '提交金额必须来自同一个求值函数，不另造公式');
  });

  test('两个录入页各自独立，且都装配原型三块 + 公共键盘', () {
    for (final String p in <String>[expense, income]) {
      final String src = rd(p);
      expect(src.contains('AppPageScaffold('), isTrue);
      expect(src.contains('bottom: AppAmountKeypad('), isTrue,
          reason: '$p 的键盘应固定在 bottom 槽位');
      expect(src.contains('_CategoryGrid('), isTrue);
      expect(src.contains('const int columns = 5;'), isTrue,
          reason: '分类网格按原型的 5 列');
      expect(src.contains("hintText: '点此输入备注...'"), isTrue);
      expect(src.contains('_dateLabel(_occurredAt)'), isTrue);
      expect(src.contains('Navigator.of(context).pop(FlowRecordDraft('), isTrue,
          reason: '页面只产出草稿，不写库');
      expect(src.contains('FlowRecordDraft? show'), isTrue);
      expect(src.contains('MaterialPageRoute<FlowRecordDraft>'), isTrue,
          reason: '原型是全屏录入页，不是底部 Sheet');
      expect(src.contains("label: _more ? '收起' : '更多'"), isTrue,
          reason: '原型没有的字段收进「更多」，不堆在首屏');
      // 一个对应关系：不含另一个形态的专属字段与开关。
      expect(src.contains('prepayMode'), isFalse);
      expect(src.contains('isInstallment'), isFalse);
      expect(src.contains('required String kind'), isFalse);
    }
  });

  test('支出 / 收入各自的专属字段不串味', () {
    final String e = rd(expense);
    final String i = rd(income);
    expect(e.contains('FlowKind.expense'), isTrue);
    expect(e.contains('FlowReimburseState.pending'), isTrue);
    expect(e.contains('ImageCategory.receipt'), isTrue);
    expect(e.contains("label: _reimbursable ? '报销' : '不报销'"), isTrue);
    expect(e.contains('payableAccountsFor'), isTrue);
    expect(e.contains('要不要报税'), isFalse);
    expect(e.contains("label: '谁给的'"), isFalse);
    expect(i.contains('FlowKind.income'), isTrue);
    expect(i.contains('taxable: _taxable'), isTrue);
    expect(i.contains("label: _taxable ? '报税' : '不报税'"), isTrue);
    expect(i.contains('AccountKind.investment'), isTrue,
        reason: 'K4 投资账户不是到账候选');
    expect(i.contains('小票照片'), isFalse);
  });

  test('右下角只有一个新增按钮，由当前分段决定打开哪张录入页', () {
    final String home = rd('lib/screens/entry/entry_screen.dart');
    expect(RegExp(r'AppFloatButton\(').allMatches(home).length, 1);
    expect(home.contains('AppFloatAction'), isFalse,
        reason: '不再展开「记支出 / 记收入」两个动作');
    expect(home.contains('AppDisclosure'), isFalse);
    expect(home.contains('_expanded'), isFalse);
    expect(home.contains("label: _tab == _FlowTab.expense ? '记支出' : '记收入'"),
        isTrue);
    expect(home.contains('_tab == _FlowTab.expense ? _addExpense() : _addIncome()'),
        isTrue, reason: 'tag 为支出开支出页、为收入开收入页');
  });

  test('录入页：类型向上对齐、其它内容向下对齐、中间留白', () {
    for (final String p in <String>[expense, income]) {
      final String src = rd(p);
      expect(src.contains('scrollable: false'), isTrue,
          reason: '$p 内容区高度必须有界，才能做上下对齐');
      expect(src.contains('bottom: AppAmountKeypad('), isTrue);
      expect(src.contains('child: SingleChildScrollView('), isTrue,
          reason: '$p 类型网格独享可伸缩区，从顶部排、分类多时只滚这一块');
      expect(src.contains('类型选择向上对齐'), isTrue);
      expect(src.contains('向下对齐组'), isTrue);
      // 下组是非 flex，紧跟 Expanded 之后即贴键盘上沿。
      final int expandedAt = src.indexOf('child: SingleChildScrollView(');
      final int noteAt = src.indexOf('// 备注 + 实时金额');
      expect(expandedAt >= 0 && noteAt > expandedAt, isTrue);
    }
  });

  test('输入法覆盖原内容：录入页挂根 Navigator，页面不 resize', () {
    for (final String p in <String>[expense, income]) {
      final String src = rd(p);
      expect(src.contains('Navigator.of(context, rootNavigator: true)'), isTrue,
          reason: '$p 挂在 AppShell 之上，不受 body 的键盘 resize 约束');
      expect(src.contains('scrollable: false'), isTrue);
      expect(src.replaceAll('AppPageScaffold(', '').contains('Scaffold('), isFalse);
      expect(src.contains('【输入法口径】'), isTrue);
    }
    // 全局根开关仍是 true：其它二级 Sheet 的键盘避让不受影响。
    final String shell = rd('lib/router/router_shell.dart');
    expect(shell.contains('resizeToAvoidBottomInset: true'), isTrue);
  });

  test('根 route 补 Material 祖先：TextField 不再报 No Material widget found',
      () {
    for (final String p in <String>[expense, income]) {
      final String src = rd(p);
      expect(src.contains('return Material('), isTrue,
          reason: '$p 脱离 AppShell 的 Scaffold 后必须自己给 Material 祖先');
      expect(src.contains('color: cs.surface,'), isTrue);
      expect(src.contains('child: AppPageScaffold('), isTrue,
          reason: '只包一层 Material，不建第二层 Scaffold');
      // Material 必须在 AppPageScaffold 之前（祖先），否则 TextField 仍找不到。
      expect(src.indexOf('return Material(') < src.indexOf('child: AppPageScaffold('),
          isTrue);
      expect(src.contains('TextField('), isTrue,
          reason: '备注与对手方输入框需要 Material 祖先');
      expect(src.contains('resizeToAvoidBottomInset'), isFalse,
          reason: 'Material 不触发键盘 resize，输入法仍覆盖原内容');
      expect(src.replaceAll('AppPageScaffold(', '').contains('Scaffold('), isFalse);
    }
  });

  test('账户选择：按类别分组的图标网格，不是下拉 / SimpleDialog', () {
    const String picker = 'lib/screens/entry/widgets/flow_account_picker.dart';
    final String src = rd(picker);
    expect(src.contains('AppSheetShell.show<int>('), isTrue);
    expect(src.contains("title: '选择一个账户'"), isTrue);
    expect(src.contains('AccountKind.groupOrder'), isTrue,
        reason: '分组顺序与账户页同一真源');
    expect(src.contains('const int columns = 5;'), isTrue);
    expect(src.contains('accountTypeIcon'), isTrue,
        reason: '图标不另造一份映射');
    expect(src.contains("'不选择账户'"), isTrue);
    expect(src.contains('MoneyFormat.yuan(a.balance)'), isTrue);
    expect(src.contains('SheetActions.close<int>'), isTrue);
    expect(src.contains('SimpleDialog'), isFalse);
    expect(src.contains('DropdownButton'), isFalse);
    for (final String p in <String>[expense, income]) {
      final String page = rd(p);
      expect(page.contains('showFlowAccountPicker('), isTrue);
      expect(page.contains('showDialog<int>'), isFalse);
      expect(page.contains('SimpleDialogOption'), isFalse);
    }
  });

  test('顶栏关闭键与快捷信息行：X 关闭、chip 不是下拉', () {
    for (final String p in <String>[expense, income]) {
      final String src = rd(p);
      expect(src.contains("icon: const Icon(AppIcons.clear)"), isTrue);
      expect(src.contains("tooltip: '关闭'"), isTrue);
      expect(src.contains('_ChipRow('), isTrue);
      expect(src.contains('CNY'), isTrue);
      expect(src.contains('快捷信息行'), isTrue);
      expect(src.contains('DropdownButton'), isFalse);
    }
  });

  test('「更多」只展开本页确有的补充字段，不照抄参考图', () {
    final String e = rd(expense);
    final String i = rd(income);
    for (final String src in <String>[e, i]) {
      expect(src.contains("label: '图片'"), isFalse,
          reason: '图片 chip 改成更多');
      expect(src.contains('更多信息'), isFalse);
      expect(src.contains("label: _more ? '收起' : '更多'"), isTrue);
      expect(src.contains('onTap: _toggleMore'), isTrue);
      expect(src.contains('if (_more) _moreBlock(context)'), isTrue);
      expect(src.contains('Switch('), isFalse,
          reason: '报销 / 报税状态只有 chip 一个入口，展开块里不再放重复开关');
    }
    // 支出页确实有小票照片功能，所以「更多」里展示；收入页没有，就不摆空功能。
    expect(e.contains("labelText: '付给谁'"), isTrue);
    expect(e.contains('小票照片'), isTrue);
    expect(e.contains('ImageCategory.receipt'), isTrue);
    expect(i.contains("labelText: '谁给的'"), isTrue);
    expect(i.contains('小票照片'), isFalse);
    expect(i.contains('ImageCategory.receipt'), isFalse);
  });

  test('日期与时间都允许用户修改，不再固定为当前时间', () {
    for (final String p in <String>[expense, income]) {
      final String src = rd(p);
      expect(src.contains('Future<void> _pickOccurredAt()'), isTrue);
      expect(src.contains('showDatePicker('), isTrue);
      expect(src.contains('showTimePicker('), isTrue);
      expect(src.contains('initialTime: TimeOfDay.fromDateTime(_occurredAt)'),
          isTrue);
      expect(src.contains('date.year,\n          date.month,\n          date.day,\n          time.hour,\n          time.minute'),
          isTrue, reason: '时间取自用户选的 TimeOfDay，不再回抄 _occurredAt.hour');
      expect(src.contains('_occurredAt.hour,\n          _occurredAt.minute'), isFalse);
      expect(src.contains('_pickDate()'), isFalse);
      expect(src.contains('_dateLabel(_occurredAt)'), isTrue,
          reason: 'chip 文案本来就带 HH:mm，选完时间即时可见');
    }
  });

  test('报销 / 报税状态：文字区分 + 选中态主题色，默认不报销 / 不报税', () {
    final String e = rd(expense);
    final String i = rd(income);
    expect(e.contains("label: _reimbursable ? '报销' : '不报销'"), isTrue);
    expect(e.contains('active: _reimbursable'), isTrue);
    expect(i.contains("label: _taxable ? '报税' : '不报税'"), isTrue);
    expect(i.contains('active: _taxable'), isTrue);
    for (final String src in <String>[e, i]) {
      expect(src.contains('bool _reimbursable = false;') ||
          src.contains('bool _taxable = false;'), isTrue,
          reason: '默认选中态为 false，即不报销 / 不报税');
      expect(src.contains('this.active = false'), isTrue,
          reason: '_Chip 未选态默认白底');
      expect(src.contains('color: c.active ? cs.primary : cs.surface'), isTrue,
          reason: '选中主题色底、未选白底');
      expect(src.contains('color: c.active ? cs.onPrimary : cs.onSurface'),
          isTrue);
      expect(src.contains('AppBorderSpec.hairline'), isTrue,
          reason: '未选白底用发丝线勾边，边界看得见');
    }
  });

  test('Hero 卡与月汇总是本月口径，不含最近 30 天滚动', () {
    final String hero = rd('lib/screens/entry/entry_screen/flow_hero.dart');
    expect(hero.contains('FlowMonthSummary month'), isTrue);
    expect(hero.contains('month.balance'), isTrue);
    expect(hero.contains('当月 1 日 ~ 今天'), isTrue);
    expect(hero.contains('最近 30 天'), isTrue, reason: '注释写明不是 30 天滚动');
    expect(hero.contains('Duration(days: 30)'), isFalse);
    final String facade = rd('lib/service/flow/flow_query_facade.dart');
    expect(facade.contains('Duration(days: 30)'), isFalse);
    expect(facade.contains('口径为当月 1 日 ~ 今天已生成的记录'), isTrue);
    expect(facade.contains('_flowTotals(db, mFrom, dayTo, bookId)'), isTrue,
        reason: '流水合计与单据同一窗口，Hero 不会算到月底');
  });

  test('首页快照窗口恒为当月 1 日 ~ 今天', () {
    final String src = rd('lib/service/flow/flow_query_facade.dart');
    expect(src.contains('int days = 30'), isFalse,
        reason: '不再用固定 N 天滚动窗口');
    expect(
      RegExp(r'Future<FlowHomeSnapshot>\s+homeSnapshot\([\s\S]{0,260}?\)\s+async')
          .hasMatch(src),
      isTrue,
    );
    expect(src.contains('final int dayCount = day0.day;'), isTrue,
        reason: '天数由今天是当月几号决定');
    expect(src.contains('dao.listRange(db, mFrom, dayTo'), isTrue,
        reason: '单据读库范围到今天 24:00 为止');
    expect(src.contains('_flowTotals(db, mFrom, dayTo, bookId)'), isTrue,
        reason: '流水合计与单据同一窗口');
    expect(src.contains('for (int i = 0; i < dayCount; i++)'), isTrue);
    expect(src.contains('final DateTime d = day0.subtract(Duration(days: i));'),
        isTrue, reason: '今天倒序到 1 号');
    final String list =
        rd('lib/screens/entry/widgets/flow_day_cards/flow_day_list.dart');
    expect(list.contains('当月 1 日 ~ 今天'), isTrue);
  });

  test('入口切换：主页面调全屏页，旧表单组件已删', () {
    final String home = rd('lib/screens/entry/entry_screen.dart');
    expect(home.contains('showExpenseRecordPage(context)'), isTrue);
    expect(home.contains('showIncomeRecordPage(context)'), isTrue);
    expect(home.contains('showExpenseRecordSheet'), isFalse);
    expect(home.contains('showIncomeRecordSheet'), isFalse);
    // 旧表单文件若仍留在仓库，也只是未被引用的历史件：主页面不再 import。
    expect(home.contains('flow_sheets/'), isFalse);
    expect(home.contains('flow_form_fields'), isFalse);
    expect(
      rd('lib/components/components.dart').contains(
        "export 'package:yuan/components/function/app_amount_keypad.dart';",
      ),
      isTrue,
    );
  });
}
