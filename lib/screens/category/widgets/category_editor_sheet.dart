import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:yuan/database/category/category_record.dart';
import 'package:yuan/service/category/category_controller.dart';
import 'package:yuan/service/image/image_category.dart';
import 'package:yuan/service/image/image_ref.dart';
import 'package:yuan/service/image/image_validator.dart';
import 'package:yuan/styles/app_decorations.dart';
import 'package:yuan/styles/sheet_tokens.dart';
import 'package:yuan/styles/theme_tokens.dart';
import 'package:yuan/components/function/app_function_layout.dart';
import 'package:yuan/components/icon/app_icon_badge.dart';
import 'package:yuan/components/icons/app_icons.dart';
import 'package:yuan/components/image/app_image.dart';
import 'package:yuan/components/image/image_picker_widget.dart';
import 'package:yuan/components/sheet/app_sheet_shell.dart';
import 'package:yuan/components/sheet/contents/form_sheet_content.dart';
import 'package:yuan/components/sheet/parts/sheet_primitives.dart';
import 'package:yuan/components/sheet/sheet_form_items.dart';
import 'package:yuan/styles/spec/app_spec.dart';
part 'category_editor_sheet/category_expense_editor_sheet.dart';
part 'category_editor_sheet/category_income_editor_sheet.dart';
part 'category_editor_sheet/category_editor_fields.dart';

// ── 组件私有内容（只服务本文件）────────────────────────────────
const String _kNameHint = '比如：早餐、宠物用品、房租';
const int _kNameMaxLength = 8;
const String _kIconLabel = '图标 · 点选一个，或上传自己的图片';
const int _kIconColumns = 8;
const double _kIconPreviewSize = 44;
const double _kIconCellSize = 34;

/// 打开分类编辑器（支出 / 收入各一个入口，由页面按当前类别分发）。
///
/// 【项目约定】所有「修改 / 新增」类 Sheet 一律用 [FormSheetContent]，
/// 由本函数直接声明 items；不新建 `XxxSheetContent` 之类的业务包装
/// 组件。「图标网格 / 排序输入 / 语义标记」三个特殊控件只是
/// [SheetFormCustomItem.builder] 里的私有字段，留在文件下半部分。
///
/// 结构（构造期静态可读完，与 showEditProfileSheet 逐行同构）：
///   ① 算出显示用排序号（1-based），供排序初值与提交兜底；
///   ② new 一个 [FormSheetController]；
///   ③ header：取消 / 标题 / 保存（静态槽位，壳固定在顶端）；
///   ④ child：[FormSheetContent]，同一个 controller 传进去 + items 声明；
///   ⑤ await 壳的 show，弹层关闭后函数才返回。
///
/// 【唯一一处动态逻辑】顶栏「保存」要触发 [FormSheetContent] 内部的提交
/// 链路（校验 → await _saveCategory → 成功才关闭）。header 是静态 Widget，
/// 拿不到组件内部的 FormState / 防连点标记，所以用显式句柄接起来：
/// 点保存 → controller.submit() → 内部 _submit()。
/// 工作逻辑与 showEditProfileSheet 完全相同，见 form_sheet_content.dart
/// 的 [FormSheetController] 注释。没有 Notifier / InheritedWidget / 跨帧注册。
