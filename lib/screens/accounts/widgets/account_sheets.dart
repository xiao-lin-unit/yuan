import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/service/account/account_controller.dart';
import 'package:yuan/service/account/credit_card_account_controller.dart';
import 'package:yuan/service/account/account_kind_policy.dart';
import 'package:yuan/service/account/credit_statement_period.dart';
import 'package:yuan/service/account/savings_account_controller.dart';
import 'package:yuan/styles/app_decorations.dart';
import 'package:yuan/utils/money_format.dart';
import 'package:yuan/components/icons/app_icons.dart';
import 'package:yuan/components/sheet/app_sheet_shell.dart';
import 'package:yuan/components/sheet/contents/category_pick_adapter.dart';
import 'package:yuan/components/sheet/contents/category_picker_sheet_content.dart';
import 'package:yuan/components/sheet/contents/category_sheet_content.dart';
import 'package:yuan/components/sheet/contents/confirm_sheet_content.dart';
import 'package:yuan/components/sheet/contents/form_sheet_content.dart';
import 'package:yuan/components/sheet/parts/sheet_primitives.dart';
import 'package:yuan/components/sheet/sheet_form_items.dart';
import 'package:yuan/components/sheet/sheet_models.dart';
import 'package:yuan/styles/spec/app_spec.dart';
import 'package:yuan/styles/app_typography.dart';
import 'package:yuan/styles/sheet_tokens.dart';
part 'account_sheets/account_kind_picker.dart';
part 'account_sheets/account_liquid_editor_sheet.dart';
part 'account_sheets/account_investment_editor_sheet.dart';
part 'account_sheets/account_restricted_editor_sheet.dart';
part 'account_sheets/account_credit_editor_sheet.dart';
part 'account_sheets/account_transfer_repay_sheet.dart';
part 'account_sheets/account_credit_sheets.dart';
part 'account_sheets/account_lifecycle_sheets.dart';
part 'account_sheets/account_sheet_fields.dart';

// ── 模块私有文案 / 校验上限（样式一律走全局令牌）────────────────
const int _kNameMaxLength = 12;
const String _kNumberError = '请输入大于 0 的数值';
/// ══════════════════════════════════════════════════════════════════
/// Sheet 组件使用契约（项目约定）在本模块的落点
/// ══════════════════════════════════════════════════════════════════
/// ① 修改 / 新增 → [FormSheetContent]：新增/编辑账户、转账、还款、
///    消费出账、余额调整、已用额度校准、调整额度、修改绑定用途；
/// ③ 确认操作 → [ConfirmSheetContent]：归档、恢复、删除；
/// ⑤ 带图标的类型选择 → [CategorySheetContent]：新增账户先选三大类。
/// **没有新建任何 `XxxAccountSheetContent` 业务包装组件**：所有表单都是
/// 本文件里一次 `items:` 声明，特殊控件只是 `SheetFormCustomItem.builder`
/// 里的私有字段（留在文件下半部分）。
///
/// 每个 form 型 Sheet 都与 `showEditProfileSheet` 逐行同构：new 一个
/// FormSheetController → header 的保存按钮接 `controller.submit` →
/// 同一个实例传给 FormSheetContent → await 壳的 show。
///
/// 【两个业务处理器的分派，本轮的硬规则】
///   · 流动资金 / 其他资金账户 → SavingsAccountController；
///   · 信用卡                 → CreditCardAccountController；
///   · 查询 / 归档 / 删除     → AccountController（共享账本）。
/// 储蓄类与信用卡的表单**不共用提交逻辑**：还款有独立表单，绝不把
/// 转账按方向拆成「转入 / 转出」两个入口，共用同一个 Controller 接口与
/// `AccountKindPolicy` 校验策略；信用卡还款仍是独立表单。
/// ══════════════════════════════════════════════════════════════════

/// ⑤ 新增账户第一步：选类型（三个彩色图标格，点击即选）。
