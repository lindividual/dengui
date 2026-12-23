# DengUI 品牌与 Logo

**A lamp that opens like a book.**
书页展开成一盏灯，灯亮成一个 D。

<p align="center">
  <img src="showcase/brand-overview.png" width="900" alt="DengUI 品牌总览：D 形折叠书灯、日/夜标记与字标">
</p>

这是一套从真实模型生长出来的标识系统：先做一只字母 **D** 形状的折叠书灯，选择 **150°** 的展开角，再把“书灯打开”的瞬间提炼成标记。墨色/胡桃木封面是 D 的竖画，六张暖色纸页从装订处扇形展开，撑起 D 的圆腹，琥珀色灯光从书脊内侧透出。

* **4 个交付面**：标记与图标 · 字标与 lockup · 品牌规范 · Blender 3D 模型与选角研究
* **完整规范**：[brand sheet](wordmark/brand-sheet.png)（2160 × 14141）· [品牌总览](showcase/brand-overview.png)（3600 × 2240）· [选区研究](lamp/renders/angle-study-sheet.png)
* **3D 源文件**：[lamp/README.md](lamp/README.md) · [lamp.blend](lamp/lamp.blend) · [lamp-ink.blend](lamp/lamp-ink.blend) · [lamp.glb](lamp/lamp.glb) · [lamp-ink.glb](lamp/lamp-ink.glb)
* **已接入**：[README](../README.md) 顶部的日/夜字标、[website](../website/public/) 的 header/footer 与 favicon

---

## 1 · 标记

**D-shaped folding book lamp.** 一只被打开到 150° 的 D 形折叠书灯：

| 结构 | 在标记里的角色 |
| --- | --- |
| 硬质 D 形封面 | 完整 D 外轮廓；左侧书脊 + 右侧半圆碗 |
| 6 张纸页 | 从书脊内侧 150° 展开；每页 20.42°，页间 5.5° 墨色缝隙 |
| 15° 封面肩 | 上下各留 15°；对应 3D 模型的 150° 扇面与 15° 封面余量 |
| 琥珀书脊灯槽 | 中央半圆 + 竖缝；标记的“灯芯” |
| 黄铜铆钉与书脊高光 | 让书脊读作一本书的装订，而不是普通竖条 |

- **Day mark**（浅色背景）：[mark/dengui-mark.svg](mark/dengui-mark.svg)。墨色封面/书脊，暖纸页，透明底；viewBox 112 48 294 420，可见 D 为 266 × 392 单位。
- **Night mark**（深色背景）：[mark/dengui-mark-night.svg](mark/dengui-mark-night.svg)。同一个 D 轮廓反转为奶油色 D + 墨色页缝，黄铜/琥珀轴心；在夜底上像一页自己发光的书。
- **Glow**（仅 hero / 营销）：[mark/dengui-mark-glow.svg](mark/dengui-mark-glow.svg)。带琥珀光晕的加宽画板；不适合直接放进 header（同高度下会小约 12%）。
- **Favicon / 图标**：[mark/dengui-icon.svg](mark/dengui-icon.svg)、[mark/dengui-icon-square.svg](mark/dengui-icon-square.svg)。墨色圆角瓦片 + 奶油色 D；为 16–32 px 做了减法。3D 奶油色瓦片 app icon 见 [icon-cream-tile-ink-1024.png](lamp/renders/icon-cream-tile-ink-1024.png)。
- **矢量构造**：6 页 × 20.42° + 5 缝 × 5.5° = 150°；封面肩 = (180° − 150°)/2 = 15°；页根在书脊处相叠，页端圆角 18 单位。生成器：[mark/src/build_marks.py](mark/src/build_marks.py)。

**使用规则**

