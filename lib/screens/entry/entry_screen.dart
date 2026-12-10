import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/components.dart' show AppEmpty, AppPageHeader;

import 'package:yuan/styles/theme_tokens.dart';
import 'package:yuan/components/icons/app_icons.dart';
import 'package:yuan/components/scaffold/app_page_scaffold.dart';
import 'package:yuan/styles/spec/app_spec.dart';

// ── 页面私有内容（只服务本页，样式一律走全局层）───────────────
const String _kPageTitle = '记账';
const String _kPageSubtitle = '记下每一笔收支，账目从这里开始清晰';
const String _kEmptyTitle = '还没有记过一笔';
const String _kEmptyDescription = '记下第一笔收支，账目从这里开始清晰起来。';

/// 【A 标准】占位页也用新组件组装：AppPageHeader 大标题 + AppEmpty 空态。
/// 页面壳仍是 AppPageScaffold（AppShell 是全局唯一 Scaffold）。
class EntryScreen extends StatelessWidget {
  const EntryScreen({super.key});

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
            icon: AppIcons.entry,
            message: _kEmptyTitle,
            description: _kEmptyDescription,
          ),
        ],
      ),
    );
  }
}
