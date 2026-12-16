import 'package:flutter_test/flutter_test.dart';

import 'package:yuan/database/ledger/az_math.dart';
import 'package:yuan/database/ledger/az_record.dart';
import 'package:yuan/database/ledger/az_schema.dart';

/// 地基：资债统计口径（列表行 / 分组小计 / 首页合计 / 详情 Hero 共用一份公式）。
/// 纯内存只读，不读库、无副作用。
AzRecord _main(String table, int id, String code, [Map<String, Object?> extra = const <String, Object?>{}]) =>
    AzRecord(table, <String, Object?>{'id': id, code.startsWith('A') ? 'asset_class' : 'liability_type': code, ...extra});

AzRecord _sub(String table, int mainId, Map<String, Object?> fields) {
  final String fk = table.startsWith('az_asset') ? 'asset_id' : 'liability_id';
  return AzRecord(table, <String, Object?>{fk: mainId, ...fields});
}

AzData _data({
  List<AzRecord> assets = const <AzRecord>[],
  List<AzRecord> liabilities = const <AzRecord>[],
  Map<String, List<AzRecord>> rows = const <String, List<AzRecord>>{},
}) =>
    AzData(
      assets: assets,
      liabilities: liabilities,
      rowsByTable: rows,
      today: DateTime(2026, 12, 16),
    );

