/// 【所属模块】components · 桶导出（对外唯一 import 入口）
/// 【实现功能】业务页面只写 `import 'package:yuan/components/components.dart';`，禁止深路径引用内部文件。
/// 【使用限制】新增组件必须在对应的族目录下加文件并在此增加一行 export；本文件不放任何实现代码。
/// 【入参与结果】无入参；导出 tokens / contracts / state / feedback / crosscutting / atoms / layout / form / fields / scaffold / overlay / data 全部公开符号。
/// 【异常与调用方处理】不抛异常；若页面同时 import 了 `package:yuan/styles/theme_tokens.dart` 与本桶导出，AppSpacing / AppRadius / AppMotion / AppLayout / AppTypography 等同名类会产生歧义，调用方需自行只选其一（见《组件库落地说明.md》）。
///
/// 注意：项目原有的 `lib/components.dart` 是 Services 装配点，与本目录无关。
library;

// tokens/
export 'tokens/app_elevation.dart';
export 'tokens/app_metrics.dart';
export 'tokens/app_palette.dart';
export 'tokens/app_spacing.dart';
export 'tokens/app_theme.dart';
export 'tokens/app_theme_variant.dart';
export 'tokens/app_tokens.dart';

// contracts/
export 'contracts/app_content_status.dart';
export 'contracts/app_control_base.dart';
export 'contracts/app_date_time.dart';
export 'contracts/app_disclosure.dart';
export 'contracts/app_option.dart';
export 'contracts/app_overlay.dart';

// state/
export 'state/app_config.dart';
export 'state/theme_provider.dart';

// feedback/
export 'feedback/app_empty.dart';
export 'feedback/app_feedback.dart';
export 'feedback/app_progress.dart';
export 'feedback/app_result.dart';
export 'feedback/app_skeleton.dart';

// crosscutting/
export 'crosscutting/app_error_boundary.dart';
export 'crosscutting/app_error_text.dart';
export 'crosscutting/app_l10n.dart';

// atoms/
export 'atoms/app_button.dart';
export 'atoms/app_card.dart';
export 'atoms/app_float_button.dart';
export 'atoms/app_icon.dart';
export 'atoms/app_image.dart';
export 'atoms/app_link.dart';
export 'atoms/app_typography.dart';

// layout/
export 'layout/app_container.dart';
export 'layout/app_divider.dart';
export 'layout/app_layout.dart';
export 'layout/app_space.dart';

// form/
export 'form/app_form.dart';
export 'form/field_config.dart';
export 'form/form_controller.dart';
export 'form/form_item.dart';
export 'form/validators.dart';

// fields/
export 'fields/app_date_picker.dart';
export 'fields/app_input.dart';
export 'fields/app_number.dart';
export 'fields/app_search_bar.dart';
export 'fields/app_select.dart';
export 'fields/app_switch.dart';
export 'fields/configs.dart';

// scaffold/
export 'scaffold/app_page_state.dart';
export 'scaffold/app_refresh_list.dart';
export 'scaffold/app_scaffold.dart';

// data/ —— 业务展示族（P0 补齐）
export 'data/app_scenery.dart';
export 'data/app_surface.dart';
export 'data/app_section_title.dart';
export 'data/app_page_header.dart';
export 'data/app_metric_card.dart';
export 'data/app_row_tile.dart';
export 'data/app_menu_group.dart';
export 'data/app_choice_tabs.dart';
export 'data/app_search_input.dart';
export 'data/app_filter_chip.dart';
export 'data/app_required_mark.dart';
export 'data/app_group_header.dart';
export 'data/app_note_card.dart';
export 'data/app_identity_card.dart';

// overlay/
export 'overlay/app_dialog.dart';
export 'overlay/app_loading_hud.dart';

// function/ —— 由旧 commons 层迁入（旧层已删除）
export 'function/app_detail_page.dart';
export 'function/app_floating_actions.dart';
export 'function/app_function_grid.dart';
export 'function/app_function_layout.dart';
export 'function/app_info_tip.dart';
export 'function/app_paginator.dart';

// home/ —— 由旧 commons 层迁入（旧层已删除）
export 'home/app_home_page.dart';

// icon/ —— 由旧 commons 层迁入（旧层已删除）
export 'icon/app_icon_badge.dart';

// icons/ —— 由旧 commons 层迁入（旧层已删除）
export 'icons/app_icons.dart';
export 'icons/fa_brands_icons.g.dart';
export 'icons/fa_regular_icons.g.dart';
export 'icons/fa_solid_icons.g.dart';

// image/ —— 由旧 commons 层迁入（旧层已删除）
export 'image/app_image.dart';
export 'image/image_picker_validator.dart';
export 'image/image_picker_widget.dart';

// scaffold/ —— 由旧 commons 层迁入（旧层已删除）
export 'scaffold/app_page_scaffold.dart';

// sheet/ —— 由旧 commons 层迁入（旧层已删除）
export 'sheet/app_sheet_shell.dart';
export 'sheet/contents/category_picker_sheet_content.dart';
export 'sheet/contents/category_sheet_content.dart';
export 'sheet/contents/confirm_sheet_content.dart';
export 'sheet/contents/form_sheet_content.dart';
export 'sheet/contents/operation_sheet_content.dart';
export 'sheet/contents/overview_sheet_content.dart';
export 'sheet/contents/select_sheet_content.dart';
export 'sheet/parts/sheet_buttons.dart';
export 'sheet/parts/sheet_data_display.dart';
export 'sheet/parts/sheet_inputs.dart';
export 'sheet/parts/sheet_media.dart';
export 'sheet/parts/sheet_primitives.dart';
export 'sheet/parts/sheet_selectors.dart';
export 'sheet/sheet_form_items.dart';
export 'sheet/sheet_models.dart';

// state/ —— 由旧 commons 层迁入（旧层已删除）
export 'state/app_error_state.dart';
export 'state/app_state_frame.dart';
