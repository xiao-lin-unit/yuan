import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/components.dart' show AppEmpty, AppPageHeader;

import 'package:yuan/styles/theme_tokens.dart';
import 'package:yuan/components/icons/app_icons.dart';
import 'package:yuan/components/scaffold/app_page_scaffold.dart';
import 'package:yuan/styles/spec/app_spec.dart';

// ── 页面私有内容 ───────────────────────────────────────────────
const String _kPageTitle = '分析';
const String _kPageSubtitle = '积累一段时间的收支后，这里会呈现趋势与占比';
const String _kEmptyTitle = '暂时没有可分析的数据';
const String _kEmptyDescription = '积累一段时间的收支后，这里会呈现趋势与占比。';

/// 【A 标准】占位页也用新组件组装：AppPageHeader 大标题 + AppEmpty 空态。
/// 页面壳仍是 AppPageScaffold（AppShell 是全局唯一 Scaffold）。
class AnalysisScreen extends StatelessWidget {
  const AnalysisScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AppPageScaffold(
      showAppBar: false,
      padding: const EdgeInsets.fromLTRB(0, AppSpacingSpec.gapXs, 0, AppLayout.pageBottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: const <Widget>[
          AppPageHeader(_kPageTitle, subtitle: _kPageSubtitle),
          SizedBox(height: AppSpacingSpec.gapXl),
          AppEmpty(
            icon: AppIcons.analysis,
            message: _kEmptyTitle,
            description: _kEmptyDescription,
          ),
        ],
      ),
    );
  }
}
