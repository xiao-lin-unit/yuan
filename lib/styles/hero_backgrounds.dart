/// 【所属模块】styles · Hero 卡片背景图配置
/// 【实现功能】把「哪张 Hero 卡用哪张图」集中到这一张表；账户页、资债页、三个详情页各自独立，改一行即可换图，不用碰页面代码。
/// 【使用限制】值必须是 `assets/images/` 下**真实存在且已在 pubspec 声明**的文件路径；填 `null` 表示该 Hero 不用图片（保持原中性卡面，不改变任何观感）。新增 key 时页面要显式调用 [of]。
/// 【入参与结果】`HeroBackgrounds.of(heroKey)` 返回 `String?`；`null` 时 `AppSceneryFrame` 直接返回子组件。`available` 仅作速查清单，不参与运行时判定。
/// 【异常与调用方处理】不抛异常；路径写错 / 图片解码失败由 `AppSceneryFrame` 的 `errorBuilder` 回退到深色渐变底，调用方无需 try/catch。
///
/// ┌──────────────────────────────────────────────────────────────┐
/// │ 想换图？只改下面 [byHero] 的值，保存后 `flutter run` 即可。      │
/// │ 例如把账户页换成热气球：                                       │
/// │   'accounts': 'assets/images/热气球.jfif',                    │
/// │ 想让某张卡不要图片：                                          │
/// │   'assetDetail': null,                                       │
/// └──────────────────────────────────────────────────────────────┘
abstract final class HeroBackgrounds {
  const HeroBackgrounds._();

  /// 资源目录。`pubspec.yaml` 已整目录声明 `- assets/images/`，
  /// 所以往目录里加新图**不用改 pubspec**，只改 [byHero]。
  static const String assetDir = 'assets/images/';

  /// 仓库里已提供的 7 张风景图（按体积从小到大，方便挑）。
  /// 文件名含中文与 `.jfif` 后缀，照抄即可，不要改大小写。
  static const List<String> available = <String>[
    'assets/images/晴空雪山.jfif', // 391 KB
    'assets/images/雪山.jfif', // 466 KB
    'assets/images/热气球.jfif', // 654 KB
    'assets/images/峡谷.jfif', // 767 KB
    'assets/images/晴空峡谷.jfif', // 1.8 MB
    'assets/images/地貌.jfif', // 1.6 MB
    'assets/images/晴空湖泊.jfif', // 2.3 MB
  ];

  /// Hero 卡 → 背景图。key 与页面一一对应，互不干扰。
  ///
  /// - `entry`           记账页顶部主卡（月支出 / 月收入 / 本月结余）
  /// - `accounts`        账户页顶部主卡
  /// - `ledger`          资债页顶部主卡
  /// - `accountDetail`   账户详情页摘要卡（默认 null = 不用图）
  /// - `assetDetail`     资产详情页摘要卡（默认 null = 不用图）
  /// - `liabilityDetail` 负债详情页摘要卡（默认 null = 不用图）
  static const Map<String, String?> byHero = <String, String?>{
    'entry': 'assets/images/热气球.jfif',
    'accounts': 'assets/images/热气球.jfif',
    'ledger': 'assets/images/峡谷.jfif',
    'accountDetail': 'assets/images/雪山.jfif',
    'assetDetail': 'assets/images/晴空雪山.jfif',
    'liabilityDetail': 'assets/images/地貌.jfif',
  };

  /// 取某张 Hero 的背景图；未登记的 key 返回 `null`（不用图）。
  static String? of(String heroKey) => byHero[heroKey];
}
