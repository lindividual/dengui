import SwiftUI
import UIKit

/// 品牌 token —— **只有颜色与字体**。
///
/// 分工（`README.md`「原生优先」）：**控件能原生就原生**，系统负责结构、尺寸、
/// 间距、交互反馈、无障碍；我们只拥有「品牌长什么样」这一层——颜色与字体。
/// 所以这里没有 spacing / radius / control-height：那些由系统控件自带，
/// 自己定一套只会让本端和「iOS 上其他 App」不一样（熟悉感是免费的，别丢）。
///
/// 颜色的真源是 `App/web/src/styles/tokens.css`（判据见 `App/web/DESIGN_SYSTEM.md` §4）。
/// 两处有意不抄 web 的 hex：
/// - **中性色与文字色用系统语义色**（`label` / `secondaryLabel` / `separator`…）：深浅两套、
///   「增加对比度」、提高透明度等无障碍开关由系统负责，手抄的 hex 在浅色下会偏。
/// - **衬底色用系统填充与材质**（`systemGroupedBackground` / `.bar` / 玻璃），
///   它们会自动跟着系统外观走。
/// 品牌绿、强调蓝、logo 两色照抄——它们是品牌资产，必须逐位一致。
enum Tokens {
  // MARK: - 品牌色

  enum Brand {
    /// Logo 主体：浅色底深绿、深色底亮绿（web 同款镜像）。
    static let logoPrimary = Color(light: 0x30714A, dark: 0x78E5A4)
    /// 标记内腔（两道拱）。
    static let logoAccent = Color(light: 0x78E5A4, dark: 0x30714A)
    /// 词标（"adolumo"）与标记主体两者同色。web 单有一档 `--logo-text`，
    /// 值现在与 `--logo-primary` 相同——分行列是为了跟住 web 的 token：
    /// 哪天那边把词标单独调一档，这里要跟着变。
    static let logoText = Color(light: 0x30714A, dark: 0x78E5A4)
    /// 「小伙伴」这类标记色。
    static let marker = Color(light: 0x30714A, dark: 0x78E5A4)

    /// 首页三个入口格的**目的地色**（开放空间 / 街区 / 小伙伴）。
    ///
    /// **为什么不取 `Accent.primary`**：这三个颜色是「去哪儿」的身份 —— 开放空间是海蓝、
    /// 街区是灯橙、小伙伴是伙伴紫；它们不表示「这里点得动」，整机表示可交互的只有 `Accent`
    /// 一个。三条路因此一眼分得开，而「点得动」仍由 `Accent` 与系统控件说。
    ///
    /// 两档按**压在纯白 / 纯黑上**取值（玻璃底下就是页面那张纯底）：符号算图形，3:1 是底线。
    /// 实测（WCAG 对比度）开放空间 5.9 / 9.7、街区 5.0 / 11.8、小伙伴 7.3 / 9.6 ——
    /// 浅色下深、深色下亮。
    static let entryOpenSpace = Color(light: 0x0B62C4, dark: 0x6FB4FF)
    static let entryBlocks = Color(light: 0xB4530A, dark: 0xFFB340)
    static let entryCompanion = Color(light: 0x7A2BB8, dark: 0xC79BFF)
  }

  /// 强调色。**同时是全局 tint**（`MadolumoApp` 里 `.tint(...)`）：
  /// 原生控件的选中态、开关、按钮、链接都取它——一处改，整机跟着改。
  ///
  /// 取**品牌绿**（与 `Brand.logoPrimary` 同值，但不合并成一条：
  /// 一个是「标长什么样」、一个是「可交互的东西是什么颜色」，角色不同；
  /// 哪天标改色不该连带把按钮都改了）。
  /// 这样整机只有一个强调色，不会出现「登录按钮绿、别处蓝」。
  ///
  /// 注意 web 那边 `--button-accent` 仍是蓝：这条差异见
  /// `README.md` 的「原生优先」。
  enum Accent {
    static let primary = Color(light: 0x30714A, dark: 0x78E5A4)
    /// 压在强调色上的字：实心按钮（`.borderedProminent`）、「我」的聊天气泡。
    ///
    /// **必须跟着强调色翻转**：同一支绿在浅色下是深绿、深色下是亮绿，
    /// 白字压亮绿只有 1.6:1（实测这是全局 tint 改成绿之后最容易踩的坑：
    /// 系统给实心按钮的字色是白的，而我自己的气泡原本也写死白）。
    /// 实测：白字压深绿 ≈ 6.9:1，夜底字压亮绿 ≈ 13:1。
    static let onPrimary = Color(light: 0xFFFFFF, dark: 0x17171A)
  }

  // MARK: - 语义色（系统）
  //
  // 只包一层「这个名字在我们的语言里指什么」，值全部取自系统：
  // 我们要的是语义，不是色号。

