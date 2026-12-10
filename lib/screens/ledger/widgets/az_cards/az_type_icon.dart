part of '../az_cards.dart';
IconData azTypeIcon(AzTypeSpec spec) => switch (spec.code) {
      'A3' => AppIcons.salary,
      'A4' => AppIcons.investment,
      'A5' => AppIcons.investment,
      'A6' => AppIcons.category,
      'A7' => AppIcons.property,
      'A8' => AppIcons.car,
      'A9' => AppIcons.giftMoney,
      'A10' => AppIcons.category,
      'A11' => AppIcons.other,
      '贷款' => AppIcons.accountBank,
      '分期' => AppIcons.accountCreditCard,
      _ => AppIcons.other,
    };

/// 一条资产 / 负债的列表卡片：与账户页 [AccountCard] 同一外壳，
/// 统一走组件库 AppRowTile（中性图标底 + 固定彩色 + 发丝线卡面）。
/// 【所属模块】screens/ledger/widgets · 资债卡片
/// 【实现功能】显示类型固定彩色图标、名称、类型/备注、右侧金额与状态徽章，点击跳详情。
/// 【使用限制】纯展示，不写库；金额只用于展示；图标颜色不跟随主题。
/// 【入参与结果】构造收 row / spec / amount / index / onTap；build 返回 Widget。
/// 【异常与调用方处理】不抛异常；名称缺失显示「未命名」。