void main() {
  final AzTypeSpec specA3 = AzSchema.byCode('A3')!;
  final AzTypeSpec specA4 = AzSchema.byCode('A4')!;
  final AzTypeSpec specA5 = AzSchema.byCode('A5')!;
  final AzTypeSpec specA6 = AzSchema.byCode('A6')!;
  final AzTypeSpec specA7 = AzSchema.byCode('A7')!;
  final AzTypeSpec specA8 = AzSchema.byCode('A8')!;
  final AzTypeSpec specA9 = AzSchema.byCode('A9')!;
  final AzTypeSpec specA10 = AzSchema.byCode('A10')!;
  final AzTypeSpec specA11 = AzSchema.byCode('A11')!;

  group('资产当前值（AzMath.assetCurrentValueOf）', () {
    test('A3 借出 = 借出金额 − 已还本金', () {
      final AzData data = _data(
        assets: <AzRecord>[_main('az_assets', 1, 'A3')],
        rows: <String, List<AzRecord>>{
          'az_asset_loan': <AzRecord>[
            _sub('az_asset_loan', 1, <String, Object?>{
              'amount': '1000',
              'repaid_amount': '300',
            }),
          ],
        },
      );
      expect(AzMath.assetCurrentValueOf(data, data.assets.first, specA3), 700);
    });

    test('A3 全部还清后为 0，不为负', () {
      final AzData data = _data(
        assets: <AzRecord>[_main('az_assets', 1, 'A3')],
        rows: <String, List<AzRecord>>{
          'az_asset_loan': <AzRecord>[
            _sub('az_asset_loan', 1, <String, Object?>{
              'amount': '1000',
              'repaid_amount': '1200',
            }),
          ],
        },
      );
      expect(AzMath.assetCurrentValueOf(data, data.assets.first, specA3), 0);
    });

    test('A4 股票无实时价返回 null（不拿成本冒充市值）', () {
      final AzData data = _data(
        assets: <AzRecord>[_main('az_assets', 1, 'A4')],
        rows: <String, List<AzRecord>>{
          'az_asset_stock': <AzRecord>[
            _sub('az_asset_stock', 1, <String, Object?>{
              'total_quantity': '100',
              'total_cost': '500',
            }),
          ],
        },
      );
      expect(AzMath.assetCurrentValueOf(data, data.assets.first, specA4), isNull);
    });

    test('A4 有实时价 = 价格 × 份额', () {
      final AzData data = _data(
        assets: <AzRecord>[_main('az_assets', 1, 'A4')],
        rows: <String, List<AzRecord>>{
          'az_asset_stock': <AzRecord>[
            _sub('az_asset_stock', 1, <String, Object?>{
              'current_price': '10.5',
              'total_quantity': '200',
            }),
          ],
        },
      );
      expect(AzMath.assetCurrentValueOf(data, data.assets.first, specA4), 2100);
    });

    test('A5 基金 = 净值 × 份额；无净值返回 null', () {
      final List<AzRecord> subs = <AzRecord>[
        _sub('az_asset_fund', 1, <String, Object?>{
          'current_nav': '1.25',
          'quantity': '800',
        }),
      ];
      final AzData data = _data(
        assets: <AzRecord>[_main('az_assets', 1, 'A5')],
        rows: <String, List<AzRecord>>{'az_asset_fund': subs},
      );
      expect(AzMath.assetCurrentValueOf(data, data.assets.first, specA5), 1000);

      final AzData noNav = _data(
        assets: <AzRecord>[_main('az_assets', 1, 'A5')],
        rows: <String, List<AzRecord>>{
          'az_asset_fund': <AzRecord>[
            _sub('az_asset_fund', 1, <String, Object?>{
              'quantity': '800',
              'total_cost': '900',
            }),
          ],
        },
      );
      expect(
        AzMath.assetCurrentValueOf(noNav, noNav.assets.first, specA5),
        isNull,
      );
    });

    test('A6 其他投资 = 投入 + 已到账收益 − 卖出（pending 不计）', () {
      final AzData data = _data(
        assets: <AzRecord>[_main('az_assets', 1, 'A6')],
        rows: <String, List<AzRecord>>{
          'az_asset_other_invest': <AzRecord>[
            _sub('az_asset_other_invest', 1, <String, Object?>{
              'invest_amount': '1000',
            }),
          ],
          'az_asset_other_invest_record': <AzRecord>[
            AzRecord('az_asset_other_invest_record', <String, Object?>{
              'asset_id': 1,
              'kind': 'buy',
              'amount': '500',
            }),
            AzRecord('az_asset_other_invest_record', <String, Object?>{
              'asset_id': 1,
              'kind': 'income',
              'state': 'received',
              'amount': '100',
            }),
            AzRecord('az_asset_other_invest_record', <String, Object?>{
              'asset_id': 1,
              'kind': 'income',
              'state': 'pending',
              'amount': '999',
            }),
            AzRecord('az_asset_other_invest_record', <String, Object?>{
              'asset_id': 1,
              'kind': 'sell',
              'amount': '200',
            }),
            // 别的资产的记录不得串进来
            AzRecord('az_asset_other_invest_record', <String, Object?>{
              'asset_id': 2,
              'kind': 'buy',
              'amount': '8888',
            }),
          ],
        },
      );
      expect(AzMath.assetCurrentValueOf(data, data.assets.first, specA6), 1400);
    });

    test('A6 卖出多于投入时夹到 0', () {
      final AzData data = _data(
        assets: <AzRecord>[_main('az_assets', 1, 'A6')],
        rows: <String, List<AzRecord>>{
          'az_asset_other_invest': <AzRecord>[
            _sub('az_asset_other_invest', 1, <String, Object?>{
              'invest_amount': '100',
            }),
          ],
          'az_asset_other_invest_record': <AzRecord>[
            AzRecord('az_asset_other_invest_record', <String, Object?>{
              'asset_id': 1,
              'kind': 'sell',
              'amount': '500',
            }),
          ],
        },
      );
      expect(AzMath.assetCurrentValueOf(data, data.assets.first, specA6), 0);
    });

    test('A7 房产：当前估值优先，未填回落 购入价 + 装修', () {
      final List<AzRecord> withValue = <AzRecord>[
        _sub('az_asset_property', 1, <String, Object?>{
          'current_value': '3000000',
          'purchase_amount': '2000000',
          'renovation_amount': '300000',
        }),
      ];
      final AzData data = _data(
        assets: <AzRecord>[_main('az_assets', 1, 'A7')],
        rows: <String, List<AzRecord>>{'az_asset_property': withValue},
      );
      expect(
        AzMath.assetCurrentValueOf(data, data.assets.first, specA7),
        3000000,
      );

      final AzData fallback = _data(
        assets: <AzRecord>[_main('az_assets', 1, 'A7')],
        rows: <String, List<AzRecord>>{
          'az_asset_property': <AzRecord>[
            _sub('az_asset_property', 1, <String, Object?>{
              'purchase_amount': '2000000',
              'renovation_amount': '300000',
            }),
          ],
        },
      );
      expect(
        AzMath.assetCurrentValueOf(fallback, fallback.assets.first, specA7),
        2300000,
      );
    });

    test('A8 车辆：当前估值优先，未填回落购入价', () {
      final AzData data = _data(
        assets: <AzRecord>[_main('az_assets', 1, 'A8')],
        rows: <String, List<AzRecord>>{
          'az_asset_vehicle': <AzRecord>[
            _sub('az_asset_vehicle', 1, <String, Object?>{
              'purchase_amount': '150000',
            }),
          ],
        },
      );
      expect(
        AzMath.assetCurrentValueOf(data, data.assets.first, specA8),
        150000,
      );
    });

    test('A9 贵重物：数量 × 单价优先，未填回落总成本', () {
      final AzData byUnit = _data(
        assets: <AzRecord>[_main('az_assets', 1, 'A9')],
        rows: <String, List<AzRecord>>{
          'az_asset_valuable': <AzRecord>[
            _sub('az_asset_valuable', 1, <String, Object?>{
              'current_quantity': '2',
              'current_unit_price': '8000',
              'total_cost': '17000',
            }),
          ],
        },
      );
      expect(
        AzMath.assetCurrentValueOf(byUnit, byUnit.assets.first, specA9),
        16000,
      );

      final AzData byCost = _data(
        assets: <AzRecord>[_main('az_assets', 1, 'A9')],
        rows: <String, List<AzRecord>>{
          'az_asset_valuable': <AzRecord>[
            _sub('az_asset_valuable', 1, <String, Object?>{
              'total_cost': '17000',
            }),
          ],
        },
      );
      expect(
        AzMath.assetCurrentValueOf(byCost, byCost.assets.first, specA9),
        17000,
      );
    });

    test('A10 / A11 估值优先，回落投入 / 成本', () {
      final AzData a10 = _data(
        assets: <AzRecord>[_main('az_assets', 1, 'A10')],
        rows: <String, List<AzRecord>>{
          'az_asset_business': <AzRecord>[
            _sub('az_asset_business', 1, <String, Object?>{
              'invest_amount': '50000',
            }),
          ],
        },
      );
      expect(AzMath.assetCurrentValueOf(a10, a10.assets.first, specA10), 50000);

      final AzData a11 = _data(
        assets: <AzRecord>[_main('az_assets', 1, 'A11')],
        rows: <String, List<AzRecord>>{
          'az_asset_misc': <AzRecord>[
            _sub('az_asset_misc', 1, <String, Object?>{
              'cost': '1200',
            }),
          ],
        },
      );
      expect(AzMath.assetCurrentValueOf(a11, a11.assets.first, specA11), 1200);
    });

    test('次表缺失时回落主表候选列', () {
      final AzData data = _data(
        assets: <AzRecord>[
          _main('az_assets', 1, 'A11', <String, Object?>{'amount': '600'}),
        ],
      );
      expect(AzMath.assetCurrentValueOf(data, data.assets.first, specA11), 600);
    });
  });

  group('分组统计与合计（AzMath.groupStats / assetsTotal）', () {
    test('按类型组三级结构聚合，空组也要返回', () {
      final AzData data = _data(
        assets: <AzRecord>[
          _main('az_assets', 1, 'A3'),
          _main('az_assets', 2, 'A4'),
          _main('az_assets', 3, 'A7'),
        ],
        rows: <String, List<AzRecord>>{
          'az_asset_loan': <AzRecord>[
            _sub('az_asset_loan', 1, <String, Object?>{
              'amount': '1000',
              'repaid_amount': '400',
            }),
          ],
          'az_asset_stock': <AzRecord>[
            _sub('az_asset_stock', 2, <String, Object?>{
              'current_price': '10',
              'total_quantity': '50',
            }),
          ],
          'az_asset_property': <AzRecord>[
            _sub('az_asset_property', 3, <String, Object?>{
              'current_value': '100000',
            }),
          ],
        },
      );

      final List<AzGroupStat> groups = AzMath.groupStats(data, 'asset');
      expect(
        groups.map((AzGroupStat g) => g.groupKey).toList(),
        <String>['lend', 'invest', 'real', 'business'],
      );
      expect(groups[0].entryCount, 1);
      expect(groups[0].total, 600);
      expect(groups[1].entryCount, 1);
      expect(groups[1].total, 500);
      expect(groups[1].typeBlocks.first.rows.length, 1);
      expect(groups[2].total, 100000);
      expect(groups[3].entryCount, 0);
      expect(groups[3].total, 0);

      expect(AzMath.assetsTotal(data), 101100);
    });

    test('股票无实时价时按 0 计入合计，但行仍然展示', () {
      final AzData data = _data(
        assets: <AzRecord>[_main('az_assets', 1, 'A4')],
        rows: <String, List<AzRecord>>{
          'az_asset_stock': <AzRecord>[
            _sub('az_asset_stock', 1, <String, Object?>{
              'total_quantity': '100',
            }),
          ],
        },
      );
      final List<AzGroupStat> groups = AzMath.groupStats(data, 'asset');
      expect(groups[1].entryCount, 1);
      expect(groups[1].total, 0);
      expect(AzMath.assetsTotal(data), 0);
    });

    test('未知类型编码的行被跳过，不渲染成未知块', () {
      final AzData data = _data(
        assets: <AzRecord>[_main('az_assets', 1, 'A99')],
      );
      final List<AzGroupStat> groups = AzMath.groupStats(data, 'asset');
      expect(groups.fold<int>(0, (int p, AzGroupStat g) => p + g.entryCount), 0);
    });

    test('负债合计只算剩余待还本金，挂卡分期不双计', () {
      final AzData data = _data(
        liabilities: <AzRecord>[
          _main('az_liabilities', 1, '贷款'),
          _main('az_liabilities', 2, '分期'),
          _main('az_liabilities', 3, '分期'),
        ],
        rows: <String, List<AzRecord>>{
          'az_liability_loan': <AzRecord>[
            _sub('az_liability_loan', 1, <String, Object?>{
              'remaining_principal': '80000',
            }),
          ],
          'az_liability_installment': <AzRecord>[
            _sub('az_liability_installment', 2, <String, Object?>{
              'remaining_principal': '1200',
            }),
            _sub('az_liability_installment', 3, <String, Object?>{
              'remaining_principal': '5000',
              'mount_creditcard_id': 9,
            }),
          ],
        },
      );
      expect(AzMath.liabilitiesTotal(data), 81200);
    });

    test('净资产 = 资产合计 − 负债合计，可为负', () {
      final AzData data = _data(
        assets: <AzRecord>[_main('az_assets', 1, 'A11')],
        liabilities: <AzRecord>[_main('az_liabilities', 1, '贷款')],
        rows: <String, List<AzRecord>>{
          'az_asset_misc': <AzRecord>[
            _sub('az_asset_misc', 1, <String, Object?>{'cost': '1000'}),
          ],
          'az_liability_loan': <AzRecord>[
            _sub('az_liability_loan', 1, <String, Object?>{
              'remaining_principal': '4000',
            }),
          ],
        },
      );
      expect(AzMath.netWorth(data), -3000);
    });

    test('空快照：全部为 0，不抛异常', () {
      final AzData empty = AzData.empty(DateTime(2026, 12, 16));
      expect(AzMath.assetsTotal(empty), 0);
      expect(AzMath.liabilitiesTotal(empty), 0);
      expect(AzMath.netWorth(empty), 0);
      expect(AzMath.groupStats(empty, 'asset').length, 4);
      expect(AzMath.groupStats(empty, 'liability').length, 2);
    });
  });

  group('A6 可卖出额度（AzMath.otherInvestSellableOf）', () {
    test('把已到期未确认收益也算进去，与市值口径只差 pending', () {
      final List<AzRecord> subs = <AzRecord>[
        _sub('az_asset_other_invest', 1, <String, Object?>{
          'invest_amount': '1000',
        }),
      ];
      final AzData data = _data(
        assets: <AzRecord>[_main('az_assets', 1, 'A6')],
        rows: <String, List<AzRecord>>{
          'az_asset_other_invest': subs,
          'az_asset_other_invest_record': <AzRecord>[
            AzRecord('az_asset_other_invest_record', <String, Object?>{
              'asset_id': 1,
              'kind': 'income',
              'state': 'pending',
              'amount': '30',
            }),
          ],
        },
      );
      expect(AzMath.otherInvestValueOf(data, 1, subs.first), 1000);
      expect(AzMath.otherInvestSellableOf(data, 1, subs.first), 1030);
    });
  });
}