  enum Ink {
    /// 正文、标题、发送中/已送达等一切主文字。
    static let primary = Color(uiColor: .label)
    /// 次要文字（预览、说明）。
    static let secondary = Color(uiColor: .secondaryLabel)
    /// 元数据（时间、用量）——不承载「点它会发生什么」。
    static let tertiary = Color(uiColor: .tertiaryLabel)
    /// 危险动作（退出登录、发送失败）。
    static let danger = Color(uiColor: .systemRed)
  }

  enum Surface {
    /// 页面底（分组列表的底）。
    static let page = Color(uiColor: .systemGroupedBackground)
    /// 聊天页底：**纯底**（与 iOS 信息同款）。
    /// 与列表不同：气泡的形状与灰底就靠这个纯底读出来，灰底上再放灰气泡就发浑。
    static let conversation = Color(uiColor: .systemBackground)
    /// 输入框这类控件的底。
    static let field = Color(uiColor: .secondarySystemBackground)
    /// 聊天背景图上压的那一层。照片当背景时，不压一档的话高光（路灯、窗灯）
    /// 会和时间戳抢；0.18 够收光、又不至于把照片压成灰。
    static let photoScrim = Color.black.opacity(0.18)
  }

  enum Line {
    /// 非交互边界（输入框描边）。
    static let separator = Color(uiColor: .separator)
    /// 气泡那圈边：**半透明**，只交代「这是一块面、有多厚」，不画成线框。
    /// 取白色而不是 `separator`：气泡下面多半是深色的照片，白线才读得出
    ///（对照 `App/web/DESIGN_SYSTEM.md` §7：深色靠亮线、浅色靠暗线——这里按更常见的情形取亮线）。
    static let bubbleEdge = Color.white.opacity(0.30)
  }

  /// 夜景底 —— **只给登录入口那一屏**（`EntryView`）。
  ///
  /// 那一屏**恒为夜，不跟系统明暗**：底是 Blender 渲的夜景静帧，跟不出浅色版。
  /// 所以那一屏的颜色必须钉死，不能直接用上面那些随系统翻转的语义色——
  /// `Brand.logoPrimary` 在浅色下是深绿 `#30714A`，压在夜空 `#374253` 上只有 1.7:1，
  /// 标等于没了。做法是给那一屏挂 `.environment(\.colorScheme, .dark)`，
  /// 让语义色与品牌色一起按深色解析；这里只放**实在没有对应语义色**的那一个值。
  enum Night {
    /// 面板底 = `--city-ground` 的深色值。渲那张图用的就是这个 token
    /// （`App/web/src/city3d/palette.ts`），所以图的底边（实测 `#161415`）与它几乎同色：
    /// 底部淡出走完看不出接缝。改它要连图一起重渲——命令与判据在
    /// `App/web/tools/city-render/README.md`。
    static let panel = Color(uiColor: UIColor(hex: 0x17171A))
  }

  /// 别家品牌的按钮色 —— **不跟我们的明暗翻转**：那两颗按钮的底是品牌方的。
  ///
  /// 单独立一档而不是复用 `Ink`：`Ink` 是「我们语言里的主文字」，会跟着系统换色；
  /// 这两个值是 Google 规范写定的，浅色深色下都得是同一颗白底深字。
  enum Provider {
    /// Google 登录按钮的白底（规范里的白/蓝两支取白）。
    static let googleSurface = Color(uiColor: UIColor(hex: 0xFFFFFF))
    /// Google 登录按钮的字色 #1F1F1F（不是 `Ink.primary`——那个在深色下是白色）。
    static let googleInk = Color(uiColor: UIColor(hex: 0x1F1F1F))
  }

