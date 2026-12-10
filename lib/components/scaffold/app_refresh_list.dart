import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/contracts/app_content_status.dart';
import 'package:yuan/components/crosscutting/app_l10n.dart';
import 'package:yuan/components/feedback/app_empty.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/scaffold · 页面骨架族
/// 【实现功能】下拉刷新列表；RefreshIndicator 的状态文案统一走 AppL10n，空 / 错 / 加载由 AppPageState 调度，appCollection 的分页用 hasMore + onPageChanged。
/// 【使用限制】`onRefresh` 必填且必须异步完成；`itemCount` 与 `itemBuilder` 必须同源；`hasMore` 为真时由调用方在 onPageChanged 里自行取下一页，组件不发请求。
/// 【入参与结果】`AppRefreshList({status, itemCount, itemBuilder, onRefresh, hasMore, onPageChanged})` 返回 Widget；无返回值以外的状态。
/// 【异常与调用方处理】`onRefresh` 抛异常时 RefreshIndicator 会把它上抛，调用方需自行 try/catch 并把 status 改为 error，不要吞掉后停在 loading。
class AppRefreshList extends StatelessWidget {
  const AppRefreshList({
    super.key,
    required this.status,
    required this.itemCount,
    required this.itemBuilder,
    required this.onRefresh,
    this.hasMore = false,
    this.onPageChanged,
    this.separator,
  });
  final AppContentStatus status;
  final int itemCount;
  final Widget Function(BuildContext, int) itemBuilder;
  final Future<void> Function() onRefresh;
  final bool hasMore;
  final ValueChanged<int>? onPageChanged;
  final Widget? separator;

  @override
  Widget build(BuildContext context) {
    if (status == AppContentStatus.empty) {
      return AppEmpty(onAction: onRefresh, actionLabel: AppL10n.retry);
    }
    if (status == AppContentStatus.error ||
        status == AppContentStatus.noNetwork) {
      return Center(
        child: FilledButton(
          onPressed: onRefresh,
          child: Text(AppL10n.retry),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.separated(
        padding: const EdgeInsets.all(AppSpacingSpec.gapMd),
        itemCount: itemCount + (hasMore ? 1 : 0),
        separatorBuilder: (_, _) =>
            separator ?? const SizedBox(height: AppSpacingSpec.gapXs),
        itemBuilder: (context, i) {
          if (i >= itemCount) {
            return Padding(
              padding: const EdgeInsets.all(AppSpacingSpec.gapMd),
              child: Center(
                child: TextButton(
                  onPressed: onPageChanged == null
                      ? null
                      : () => onPageChanged!((i ~/ 20) + 2),
                  child: Text(AppL10n.loadMore),
                ),
              ),
            );
          }
          return itemBuilder(context, i);
        },
      ),
    );
  }
}