- 浅色只放 day mark，深色只放 night mark；两者不互换。day mark 在夜底会失去 D 的竖画，night mark 在奶油底上对比不足（交叉测试见 [QA 报告](explorations/QA-final/QA-report.md)）。
- 留白 ≥ 0.5× 标记高度（绝对下限 0.25×）；不要挤压书脊和灯槽。
- 最小尺寸：独立标记 20 px；完整横向 lockup 120 px 宽；stacked 96 px 宽；纯字标 88 px 宽。16 px 用图标。
- 不要改颜色、加描边、旋转、镜像、加投影或把 header 标记套进圆角瓦片。不要把旧蓝/金标记再当作 DengUI 主标。
- 标记为静态；不要做闪烁或循环动画。

---

## 2 · 字标与 lockup

**Primary: 小写 dengui** — 保留仓库、站点 header、标题与 README 现有的大小写习惯。字标用 **Iowan Old Style Bold** 的轮廓路径（无 text 元素、无字体依赖），唯一颜色点是本身自带的菱形 i 点，重新染成蜂蜜琥珀。  
**Alternate: DengUI** — 同一衬线家族，UI 用 84% 大写高度、朱砂色；当文案必须写作 DengUI 时使用。完整备选文件见 [wordmark/README.md](wordmark/README.md)。

| Lockup | Light | Dark | 用途 |
| --- | --- | --- | --- |
| Horizontal（推荐） | [lockup-horizontal-light.svg](wordmark/lockup/lockup-horizontal-light.svg) | [lockup-horizontal-dark.svg](wordmark/lockup/lockup-horizontal-dark.svg) | 网站 header / footer、README、文档 |
| Stacked | [lockup-stacked-light.svg](wordmark/lockup/lockup-stacked-light.svg) | [lockup-stacked-dark.svg](wordmark/lockup/lockup-stacked-dark.svg) | 方形/居中版式、卡片、封面 |
| Horizontal · DengUI | [lockup-horizontal-alt-light.svg](wordmark/lockup/lockup-horizontal-alt-light.svg) | [lockup-horizontal-alt-dark.svg](wordmark/lockup/lockup-horizontal-alt-dark.svg) | 需要 DengUI 拼写的备选 |
| Stacked · DengUI | [lockup-stacked-alt-light.svg](wordmark/lockup/lockup-stacked-alt-light.svg) | [lockup-stacked-alt-dark.svg](wordmark/lockup/lockup-stacked-alt-dark.svg) | 同上 |

- 横向 viewBox 279.16 × 76.43（宽高比 3.653）；stacked 276.80 × 224.87。标记含 4 单位抗锯齿留白；**可见标记高度 = 1.25× 字标大写高度**（stacked 为 1.60×），标记与字标间距 16 单位（0.25× 标记高度）。
- 目标尺寸：**header 38 px 高**（≤800 px 时 33 px，约 139 / 120.5 px 宽）、**footer 30 px**（约 109.6 px 宽）、**README 240 px 宽**（约 65.7 px 高；原来的 240 px 是纯标记，现在是完整 lockup）。
- 字标色：Ink #14263B / Cream #F6EAD5；tittle 蜂蜜 #B8741A / 琥珀 #F5C878。不要再加月牙、书签带或第二个字体。
- 文件均为 outline：跨平台一致、无字体许可问题；代价是不可选中文本，已有 alt/aria-label 补足。网站 header 使用 img 而非内联，避免多个 SVG 的渐变 ID 冲突。
- 细节（字距、测量、对比度、可访问性、字体栈备选）见 [wordmark/README.md](wordmark/README.md) 与 [tokens](wordmark/tokens/dengui.tokens.json)。

---

## 3 · 3D 源模型与 150° 的选择

模型用 **Blender 5.2.2 LTS / Cycles** 制作，是对参考照片的结构化再设计，而不是照片描摹：D 形硬封面提供字母结构，纸页提供折叠书灯的扇面与光。

