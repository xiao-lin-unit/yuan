import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:yuan/components/components.dart'
    show
        AppSheetShell,
        FormSheetContent,
        SingleImagePickerWidget,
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
import 'package:yuan/service/image/image_category.dart';
import 'package:yuan/service/image/image_validator.dart';
import 'package:yuan/styles/sheet_tokens.dart';

/// 「记支出」：一个形态一个组件，本文件不含收入专属字段与形态开关。
/// 【所属模块】screens/entry · 记支出弹层
/// 【实现功能】收集一笔支出并产出 [FlowRecordDraft]；分类走公共单选选择器、账户走 payableAccountsFor、日期走 showDatePicker。
/// 【使用限制】复用的全是抽象公共组件；不写库；提交校验失败抛 ArgumentError 保留弹窗；取消返回 null。
/// 【入参与结果】收 context；返回 `Future<FlowRecordDraft?>`（草稿已转成共用写入口的形态）。
/// 【异常与调用方处理】写库异常由服务上抛，调用方自行 try/catch 提示。
Future<FlowRecordDraft?> showExpenseRecordSheet(BuildContext context) async {
  final int today = DateTime.now().millisecondsSinceEpoch;
  final List<AccountRecord> accounts =
      context.read<AccountController>().payableAccountsFor(null);
  final FormSheetController controller = FormSheetController();
  final SheetFormValues? values =
      await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: '记支出',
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
          label: '花在哪',
          isRequired: true,
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              FlowCategoryField(
            kind: CategoryKind.expense,
            initial: null,
            onChanged: onChanged,
          ),
        ),
        SheetFormCustomItem(
          key: 'flowAccountId',
          label: '从哪个账户付',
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
          label: '什么时候花的',
          isRequired: true,
          initialValue: today,
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              FlowDateField(initial: today, onChanged: onChanged),
        ),
        const SheetFormSingleLineTextItem(
          key: 'flowCounterparty',
          label: '付给谁',
        ),
        const SheetFormMultiLineTextItem(
          key: 'flowNote',
          label: '备注',
          minLines: 2,
          maxLines: 3,
          showCounter: false,
        ),
        SheetFormCustomItem(
          key: 'flowImage',
          label: '小票照片',
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              SingleImagePickerWidget(
            category: ImageCategory.receipt,
            size: AppSheetSize.avatarSize,
            onImageChanged: onChanged,
          ),
        ),
        const SheetFormToggleItem(
          key: 'flowReimbursable',
          label: '这条能报销吗',
          infoMessage: '勾选后进待报销清单；报销到账后整体销账，不计入收入。',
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
          throw ArgumentError('请选择付款账户');
        }
      },
    ),
  );
  if (values == null) return null;
  final Object? date = values.raw('flowDate');
  return FlowRecordDraft(
    kind: FlowKind.expense,
    amount: double.tryParse(values.text('flowAmount').trim()) ?? 0,
    categoryId: values.raw('flowCategoryId') as int,
    accountId: values.raw('flowAccountId') as int,
    occurredAt: DateTime.fromMillisecondsSinceEpoch(
      date is int ? date : today,
    ),
    counterparty: values.text('flowCounterparty').trim(),
    note: values.text('flowNote').trim(),
    reimburseState: values.flag('flowReimbursable')
        ? FlowReimburseState.pending
        : FlowReimburseState.none,
    imageCandidate: values.raw('flowImage') is ImageCandidate
        ? values.raw('flowImage') as ImageCandidate
        : null,
  );
}

String? _positive(String value) {
  final double v = double.tryParse(value.trim()) ?? 0;
  if (v <= 0) return '请填写大于 0 的金额';
  return null;
}
