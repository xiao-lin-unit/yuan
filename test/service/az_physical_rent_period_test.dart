import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../support/az_flows.dart';

/// A7「登记出租」不排期：用户实际收到多久租金就填一段起止日，期间文本
/// 由软件算出写进 `az_asset_trade_record.period`；不按月生成 pending、
/// 不处理中途退租与改租金。
void main() {
  late AzFlows f;
  late int account;
  setUp(() async {
    f = await AzFlows.create();
    account = await f.liquidAccount(balance: '10000');
  });
  tearDown(() async => f.dispose());

  Future<Map<String, Object?>> rentRecord(int assetId) async =>
      (await f.db.query('az_asset_trade_record',
          where: 'asset_id = ?', whereArgs: <Object?>[assetId])).single;

  test('登记出租写 period、到账日与到账账户，不动估值', () async {
    final int id = await f.createProperty();
    final DateTime paidAt = DateTime(2026, 12, 18);
    await f.physical.record(
      assetId: id,
      kind: 'rent',
      amount: 9000,
      accountId: account,
      occurredAt: paidAt,
      period: '2026-12-01 ~ 2027-02-28（共 90 天）',
      note: '一季度房租',
    );

    final Map<String, Object?> r = await rentRecord(id);
    expect(r['kind'], 'rent');
    expect(r['period'], '2026-12-01 ~ 2027-02-28（共 90 天）');
    expect(r['occurred_at'], paidAt.millisecondsSinceEpoch);
    expect(r['account_id'], account);
    expect(r['note'], '一季度房租');
    expect(double.parse(r['amount'].toString()), 9000);
    expect(await f.balanceOf(account), '19000.00');
    expect(double.parse((await f.assetRow(id))['total_gain'].toString()), 9000);
    expect(double.parse(
            (await f.subRow('az_asset_property', assetId: id))['current_value']
                .toString()),
        2500000);
    // 不生成任何按月待到账记录（弃用的专用表保持空）。
    expect(await f.countRows('az_asset_property_rent_record'), 0);
  });

  test('同一资产可多次登记不同期间，互不覆盖、不排期', () async {
    final int id = await f.createProperty();
    await f.physical.record(
      assetId: id,
      kind: 'rent',
      amount: 3000,
      accountId: account,
      period: '2026-12-01 ~ 2026-12-31（共 31 天）',
    );
    await f.physical.record(
      assetId: id,
      kind: 'rent',
      amount: 2000,
      accountId: account,
      period: '2027-01-01 ~ 2027-01-20（共 20 天）',
    );
    final List<Map<String, Object?>> rows = await f.db.query(
      'az_asset_trade_record',
      where: 'asset_id = ?',
      whereArgs: <Object?>[id],
      orderBy: 'occurred_at ASC, id ASC',
    );
    expect(rows.length, 2);
    expect(rows[0]['period'], '2026-12-01 ~ 2026-12-31（共 31 天）');
    expect(rows[1]['period'], '2027-01-01 ~ 2027-01-20（共 20 天）');
    expect(double.parse((await f.assetRow(id))['total_gain'].toString()), 5000);
  });

  test('非出租动作传 period 也不写列', () async {
    final int id = await f.createProperty();
    await f.physical.record(
      assetId: id,
      kind: 'sell',
      amount: 2500000,
      accountId: account,
      period: '不应写入',
    );
    expect((await rentRecord(id))['period'], isNull);
  });

  group('静态契约', () {
    String rd(String p) => File(p).readAsStringSync();

    test('弹层收起止日、期间文本由同一真源算', () {
      final String sheet =
          rd('lib/screens/ledger/az_sheets/az_physical_rent_sheet.dart');
      expect(sheet.contains('physicalStartDate'), isTrue);
      expect(sheet.contains('physicalEndDate'), isTrue);
      expect(sheet.contains('physicalDate'), isTrue);
      expect(sheet.contains('rentPeriodText(start, end)'), isTrue);
      expect(sheet.contains('String rentPeriodText('), isTrue);
      expect(sheet.contains('共 \$days 天'), isTrue);
      expect(sheet.contains('不自动排期、不处理中途退租'), isTrue);
      expect(sheet.contains('end < start'), isTrue);
      expect(sheet.contains('SheetFormDynamicRow'), isTrue);
    });

    test('详情页把 period 交给唯一服务、历史区读出来', () {
      final String detail = rd('lib/screens/ledger/asset_detail_screen.dart');
      expect(detail.contains('period: draft.period'), isTrue);
      final String sections = rd(
          'lib/screens/ledger/asset_detail/az_physical_trade_sections.dart');
      expect(sections.contains("r.text('period')"), isTrue);
      expect(sections.contains('if (period.isNotEmpty) period'), isTrue);
      final String svc = rd('lib/service/ledger/az_physical_trade_service.dart');
      expect(svc.contains("'period': kind == 'rent' ? period?.trim() : null"),
          isTrue);
    });

    test('文档口径同步', () {
      expect(rd('doc/资产表结构草案.md').contains('E33'), isTrue);
      expect(rd('doc/资产表结构草案.md').contains('登记出租'), isTrue);
    });
  });
}
