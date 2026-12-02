# assets/images

本目录放 Hero 卡片背景图，`pubspec.yaml` 已声明 `- assets/images/`，
放入文件后执行 `flutter pub get` 即可生效，**不需要再改代码**。

## 必须提供的文件

| 文件名 | 用途 | 建议规格 |
|---|---|---|
| `hero_scenery.jpg` | 账户页 / 资债页顶部 Hero 卡背景 | JPG 或 PNG；横向 1600×900 以上；主体偏右或偏上，左侧/下方留出文字区；单文件 < 500 KB |

> 代码里读取的固定路径是 `assets/images/hero_scenery.jpg`
> （`lib/components/data/app_scenery.dart` 的 `AppScenery.heroAsset`）。

## 没放图会怎样

不会崩，也不会白屏。`AppSceneryFrame` 里 `Image.asset` 带 `errorBuilder`：
资源缺失 / 路径写错 / 解码失败时自动回退到深蓝灰渐变底，Hero 文字仍为固定白字。

## 想让账户页与资债页用不同图

放第二张（例如 `hero_scenery_ledger.jpg`），然后告诉 AI 在
`ledger_screen.dart` 的 `AppSceneryFrame` 上传
`asset: 'assets/images/hero_scenery_ledger.jpg'` 即可，组件已支持该参数。

## 可选：多色 / 品牌 SVG 图标

当前「固定彩色图标」用的是项目已有的 FontAwesome / Material 字体矢量图标
（`lib/screens/commons/icons/app_icons.dart`），本身已是矢量，靠
`lib/styles/app_fixed_colors.dart` 的写死色值上色，**不需要额外提供 svg**。

若需要「带白色卡扣的钱包」「微信 / 支付宝官方彩色 logo」这类多色图标：

1. 新建 `assets/icons/`，把 svg 放进去，命名 `ic_<语义>.svg`（全小写、下划线）；
2. 在 `pubspec.yaml` 的 `assets:` 下加一行 `- assets/icons/`；
3. 告诉 AI 是否允许新增 `flutter_svg` 依赖（当前 `pubspec.yaml` 没有）；
4. AI 会在 `AppIcons` 里加映射并把 `AppFixedColors` 的对应项改成图片渲染。

> 只放图片、不改依赖也可以：改用 PNG 位图（3 倍图 `xxx@3x.png`），
> 但放大时会糊，优先 svg。
