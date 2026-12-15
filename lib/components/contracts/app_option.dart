import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/contracts/app_content_status.dart';

/// 【所属模块】components/contracts · 统一契约（数据族）
/// 【实现功能】AppSelect / AppCascader / AppTree / AppTable / AppSegmented / AppRadio / AppCheckbox 等共用的选项与集合结构，含四态与分页。
/// 【使用限制】集合值必须不可变（单选 T / 多选 `List<T>`）；`status` 一律走 AppCollectionStatus，不得另起 loading 布尔；`itemBuilder` 不得在组件外重复实现一套。
/// 【入参与结果】`AppOption(label, value, {disabled, children, extra})`；`AppCollection({items, value, onChanged, ...})` 的 `hasMore` 由 total/page/pageSize 派生；`contentStatus` 映射到 AppContentStatus 供四态渲染。
/// 【异常与调用方处理】不抛异常；`onChanged` 为 null 时集合为只读，调用方需自行保证只读态下不展示「可点击」 affordance。
@immutable
class AppOption<T> {
  const AppOption(this.label, this.value, {
    this.disabled = false,
    this.children = const [],
    this.extra,
  });
  final String label;
  final T value;
  final bool disabled;
  final List<AppOption<T>> children;
  final Object? extra;
}

enum AppCollectionStatus { idle, loading, empty, error, noNetwork }

@immutable
class AppCollection<T> {
  const AppCollection({
    this.items = const [],
    this.value,
    this.onChanged,
    this.multiple = false,
    this.status = AppCollectionStatus.idle,
    this.total,
    this.page = 1,
    this.pageSize = 20,
    this.onPageChanged,
    this.itemBuilder,
  });
  final List<AppOption<T>> items;
  final Object? value;
  final ValueChanged<Object?>? onChanged;
  final bool multiple;
  final AppCollectionStatus status;
  final int? total;
  final int page;
  final int pageSize;
  final ValueChanged<int>? onPageChanged;
  final Widget Function(BuildContext, AppOption<T>)? itemBuilder;

  bool get hasMore => total != null && page * pageSize < total!;
  AppContentStatus get contentStatus => switch (status) {
        AppCollectionStatus.idle => AppContentStatus.content,
        AppCollectionStatus.loading => AppContentStatus.loading,
        AppCollectionStatus.empty => AppContentStatus.empty,
        AppCollectionStatus.error => AppContentStatus.error,
        AppCollectionStatus.noNetwork => AppContentStatus.noNetwork,
      };
}
