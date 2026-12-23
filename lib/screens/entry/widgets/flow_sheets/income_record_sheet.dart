import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:yuan/components/components.dart'
    show
        AppSheetShell,
        FormSheetContent,
        FormSheetController,
        SheetCancelAction,
        SheetFormCustomItem,
        SheetFormItem,
        SheetFormMultiLineTextItem,
        SheetFormSingleLineTextItem,
        SheetFormToggleItem,
        SheetFormValues,
        SheetHeader,
        SheetTextAction;
import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/database/category/category_record.dart';
import 'package:yuan/database/flow/flow_record.dart';
import 'package:yuan/screens/entry/widgets/flow_form_fields.dart';
import 'package:yuan/service/account/account_controller.dart';

/// 「记收入」：与记支出并列的独立组件，本文件不含支出专属字段。
/// 【所属模块】screens/entry · 记收入弹层
/// 【实现功能】收集一笔收入并产出 [FlowRecordDraft]；分类 / 账户 / 日期 / 要不要报税各归各位。
/// 【使用限制】复用的全是抽象公共组件；不写库；K4 投资账户不是到账候选；取消返回 null。
/// 【入参与结果】收 context；返回 `Future<FlowRecordDraft?>`。
/// 【异常与调用方处理】提交校验失败抛 ArgumentError 保留弹窗；写库异常由服务上抛。
Future<FlowRecordDraft?> showIncomeRecordSheet(BuildContext context) async {
  final int today = DateTime.now().millisecondsSinceEpoch;
  final List<AccountRecord> accounts = context
      .read<AccountController>()
      .all
      .where((AccountRecord a) =>
          a.deletedAt == null &&
          !a.archived &&
          a.kind != AccountKind.investment)
      .toList(growable: false);
  final FormSheetController controller = FormSheetController();
  final SheetFormValues? values =
      await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: '记收入',
      centered: true,
      leading: const SheetCancelAction(),
      trailing: SheetTextAction(
        label: '保存',
        emphasized: true,
        onTap: controller.submit,
      ),
    ),
    child: FormSheetContent(
      controller: controller,
      items: <SheetFormItem>[
        const SheetFormSingleLineTextItem(
          key: 'flowAmount',
          label: '金额',
          isRequired: true,
          keyboardType: TextInputType.numberWithOptions(decimal: true),
          validator: _positive,
        ),
        SheetFormCustomItem(
          key: 'flowCategoryId',
          label: '是什么收入',
          isRequired: true,
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              FlowCategoryField(
            kind: CategoryKind.income,
            initial: null,
            onChanged: onChanged,
          ),
        ),
        SheetFormCustomItem(
          key: 'flowAccountId',
          label: '进哪个账户',
          isRequired: true,
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              FlowAccountField(
            accounts: accounts,
            initial: null,
            onChanged: onChanged,
          ),
        ),
        SheetFormCustomItem(
          key: 'flowDate',
          label: '什么时候收的',
          isRequired: true,
          initialValue: today,
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              FlowDateField(initial: today, onChanged: onChanged),
        ),
        const SheetFormSingleLineTextItem(
          key: 'flowCounterparty',
          label: '谁给的',
        ),
        const SheetFormToggleItem(
          key: 'flowTaxable',
          label: '要不要报税',
          infoMessage: '只是标记一下，方便汇总；软件不算税额。',
        ),
        const SheetFormMultiLineTextItem(
          key: 'flowNote',
          label: '备注',
          minLines: 2,
          maxLines: 3,
          showCounter: false,
        ),
      ],
      onSubmit: (SheetFormValues v) async {
        if ((double.tryParse(v.text('flowAmount').trim()) ?? 0) <= 0) {
          throw ArgumentError('请填写大于 0 的金额');
        }
        if (v.raw('flowCategoryId') is! int) {
          throw ArgumentError('请选择分类');
        }
        if (v.raw('flowAccountId') is! int) {
          throw ArgumentError('请选择到账账户');
        }
      },
    ),
  );
  if (values == null) return null;
  final Object? date = values.raw('flowDate');
  return FlowRecordDraft(
    kind: FlowKind.income,
    amount: double.tryParse(values.text('flowAmount').trim()) ?? 0,
    categoryId: values.raw('flowCategoryId') as int,
    accountId: values.raw('flowAccountId') as int,
    occurredAt:
        DateTime.fromMillisecondsSinceEpoch(date is int ? date : today),
    counterparty: values.text('flowCounterparty').trim(),
    note: values.text('flowNote').trim(),
    taxable: values.flag('flowTaxable'),
  );
}

String? _positive(String value) {
  final double v = double.tryParse(value.trim()) ?? 0;
  if (v <= 0) return '请填写大于 0 的金额';
  return null;
}