- **几何**：D 形封面（碗半径 1.06 BU，直边书脊 0.27 BU 宽）；11 张宽纸页（不是花瓣尖，而是扁平、圆角外端、带细微波浪边）；黄铜转轴；隐藏的灯芯与暖光。1 BU = 11 cm，实物约 23.4 cm 高。
- **角度研究**：110 / 125 / 140 / **150** / 155 / 170°，见 [angle study](lamp/renders/angle-study-sheet.png)。
  - 110–125°：扇面像收拢的楔形，更像“D 框里的扇子”，还没打开成灯。
  - 140°：平衡，但比向量标记更紧。
  - **150°（选定）**：纸页填满约 92% 的碗，两侧各留 15° 封面肩——既能读成书，也能读成 D，并与向量标记的 15° 余量一致。
  - 155–170°：封面肩收窄，D 逐渐变成一颗圆扇，丢失书封面的重量。
- **材质**：Ink lacquer（蓝黑漆面，匹配矢量标记）与 Walnut（胡桃木，回应参考照片）。[lamp-ink.blend](lamp/lamp-ink.blend) 为主，[lamp.blend](lamp/lamp.blend) 为胡桃木版。
- **交付**：透明/浅底/深底 2048 渲染、3/4 hero、3D 奶油瓦片 / 墨色瓦片 app icon、38 px 检查表、0°→150°→0° 的打开循环 [open-sequence.gif](lamp/renders/open-sequence.gif)（[帧序列](showcase/open-sequence-strip.png)）、可再生成的脚本。详见 [lamp/README.md](lamp/README.md)。

<p align="center">
  <img src="lamp/renders/logo-ink-light-2048.png" width="380" alt="DengUI 折叠书灯 3D 浅色渲染">
  <img src="lamp/renders/logo-ink-dark-2048.png" width="380" alt="DengUI 折叠书灯 3D 深色渲染">
</p>

> 2D 标记不是 3D 的照片描摹：3D 有 11 张纸页，标记简化为 6 张更宽的纸页，以便在 38 px 仍能读出 D 与折扇。两者共享同一条 150° 扇面、15° 封面肩与墨色封面。

---

## 4 · 颜色

核心色板（完整 token 与对比度见 [wordmark/tokens/dengui.tokens.json](wordmark/tokens/dengui.tokens.json) 和 [brand sheet](wordmark/brand-sheet.png)）：

| Token | 色值 | 用途 |
| --- | --- | --- |
| Ink | #14263B | 字标、封面/书脊、浅色正文 |
| Night | #0B111A | 深色背景 |
| Paper / Wash | #FAF9F6 / #FBF7EF | 页面、hero 暖底 |
| Cream | #F6EAD5 | 深色字标、夜标记的 D |
| Amber | #FFB23E（标记内）/ #F5C878（token） | 灯芯、光晕、深色 tittle |
| Honey | #B8741A | 浅色字标菱形 tittle、图形强调 |
| Vermilion | #C8421C | UI 强调、链接、DengUI 备选的 UI |
| Walnut | #7C441F | 3D 胡桃木封面、社论/木色 |
| 3D 纸色 | 由暖白到 #FFD27A 的径向渐变 | 扇页从灯槽到页端的光 |

琥珀/蜂蜜只做光和点缀；大面积内容仍是纸、墨与夜。UI 仍沿用站点现有的 sans 与暖色山水画，不把衬线扩大到正文/按钮。

---

## 5 · 已接入的位置