  // MARK: - 字体
  //
  // **字体族就是系统字体**：web 的字体栈在 Apple 平台最终落到 `-apple-system`
  //（中文为 PingFang SC），所以本端用系统字体与 web 在 Apple 设备上的渲染是同一个字体，
  // 而这正是品牌规范里那一档。
  //
  // 尺寸走**系统文本样式**而不是抄 web 的 px：系统样式自带 Dynamic Type
  //（用户放大字号时整机一致地放大）。web 的那套 12/13/14/15/16/18/24/32 是 CSS 没有
  // Dynamic Type 才需要的补偿；在这里照抄会得到「不跟着系统放大」的文字。
  // 品牌规范里真正要守住的是**层级与字重**，下面按这个映射：
  //
  // | 设计系统档 | 这里 |
  // | --- | --- |
  // | caption 12 | `.caption` |
  // | label 14 | `.subheadline` |
  // | control 15 semibold | `.subheadline` + `.semibold` |
  // | body 15/16 | `.body` |
  // | section title 18 | `.title3` + `.semibold` |
  // | display 34 | `.largeTitle` + `.bold` |
  //
  // 数据串（地址、ID）用等宽：web 的 `--font-family-mono` 同款。
  enum Text {
    static let caption = Font.caption
    static let captionStrong = Font.caption.weight(.semibold)
    static let label = Font.subheadline
    /// 行标题 / 行说明 —— **行内的字号阶梯**，与 web 的 `listRow` 同源。
    ///
    /// web 那边行里是 16 / 14（`--font-size-lg` / `--font-size-sm`）；本端不照抄这两个数字，
    /// 取 iOS 自己的语义字号 17 / 15：`.headline` 与 `.subheadline` 会跟着 Dynamic Type
    /// 正确缩放，而 16 / 14 是我们自己拼出来的档，辅助功能字号下会脱节。
    /// 两边的**关系**一样：标题比说明大一档、都比正文重。
    ///
    /// 为什么原来那对（15 / 12）不行：只差 3pt，主次拉不开，整行读起来发轻——
    /// 而行的字号是列表页里出现次数最多的那一处，轻一档，整屏就轻一档。
    static let rowTitle = Font.headline
    static let rowMeta = Font.subheadline
    /// 控件里的符号（导航栏的 chevron、发送键）：**跟文字档位走**，不写死 pt——
    /// 写死的符号在放大字号下会变成一颗小小的钉子，戳在放大的文字旁边。
    static let chevron = Font.caption2.weight(.semibold)
    static let controlIcon = Font.subheadline.weight(.semibold)
    static let control = Font.subheadline.weight(.semibold)
    static let body = Font.body
    static let sectionTitle = Font.title3.weight(.semibold)
    static let display = Font.largeTitle.weight(.bold)
    /// 页面里的**大数字**（余额、总额这类主角）。等宽数字：它每一秒都可能变，
    /// 不是等宽的话整块内容会跟着左右跳。
    static let numberDisplay = Font.largeTitle.weight(.semibold).monospacedDigit()
    /// 地址、ID 这类数据串。
    static let mono = Font.caption.monospaced()
    /// 验证码格子里的数字。等宽数字：六格等宽，数字一换宽窄就跟着抖。
    static let code = Font.title.weight(.semibold).monospacedDigit()
  }

  // MARK: - 我们自己必须定的那几个几何值
  //
  // 只列**系统控件不提供**的：头像、标记。其余尺寸不要在这里加
  //（除了气泡那条：它也不是系统给的，见下）。

  enum Geometry {
    /// 头像四档 —— **界面里的头像只用这四个数**，别处不要就地写尺寸。
    ///
    /// 分工按「这张脸是干什么用的」定，不是按容器大小凑：
    /// 前两档是**行内**（一行文字旁边，脸是配角），第三档是**抬头**
    ///（详情页 / 会话顶 / 账户卡，脸和名字一样重），第四档是**一张脸占一屏**
    ///（创建小伙伴的揭晓页）。中间没有第五档：真需要更大更小的，先问是不是
    /// 那件事该用别的布局（一屏一张脸 vs 行内）。
    static let avatarSmall: CGFloat = 32
    static let avatarMedium: CGFloat = 44
    static let avatarProfile: CGFloat = 56
    static let avatarHero: CGFloat = 160
    /// 会话顶部：名字胶囊压住头像下沿多少。
    /// 参考图（iOS 信息）量下来约 4pt；本端取 6——头像是圆角方不是正圆，
    /// 底下那条直边更宽，多压一点两块才咬得住。
    static let identityOverlap: CGFloat = 6
    /// 气泡的圆角。
    ///
    /// **只管气泡**：屏底那一格（`ChatView` 的输入框与它的替换态）不是行内的短块，
    /// 走梯子里的容器档 `Metrics.Radius.component`。
    ///
    /// 18 不落在 `Metrics.Radius` 的 16 / 24 两档上，是刻意的：
    /// 单行气泡高约 38，18 已经贴着半高——短消息看着圆，长消息是个规规矩矩的圆角矩形，
    /// 形状不随行数变。16 在单行上会露出方角；24 会被系统钳成半高，单行又变回一颗胶囊。
    static let bubbleRadius: CGFloat = 18

    /// 验证码的六格。
    ///
    /// 系统没有这种控件：真正收键盘输入、接一次性验证码自动填充、被读屏念的仍是
    /// **一个系统输入框**，六格只是它的样子（`SignInSheet.codeEntry`）。所以这三个值只能自己定。
    /// 半径取 12 而不是设计系统里控件的 16——格子本来就窄（~52pt），
    /// 半径追到尺寸的三分之一就成了药丸，六个药丸排一排比格子还难读。
    static let codeBoxHeight: CGFloat = 56
    static let codeBoxRadius: CGFloat = 12
    static let codeBoxGap: CGFloat = 8
  }
}

// MARK: - 颜色构造

extension Color {
  /// 深浅两套（web `light-dark()` 的等价物）。系统语义色之外的品牌色用它。
  init(light: UInt32, dark: UInt32) {
    self.init(uiColor: UIColor { traits in
      UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
    })
  }
}

extension UIColor {
  convenience init(hex: UInt32) {
    self.init(
      red: CGFloat((hex >> 16) & 0xFF) / 255,
      green: CGFloat((hex >> 8) & 0xFF) / 255,
      blue: CGFloat(hex & 0xFF) / 255,
      alpha: 1
    )
  }
}
