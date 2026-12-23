/// 【所属模块】components · 桶导出（对外唯一 import 入口）
/// 【实现功能】业务页面只写 `import 'package:yuan/components/components.dart';`，禁止深路径引用内部文件。
/// 【使用限制】新增组件必须在对应的族目录下加文件并在此增加一行 export；本文件不放任何实现代码。
/// 【入参与结果】无入参；导出 tokens / contracts / state / feedback / crosscutting / atoms / layout / form / fields / scaffold / overlay / data 全部公开符号。
/// 【异常与调用方处理】不抛异常；若页面同时 import 了 `package:yuan/styles/theme_tokens.dart` 与本桶导出，AppSpacing / AppRadius / AppMotion / AppLayout / AppTypography 等同名类会产生歧义，调用方需自行只选其一（见《组件库落地说明.md》）。
///
/// 注意：项目原有的 `lib/components.dart` 是 Services 装配点，与本目录无关。
library;

// tokens/
export 'package:yuan/components/tokens/app_elevation.dart';
export 'package:yuan/components/tokens/app_metrics.dart';
export 'package:yuan/components/tokens/app_palette.dart';
export 'package:yuan/components/tokens/app_spacing.dart';
export 'package:yuan/components/tokens/app_theme.dart';
export 'package:yuan/components/tokens/app_theme_variant.dart';
export 'package:yuan/components/tokens/app_tokens.dart';

// contracts/
export 'package:yuan/components/contracts/app_content_status.dart';
export 'package:yuan/components/contracts/app_control_base.dart';
export 'package:yuan/components/contracts/app_date_time.dart';
export 'package:yuan/components/contracts/app_disclosure.dart';
export 'package:yuan/components/contracts/app_option.dart';
export 'package:yuan/components/contracts/app_overlay.dart';

// state/
export 'package:yuan/components/state/app_config.dart';
export 'package:yuan/components/state/theme_provider.dart';

// feedback/
export 'package:yuan/components/feedback/app_empty.dart';
export 'package:yuan/components/feedback/app_feedback.dart';
export 'package:yuan/components/feedback/app_progress.dart';
export 'package:yuan/components/feedback/app_result.dart';
export 'package:yuan/components/feedback/app_skeleton.dart';

// crosscutting/
export 'package:yuan/components/crosscutting/app_error_boundary.dart';
export 'package:yuan/components/crosscutting/app_error_text.dart';
export 'package:yuan/components/crosscutting/app_l10n.dart';

// atoms/
export 'package:yuan/components/atoms/app_button.dart';
export 'package:yuan/components/atoms/app_card.dart';
export 'package:yuan/components/atoms/app_float_button.dart';
export 'package:yuan/components/atoms/app_icon.dart';
export 'package:yuan/components/atoms/app_image.dart';
export 'package:yuan/components/atoms/app_link.dart';
export 'package:yuan/components/atoms/app_typography.dart';

// layout/
export 'package:yuan/components/layout/app_container.dart';
export 'package:yuan/components/layout/app_divider.dart';
export 'package:yuan/components/layout/app_layout.dart';
export 'package:yuan/components/layout/app_space.dart';

// form/
export 'package:yuan/components/form/app_form.dart';
export 'package:yuan/components/form/field_config.dart';
export 'package:yuan/components/form/form_controller.dart';
export 'package:yuan/components/form/form_item.dart';
export 'package:yuan/components/form/validators.dart';

// fields/
export 'package:yuan/components/fields/app_date_picker.dart';
export 'package:yuan/components/fields/app_input.dart';
export 'package:yuan/components/fields/app_number.dart';
export 'package:yuan/components/fields/app_search_bar.dart';
export 'package:yuan/components/fields/app_select.dart';
export 'package:yuan/components/fields/app_switch.dart';
export 'package:yuan/components/fields/configs.dart';

// scaffold/
export 'package:yuan/components/scaffold/app_page_state.dart';
export 'package:yuan/components/scaffold/app_refresh_list.dart';
export 'package:yuan/components/scaffold/app_scaffold.dart';