- **README**：顶部 logo 继续用 picture 根据 prefers-color-scheme 切换 [docs/assets/dengui-logo-light.svg](../docs/assets/dengui-logo-light.svg) / [dark](../docs/assets/dengui-logo-dark.svg)；宽度 240 px。旧的 [docs/assets/dengui-logo.svg](../docs/assets/dengui-logo.svg) 现为独立 day mark；另有 [mark-night](../docs/assets/dengui-mark-night.svg)、[icon](../docs/assets/dengui-icon.svg)、[app icon](../docs/assets/dengui-app-icon.png)。
- **网站 header / footer**：[website/public/app.js](../website/public/app.js) 用 img.brand-lockup 替换原来的图标 + 系统字体文字；appearance 订阅在切换主题时同步替换为 dengui-lockup-light.svg / dengui-lockup-dark.svg。[style.css](../website/public/style.css) 设置 38 px / ≤800 px 33 px / footer 30 px，宽自动。
- **Favicon**：[website/public/index.html](../website/public/index.html) 指向 [dengui-icon.svg](../website/public/dengui-icon.svg)、32/16 px PNG 与 apple-touch-icon。[logo.svg](../website/public/logo.svg) 保留为独立 day mark 兼容路径。
- **实机截图**：[浅色 1440](showcase/site-light-1440.png) · [深色 1440](showcase/site-dark-1440.png) · [移动 390](showcase/site-mobile-390.png)。品牌规范中的静态 header 模拟见 [header mockups](wordmark/mockup/header-compare.png)。
- **验证**：cd website && npm run build 成功；CHROMIUM=… npm test 通过（Theme / drafts / examples / navigation / zoom / pan / events / compiler / mobile layout）。测试服务器补上了对 .mjs 与带多点文件名（如生成协议文件）的静态服务支持。

---

## 6 · 文件地图

~~~
branding/
├── README.md                      本文件（中文总览）
├── showcase/                      品牌总览图、实机截图、打开动画帧、可再渲染的 overview.html
├── mark/                          最终标记 / 图标 / 生成脚本
│   ├── dengui-mark.svg            day mark（light）
│   ├── dengui-mark-night.svg      night mark（dark）
│   ├── dengui-mark-glow.svg       glow / hero
│   ├── dengui-icon.svg            圆角瓦片 favicon
│   ├── dengui-icon-square.svg     方形 app icon
│   └── src/build_marks.py
├── wordmark/                      字标、lockup、品牌系统
│   ├── README.md                  完整规范与重建说明
│   ├── brand-sheet.png/.html      2160 × 14141 品牌长图
│   ├── lockup/                    horizontal / stacked × primary / alt × light / dark
│   ├── wordmark/                  轮廓字标（lower / mixed × light / dark / solid）
│   ├── icons/                     favicon 16–256 PNG、app icon 1024/512、apple-touch、avatar
│   ├── tokens/                    dengui.tokens.json / .css
│   ├── mockup/                    真实站点头部与 README 模拟
│   └── src/                       可复现的构建脚本
├── lamp/                          3D 模型、渲染与选角研究
│   ├── README.md                  几何、材质、灯光、角度、文件清单
│   ├── lamp.blend / lamp-ink.blend  150° 状态（胡桃木 / 墨漆）
│   ├── lamp.glb / lamp-ink.glb
│   └── renders/                   角度研究、浅/深/透明 2048、hero、图标瓦片、open-sequence.gif
├── explorations/                  2D 方向探索与最终 QA
│   ├── README.md                  各构造方向的结论
│   └── QA-final/                  QA 报告与 16–512 px 验证表
~~~

**重建**

- 标记：python3 branding/mark/src/build_marks.py
- 字标 / lockup / 品牌长图：见 [wordmark/README.md](wordmark/README.md)（需要 macOS 字体、Chrome、Pillow 与临时 fontTools）。
- 站点：cd website && npm ci && npm run build；验证：CHROMIUM="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" npm test。
- 3D：见 [lamp/README.md](lamp/README.md)（Blender 5.2 + 脚本；scripts/export_assets.py、scripts/render_final.py、scripts/compose.py）。

**过程记录**

- 2D 探索与结论：[explorations/README.md](explorations/README.md)
- 最终标记 QA（16–512 px、夜/日、交叉底色）：[explorations/QA-final/QA-report.md](explorations/QA-final/QA-report.md)、[qa-contact-sheet.png](explorations/QA-final/qa-contact-sheet.png)
- 字标研究（衬线、大小写、tittle、间距）：[wordmark/README.md](wordmark/README.md) 与 wordmark/analysis/

**设计选择**：用户口头写作 “DengUI”，而仓库 header、title、README、footer 一直是小写 “dengui”。主标识保留小写以保持一致性；完整的 “DengUI” 备选也已交付，等到产品文案统一后再切换即可。

— 2026-12-23
