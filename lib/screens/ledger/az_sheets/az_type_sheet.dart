part of '../az_sheets.dart';
Future<AzTypeSpec?> showAzTypeSheet(BuildContext context, {required String side}) {
  final List<SheetCategory<AzTypeSpec>> categories = <SheetCategory<AzTypeSpec>>[];
  for (final AzTypeGroup g in AzSchema.groups) {
    if (g.side != side) continue;
    for (final AzTypeSpec t in AzSchema.typesOfGroup(g.key)) {
      categories.add(SheetCategory<AzTypeSpec>(
        value: t,
        label: '${g.label} · ${t.label}',
        icon: azTypeIcon(t),
      ));
    }
  }
  return AppSheetShell.show<AzTypeSpec>(
    context,
    header: SheetHeader(
      title: side == 'asset' ? '新增资产' : '新增负债',
      subtitle: '请选择类型',
      centered: true,
      leading: const SheetCloseButton(),
    ),
    child: CategorySheetContent<AzTypeSpec>(
      categories: categories,
      allLabel: '全部类型',
    ),
  );
}

/// ① 新增 / 编辑：表单项由「类型策略」给出，不再按 DDL 列平铺。
/// 关联账户 / 抵押资产 / 图标 / 日期 / 枚举都有对应控件，用户不填技术主键。
/// 【所属模块】screens/ledger · 新增表单
/// 【实现功能】按 AzTypePolicy 渲染一类专属字段，提交后把 SheetFormValues 转成 AzEntryDraft；编辑时带出已有值。
/// 【使用限制】字段名必须来自策略；金额按 String 提交；百分数按界面数值 /100 写库；日期写毫秒；表单不写库。
/// 【入参与结果】收 context / spec / 可选 initialData 与 editId；返回 Future<AzEntryDraft?>，取消返回 null。
/// 【异常与调用方处理】未登记类型由 AzTypePolicies.of 抛 ArgumentError；调用方必须判 null 与 mounted。