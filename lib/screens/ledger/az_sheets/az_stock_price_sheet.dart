part of '../az_sheets.dart';

/// 更新实时价：实时价由用户自己填，不联网查询；清空表示暂不估值。
/// 【所属模块】screens/ledger · 股票交易弹层（更新实时价）
/// 【实现功能】收集一个实时价，返回 `double?`；不再借用买入 / 卖出的结果类。
/// 【使用限制】实时价由用户自己填，不联网查询；不写库；复用的全是抽象公共组件。
/// 【入参与结果】收 context；返回 `Future<double?>`，取消返回 null，清空按 0 由调用方转 null。
/// 【异常与调用方处理】不抛异常；写库异常由 AzStockTradeService 上抛。
Future<double?> showAzStockPriceSheet(BuildContext context) async {
  final FormSheetController controller = FormSheetController();
  final SheetFormValues? v = await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: '更新实时价',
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
      items: const <SheetFormItem>[
        SheetFormSingleLineTextItem(
          key: _kStockPriceKey,
          label: '实时价',
          keyboardType: TextInputType.numberWithOptions(decimal: true),
        ),
      ],
      onSubmit: null,
    ),
  );
  if (v == null) return null;
  return double.tryParse(v.text(_kStockPriceKey).trim());
}
