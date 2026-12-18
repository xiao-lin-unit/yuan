import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/database/ledger/az_record.dart';
import 'package:yuan/database/ledger/az_schema.dart';
import 'package:yuan/components/icons/app_icons.dart';
import 'package:yuan/components/sheet/app_sheet_shell.dart';
import 'package:yuan/components/sheet/contents/category_sheet_content.dart';
import 'package:yuan/components/sheet/contents/confirm_sheet_content.dart';
import 'package:yuan/components/sheet/contents/form_sheet_content.dart';
import 'package:yuan/components/components.dart'
    show
        FormSheetDynamicContent,
        FormSheetDynamicController,
        SheetFormDynamicRow,
        SheetBreakdownPart,
        SheetBreakdownRow;
import 'package:yuan/components/sheet/parts/sheet_primitives.dart';
import 'package:yuan/components/sheet/sheet_form_items.dart';
import 'package:yuan/components/sheet/sheet_models.dart';
import 'package:yuan/service/account/account_controller.dart';
import 'package:yuan/service/ledger/az_type_policy.dart';
import 'package:yuan/service/ledger/az_asset_loan_service.dart';
import 'package:yuan/service/ledger/az_liability_service.dart';
import 'package:yuan/service/ledger/az_stock_trade_service.dart';
import 'package:yuan/service/ledger/az_controller.dart';
import 'package:yuan/utils/money_format.dart';
import 'package:yuan/screens/ledger/widgets/az_cards.dart';
import 'package:yuan/screens/ledger/widgets/az_editor_fields.dart';
part 'az_sheets/az_drafts.dart';
part 'az_sheets/az_type_sheet.dart';
part 'az_sheets/az_entry_sheet.dart';
part 'az_sheets/az_stock_buy_sheet.dart';
part 'az_sheets/az_stock_sell_sheet.dart';
part 'az_sheets/az_stock_price_sheet.dart';
part 'az_sheets/az_stock_dividend_sheet.dart';
part 'az_sheets/az_fund_sheets.dart';
part 'az_sheets/az_other_invest_buy_sheet.dart';
part 'az_sheets/az_other_invest_sell_sheet.dart';
part 'az_sheets/az_physical_buy_sheet.dart';
part 'az_sheets/az_physical_sell_sheet.dart';
part 'az_sheets/az_physical_rent_sheet.dart';
part 'az_sheets/az_loan_sheets.dart';
part 'az_sheets/az_loan_current_repay_sheet.dart';
part 'az_sheets/az_installment_current_repay_sheet.dart';
part 'az_sheets/az_loan_prepay_sheet.dart';
part 'az_sheets/az_installment_prepay_sheet.dart';
part 'az_sheets/az_withdraw_sheet.dart';
part 'az_sheets/az_policy_form.dart';
part 'az_sheets/az_delete_sheet.dart';

// ── 页面私有文案（样式一律走全局层）─────────────────────────────
const String _kDeleteDesc = '删除后进入回收站，主表与次表记录都会保留，只是不再显示。';

/// 「本次是否从绑定账户扣款」是**动作开关**，不是数据库列，所以单独一个 key，
/// 不进 AzFieldSpec、也不出现在 _collectPolicy 的写库 Map 里。
const String _kDebitKey = '_debitFromAccount';

/// 再次买入弹层用短文案：这一动作本身不是「新增一只股票」。
const String _kStockBuyAgainTip =
    '关＝只补登一条历史买入批次，不从账户扣款；'
    '开＝本次买入从扣款账户出账，成本价按加权平均重算。';

/// 一次新增 / 编辑提交上来的字段值。
/// 【所属模块】screens/ledger · 新增表单
/// 【实现功能】承载动态表单填出的主表字段与次表字段，交给 AzWriteController 写库。
/// 【使用限制】不可变；键必须来自 AzTypePolicy.fields；金额一律 String；百分数写小数；日期列已转成毫秒整数。
/// 【入参与结果】构造收 mainValues / subValues；消费方只读字段。
/// 【异常与调用方处理】不抛异常；空 Map 表示没有可编辑字段，调用方按「只建主表」处理。
