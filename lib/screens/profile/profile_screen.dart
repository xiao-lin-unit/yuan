import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:yuan/components/components.dart'
    show AppFeedback, AppPageHeader, AppSectionTitle;

import 'package:yuan/styles/theme_tokens.dart';
import 'package:yuan/components/scaffold/app_page_scaffold.dart';
import 'package:yuan/screens/profile/widgets/user/profile_user_section.dart';
import 'package:yuan/screens/profile/widgets/function/profile_function_section.dart';
import 'package:yuan/screens/profile/widgets/manage/profile_manage_section.dart';
import 'package:yuan/screens/profile/widgets/about/profile_about_section.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 当前已注册的二级页 key，与 router_shell.dart 里 ShellRoute 内部的
/// GoRoute 一一对应（路径为 `/profile/<key>`）。
///
/// 【为什么要有这张静态表】路由没注册时异常会被吞掉，用户看到的就是
/// 「点了没反应」。现在改成构造期查表：不在表里 → 明确提示；在表里 →
/// 一定跳得过去。新增二级页时改两处：router_shell 加 GoRoute、这里加 key。
const Set<String> _kRegisteredSubPages = <String>{'category'};

/// 「我的」页面：四个分区全部换用 components/data/ 新组件。
///
/// 页面壳仍是 [AppPageScaffold] —— 项目硬约束「AppShell 是全局唯一
/// Scaffold，AppPageScaffold 只是纯内容骨架」不能破，换 AppScaffold
/// 会造成双 Scaffold / 双键盘避让。这里只重做「壳里的内容」。
///
/// 视觉语言：AppPageHeader 大标题 → AppIdentityCard 身份卡 →
/// 三组 AppSectionTitle + AppMenuGroup，中性卡面 + 发丝线 + 8 点网格，
/// 无渐变徽章、无装饰线、无彩色图标底色。
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  /// 【动态跳转，工作逻辑】
  ///   1. key 为空 → 不处理；
  ///   2. key 不在表里 → AppFeedback 明确提示「开发中」，绝不静默失败；
  ///   3. 已注册 → `context.push('/profile/<key>')`，保留返回栈；
  ///   4. push 返回 Future，工程开了 unawaited_futures，显式 unawaited。
  void _onItemTap(BuildContext context, String? key) {
    if (key == null) return;
    if (!_kRegisteredSubPages.contains(key)) {
      AppFeedback.of(context).message('这个功能还在开发中');
      return;
    }
    unawaited(context.push('/profile/$key'));
  }

  @override
  Widget build(BuildContext context) {
    return AppPageScaffold(
      showAppBar: false,
      padding: const EdgeInsets.fromLTRB(0, AppSpacingSpec.gapXs, 0, AppLayout.pageBottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const AppPageHeader(
            '我的',
            subtitle: '资料、偏好与关于',
          ),
          const SizedBox(height: AppSpacingSpec.gapSm),
          const ProfileUserSection(),
          const SizedBox(height: AppSpacingSpec.gapLg),
          const AppSectionTitle('功能'),
          const ProfileFunctionSection(),
          const SizedBox(height: AppSpacingSpec.gapLg),
          const AppSectionTitle('管理'),
          ProfileManageSection(
            onItemTap: (String? key) => _onItemTap(context, key),
          ),
          const SizedBox(height: AppSpacingSpec.gapLg),
          const AppSectionTitle('关于'),
          ProfileAboutSection(
            onAboutTap: () => _onItemTap(context, 'about'),
          ),
        ],
      ),
    );
  }
}
