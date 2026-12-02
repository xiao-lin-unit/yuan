import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:yuan/components/components.dart'
    show AppEmpty, AppErrorText, AppFeedback, AppSceneryFrame;

import '../../database/ledger/az_math.dart';
import '../../database/ledger/az_record.dart';
import '../../database/ledger/az_schema.dart';
import 'package:yuan/components/function/app_detail_page.dart';
import 'package:yuan/components/function/app_floating_actions.dart';
import 'package:yuan/components/function/app_function_grid.dart';
import 'package:yuan/components/function/app_function_layout.dart';
import 'package:yuan/components/icons/app_icons.dart';
import '../../service/ledger/az_controller.dart';
import '../../styles/hero_backgrounds.dart';
import '../../styles/theme_tokens.dart';
import '../../utils/money_format.dart';
import 'az_sheets.dart';
import 'widgets/az_cards.dart';
import 'package:yuan/styles/spec/app_spec.dart';
import '../../styles/app_typography.dart';

const String _kNotFoundTitle = '资产不存在';
const String _kNotFoundBody = '这条记录可能已被删除。';
const String _kNoSub = '尚未录入次表。';
const String _kSubSection = '专属信息';
const String _kAttachSection = '关联记录';

/// AssetDetailScreen：二级功能页，用公共 [AppDetailPage]，与 home 页
/// [LedgerScreen] 的 [AppHomePage] 明确分开。布局与账户明细页同源：
/// AppSummaryHero → AppFunctionGrid → AppInfoGrid → AppFunctionSection；
/// 编辑 / 删除是首屏横排功能格，不再是右下角悬浮展开列。
/// 【所属模块】screens/ledger · 详情
/// 【实现功能】按 assetId 从共享账本取主表行，展示主表 / 次表 / 全部关联附表，并提供编辑与删除。
/// 【使用限制】页面不读库、不写库；编辑与删除走 AzWriteController；assetId 无效时展示空态。
/// 【入参与结果】构造收 assetId（由路由 /ledger/asset/:id 传入）；build 返回 AppDetailPage。
/// 【异常与调用方处理】写库异常由 AzWriteController 上抛，本页 try/catch 后用 SnackBar 提示；不吞异常后返回上一页。
class AssetDetailScreen extends StatelessWidget {
  const AssetDetailScreen({super.key, required this.assetId});

  final int assetId;

  @override
  Widget build(BuildContext context) {
    final AzController az = context.watch<AzController>();
    final AzData data = az.data;
    AzRecord? found;
    for (final AzRecord r in data.assets) {
      if (r.id == assetId) {
        found = r;
        break;
      }
    }
    if (found == null) {
      return AppDetailPage(
        title: _kNotFoundTitle,
        brandHeader: true,
        child: AppEmpty(
          icon: AppIcons.warning,
          message: _kNotFoundTitle,
          description: _kNotFoundBody,
        ),
      );
    }
    final AzRecord row = found;
    final AzTypeSpec? spec = data.typOf(row);
    final AzRecord? sub = spec == null ? null : data.subFor(row.id, spec.subTable);
    final double amount = spec == null
        ? 0
        : AzMath.valueOf(data, row, spec);
    final String status = row.text('status');

    // 功能入口从右下悬浮展开列改成首屏横排格（图标 + 文字，一步点到）。
    // 数据契约不变，仍是 AppFloatingAction 的纯 label / icon / 回调。
    final List<AppFloatingAction> actions = <AppFloatingAction>[
      AppFloatingAction(
        label: '编辑',
        icon: AppIcons.edit,
        emphasized: true,
        onPressed: () => unawaited(_edit(context, data, row, spec)),
      ),
      AppFloatingAction(
        label: '删除',
        icon: AppIcons.trash,
        onPressed: () => unawaited(_remove(context, row, spec)),
      ),
    ];

    return AppDetailPage(
      title: row.text('name').isEmpty ? '详情' : row.text('name'),
      brandHeader: true,
      // 不再有右下悬浮层，底部留白回到常规值。
      padding: const EdgeInsets.fromLTRB(
        0,
        AppLayout.pageTop,
        0,
        AppLayout.pageBottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
            child: AppSceneryFrame(
              asset: HeroBackgrounds.of('assetDetail'),
              child: AppSummaryHero(
                emphasized: true,
                label: '当前估值 / 成本',
                value: MoneyFormat.yuan0(amount),
                caption: '按次表当前估值或成本展示，不讨论增值贬值。',
                accent: null,
                // 资产页单独定主角：次要指标放与主角同源的「总收益」，
                // 而不是把已经在信息网格里出现过的「类型」再摆一遍。
                secondary: <AppInfoItem>[
                  AppInfoItem(
                    label: '总收益',
                    value: MoneyFormat.yuan(row.money('total_gain')),
                    tip: '主表登记的累计收益，按当前记录原值展示。',
                  ),
                  AppInfoItem(
                    label: '状态',
                    value: status.isEmpty ? '正常' : status,
                  ),
                ],
              ),
            ),
          ),
          // ★ 留白按层级查表，不再一路 sm 等权排队：
          //   主角 → 操作层 md（紧跟）→ 主信息组 lg（拉开）
          //   → 附表大区块 xl（最松）→ 组内 md（收紧）。
          const SizedBox(height: AppSpacingSpec.gapMd),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
            child: AppFunctionGrid(actions: actions),
          ),
          const SizedBox(height: AppSpacingSpec.gapLg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
            child: AppInfoGrid(
              items: azInfoItems(row),
              groupLabel: '资产信息',
            ),
          ),
          if (spec != null) ...<Widget>[
            const SizedBox(height: AppSpacingSpec.gapXl),
            AppFunctionSection(
              title: '${spec.label} · $_kSubSection',
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
                child: sub == null
                    ? Text(_kNoSub, style: context.appText.caption)
                    : AppInfoGrid(items: azInfoItems(sub)),
              ),
            ),
            const SizedBox(height: AppSpacingSpec.gapMd),
            AppFunctionSection(
              title: _kAttachSection,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: azAttachedSections(
                    data,
                    row.id,
                    'asset',
                    spec.subTable,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// 编辑：声明式表单带出主表 + 次表已有值，交给 AzWriteController 同事务更新。
  Future<void> _edit(
    BuildContext context,
    AzData data,
    AzRecord row,
    AzTypeSpec? spec,
  ) async {
    if (spec == null) return;
    final AzEntryDraft? draft = await showAzEntrySheet(
      context,
      spec,
      initialData: data,
      editId: row.id,
    );
    if (draft == null || !context.mounted) return;
    try {
      await context.read<AzWriteController>().updateEntry(
            spec,
            row.id,
            draft.mainValues,
            draft.subValues,
          );
    } catch (e) {
      if (context.mounted) {
        AppFeedback.of(context).error('保存失败：${AppErrorText.of(e)}');
      }
    }
  }

  /// 删除：二次确认后软删，成功才返回上一页。
  Future<void> _remove(
    BuildContext context,
    AzRecord row,
    AzTypeSpec? spec,
  ) async {
    if (spec == null) return;
    bool deleted = false;
    await showAzDeleteSheet(
      context,
      name: row.text('name'),
      onDelete: () async {
        await context.read<AzWriteController>().removeEntry(
              spec,
              row.id,
              '详情页删除',
            );
        deleted = true;
      },
    );
    // 弹层关掉之后再返回上一页，避免在已卸载的 context 上叠两次关闭。
    if (deleted && context.mounted) context.pop();
  }
}