// data/ —— 业务展示族（P0 补齐）
export 'package:yuan/components/data/app_scenery.dart';
export 'package:yuan/components/data/app_surface.dart';
export 'package:yuan/components/data/app_section_title.dart';
export 'package:yuan/components/data/app_page_header.dart';
export 'package:yuan/components/data/app_metric_card.dart';
export 'package:yuan/components/data/app_row_tile.dart';
export 'package:yuan/components/data/app_menu_group.dart';
export 'package:yuan/components/data/app_choice_tabs.dart';
export 'package:yuan/components/data/app_search_input.dart';
export 'package:yuan/components/data/app_filter_chip.dart';
export 'package:yuan/components/data/app_required_mark.dart';
export 'package:yuan/components/data/app_group_header.dart';
export 'package:yuan/components/data/app_note_card.dart';
export 'package:yuan/components/data/app_identity_card.dart';

// overlay/
export 'package:yuan/components/overlay/app_dialog.dart';
export 'package:yuan/components/overlay/app_loading_hud.dart';

// function/ —— 由旧 commons 层迁入（旧层已删除）
export 'package:yuan/components/function/app_detail_page.dart';
export 'package:yuan/components/function/app_floating_actions.dart';
export 'package:yuan/components/function/app_function_grid.dart';
export 'package:yuan/components/function/app_amount_keypad.dart';
export 'package:yuan/components/function/app_function_layout.dart';
export 'package:yuan/components/function/app_info_tip.dart';
export 'package:yuan/components/function/app_paginator.dart';

// home/ —— 由旧 commons 层迁入（旧层已删除）
export 'package:yuan/components/home/app_home_page.dart';

// icon/ —— 由旧 commons 层迁入（旧层已删除）
export 'package:yuan/components/icon/app_icon_badge.dart';

// icons/ —— 由旧 commons 层迁入（旧层已删除）
export 'package:yuan/components/icons/app_icons.dart';
export 'package:yuan/components/icons/fa_brands_icons.g.dart';
export 'package:yuan/components/icons/fa_regular_icons.g.dart';
export 'package:yuan/components/icons/fa_solid_icons.g.dart';

// image/ —— 由旧 commons 层迁入（旧层已删除）
export 'package:yuan/components/image/app_image.dart';
export 'package:yuan/components/image/image_picker_validator.dart';
export 'package:yuan/components/image/image_picker_widget.dart';

// scaffold/ —— 由旧 commons 层迁入（旧层已删除）
export 'package:yuan/components/scaffold/app_page_scaffold.dart';

// sheet/ —— 由旧 commons 层迁入（旧层已删除）
export 'package:yuan/components/sheet/app_sheet_shell.dart';
export 'package:yuan/components/sheet/contents/category_picker_sheet_content.dart';
export 'package:yuan/components/sheet/contents/category_sheet_content.dart';
export 'package:yuan/components/sheet/contents/confirm_sheet_content.dart';
export 'package:yuan/components/sheet/contents/form_sheet_content.dart';
export 'package:yuan/components/sheet/contents/form_sheet_dynamic_content.dart';
export 'package:yuan/components/sheet/contents/operation_sheet_content.dart';
export 'package:yuan/components/sheet/contents/overview_sheet_content.dart';
export 'package:yuan/components/sheet/contents/select_sheet_content.dart';
export 'package:yuan/components/sheet/parts/sheet_buttons.dart';
export 'package:yuan/components/sheet/parts/sheet_data_display.dart';
export 'package:yuan/components/sheet/parts/sheet_inputs.dart';
export 'package:yuan/components/sheet/parts/sheet_media.dart';
export 'package:yuan/components/sheet/parts/sheet_primitives.dart';
export 'package:yuan/components/sheet/parts/sheet_selectors.dart';
export 'package:yuan/components/sheet/sheet_form_items.dart';
export 'package:yuan/components/sheet/sheet_models.dart';

// state/ —— 由旧 commons 层迁入（旧层已删除）
export 'package:yuan/components/state/app_error_state.dart';
export 'package:yuan/components/state/app_state_frame.dart';
