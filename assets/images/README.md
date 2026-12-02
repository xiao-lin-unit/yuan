# assets/images — Hero 卡片背景图

> 目录名是 **`assets/images/`（复数）**，`pubspec.yaml` 已整目录声明
> `- assets/images/`。往里加新图**不用改 pubspec**，也不用 `flutter pub get`
> （只有首次声明目录时才需要）。

## 换图只改一个文件

打开 **`lib/styles/hero_backgrounds.dart`**，改 `byHero` 这张表：

```dart
static const Map<String, String?> byHero = <String, String?>{
  'accounts':        'assets/images/晴空雪山.jfif',  // 账户页顶部主卡
  'ledger':          'assets/images/峡谷.jfif',      // 资债页顶部主卡
  'accountDetail':   null,                          // 账户详情页摘要卡
  'assetDetail':     null,                          // 资产详情页摘要卡
  'liabilityDetail': null,                          // 负债详情页摘要卡
};
```

- 值 = 图片路径 → 该 Hero 显示风景图
- 值 = `null` → **不用图**，保持原中性卡面（观感零变化）
- 五张卡**互不干扰**，随便两两同图或各不相同都行

改完保存，`flutter run` 热重载即可看到，页面代码一行都不用动。

## 仓库里已有的 7 张图

| 文件 | 体积 | 备注 |
|---|---:|---|
| `晴空雪山.jfif` | 391 KB | 当前账户页默认 |
| `雪山.jfif` | 466 KB | |
| `热气球.jfif` | 654 KB | |
| `峡谷.jfif` | 767 KB | 当前资债页默认 |
| `地貌.jfif` | 1.6 MB | |
| `晴空峡谷.jfif` | 1.8 MB | |
| `晴空湖泊.jfif` | 2.3 MB | |

7 张合计约 8 MB，因为整目录声明，**全部会打进安装包**。正式发版前建议
只留实际用到的 2 张，或改成 `pubspec.yaml` 里逐文件声明。

## 两个兼容性提醒

1. **`.jfif` 后缀**：内容是标准 JPEG，Android / iOS / Windows / macOS 的
   Skia 解码器按文件头识别，能正常显示；但 **Flutter Web** 可能按扩展名
   给 MIME，导致图片加载不出来。若真机/Web 上是纯深色渐变（说明走了
   `errorBuilder` 回退），把文件后缀改成 `.jpg`，并同步改
   `hero_backgrounds.dart` 里对应那一行即可。
2. **中文文件名**：Flutter asset bundle 用 UTF-8，一般没问题；个别
   Windows / Gradle 组合可能编码异常。同样可改成 ASCII 名（如
   `hero_accounts.jpg`），改配置表一行即可。

## 图片没生效时会怎样

不会崩、不会白屏。`AppSceneryFrame` 的 `Image.asset` 带 `errorBuilder`：
路径写错 / 没声明 / 解码失败 → 回退深蓝灰渐变底，Hero 文字仍是固定白字，
并恒定叠一层自上而下渐深的 scrim 保证可读性。

## 可选：多色 / 品牌 SVG 图标

固定彩色图标用的是项目已有的 Material / FontAwesome 字体矢量图标，靠
`lib/styles/app_fixed_colors.dart` 的写死色值上色，**不需要 svg**。
只有要做「白色卡扣钱包」「微信/支付宝官方彩色 logo」这类多色图标时才需要：

1. 新建 `assets/icons/`，放 svg，命名 `ic_<语义>.svg`；
2. `pubspec.yaml` 的 `assets:` 下加 `- assets/icons/`；
3. 确认是否允许新增 `flutter_svg` 依赖（当前没有）；
4. 让 AI 在 `AppIcons` 加映射、把 `AppFixedColors` 对应项改成图片渲染。
