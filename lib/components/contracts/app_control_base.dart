import 'package:material_ui/material_ui.dart';

/// 【所属模块】components/contracts · 统一契约（交互控件）
/// 【实现功能】所有族内交互控件共用的尺寸 / 变体 / 状态枚举与状态推导；禁止 `isDisabled/isLoading/isError` 布尔三连。
/// 【使用限制】状态必须由 `derive()` 从 `enabled + busy + errorText + readOnly` 推导，优先级 disabled > loading > error > readOnly > normal；组件不得自行定义三套布尔。
/// 【入参与结果】`derive({enabled, busy, errorText, readOnly, size})` 返回 AppControlBase；`interactable` 为 bool，组件据此决定是否拦点击并包 Semantics。
/// 【异常与调用方处理】不抛异常；调用方需自行处理 `errorText` 的展示与朗读，契约只负责推导状态。
enum AppControlSize { compact, standard, large }
enum AppControlVariant { primary, secondary, text, danger, ghost }
enum AppControlState { normal, hover, pressed, focus, disabled, loading, error, readOnly }

@immutable
class AppControlBase {
  const AppControlBase({
    this.size = AppControlSize.standard,
    this.variant = AppControlVariant.primary,
    this.state = AppControlState.normal,
    this.semanticLabel,
  });
  final AppControlSize size;
  final AppControlVariant variant;
  final AppControlState state;
  final String? semanticLabel;

  bool get interactable =>
      state != AppControlState.disabled &&
      state != AppControlState.loading &&
      state != AppControlState.readOnly;

  double get height => switch (size) {
        AppControlSize.compact => 40,
        AppControlSize.standard => 48,
        AppControlSize.large => 56,
      };

  factory AppControlBase.derive({
    bool enabled = true,
    bool busy = false,
    String? errorText,
    bool readOnly = false,
    AppControlSize size = AppControlSize.standard,
    AppControlVariant variant = AppControlVariant.primary,
    String? semanticLabel,
  }) {
    final state = !enabled
        ? AppControlState.disabled
        : busy
            ? AppControlState.loading
            : (errorText != null && errorText.isNotEmpty)
                ? AppControlState.error
                : readOnly
                    ? AppControlState.readOnly
                    : AppControlState.normal;
    return AppControlBase(
        size: size, variant: variant, state: state, semanticLabel: semanticLabel);
  }
}
