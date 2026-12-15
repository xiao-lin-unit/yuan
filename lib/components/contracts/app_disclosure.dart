import 'package:material_ui/material_ui.dart';

/// 【所属模块】components/contracts · 统一契约（受控展开族）
/// 【实现功能】AppTabs / AppSegmented / AppCollapse / AppSteps / AppFloatButton 共用的受控展开状态与切换规则。
/// 【使用限制】一律受控，组件不持有 activeKey；`toggle` 返回新实例，调用方必须把新 Set 写回外部状态并存进 onChanged。
/// 【入参与结果】`AppDisclosure({activeKeys, required onChanged, mode})`；`isActive(key)` 返回 bool；`toggle(key)` 返回新的 AppDisclosure，single 恒保持一个、accordion 最多一个、multiple 可多选。
/// 【异常与调用方处理】不抛异常；`onChanged` 为必填，调用方需自行在回调里 setState / notify，否则界面不会更新。
enum AppExpandMode { single, multiple, accordion }

@immutable
class AppDisclosure {
  const AppDisclosure({
    this.activeKeys = const <String>{},
    required this.onChanged,
    this.mode = AppExpandMode.single,
  });
  final Set<String> activeKeys;
  final ValueChanged<Set<String>> onChanged;
  final AppExpandMode mode;

  bool isActive(String key) => activeKeys.contains(key);

  AppDisclosure toggle(String key) {
    final next = <String>{...activeKeys};
    final wasActive = next.contains(key);
    if (mode == AppExpandMode.single) {
      next
        ..clear()
        ..add(key);
    } else if (mode == AppExpandMode.accordion) {
      next.clear();
      if (!wasActive) next.add(key);
    } else {
      if (wasActive) {
        next.remove(key);
      } else {
        next.add(key);
      }
    }
    return AppDisclosure(activeKeys: next, onChanged: onChanged, mode: mode);
  }
}
