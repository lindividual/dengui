import CoreGraphics

/// 结构尺度 —— 与 web 的 `tokens.css` / `GRID_SYSTEM.md` 同源。
///
/// 为什么本端要补这一层：`Tokens` 原来只有颜色与字体，于是**每个新页面自己定间距与圆角**
///（12 / 14 / 40 / 7 混着来），二十屏下来就不是一套东西了——单屏都合理，摆在一起糙。
///
/// 分工不变（`README.md` 的「原生优先」）：**控件仍然用系统的**，系统负责交互与无障碍；
/// 这一层只管**结构**——间距阶梯、前槽宽度、行高、圆角、发丝线。取值不发明，
/// 照抄 web 的同一张表（判据在 `App/web/GRID_SYSTEM.md`）：
///   - 间距走 8px 步进，4 只作光学微调（R1）；
///   - 容器圆角 24、控件 16、小件 8、胶囊留给 chip/头像（R2）；
///   - 行：前槽 40、槽与文字间距 12、一行 56 / 两行 72（`patterns.listRow`）。
enum Metrics {
  /// 间距阶梯。**只用这几个值**：需要新值时先问它是不是 8 的倍数，
  /// 不是就说明这个间距不该存在（要贴紧的是 4，要分开的是 8/16/24）。
  enum Space {
    /// 半格：只用于光学微调（图标与基线、紧凑行内的 1–2px 偏差）。
    static let half: CGFloat = 4
    /// 行内元素之间（图标 ↔ 文字、头像 ↔ 名字）。
    static let tight: CGFloat = 8
    /// 前槽 ↔ 文字（web `--space-3`）。
    static let row: CGFloat = 12
    /// 组内块之间。
    static let block: CGFloat = 16
    /// 组与组之间 / 内容内缩（web `--inset-panel`）。
    static let section: CGFloat = 24
    /// 页面区块之间。
    static let page: CGFloat = 32
  }

  /// 圆角：与 web 的 `--radius-*` 同一档，不再出现 12 / 14 这种一次性值。
  enum Radius {
    /// 容器（面板 / 卡 / 弹窗）。
    static let component: CGFloat = 24
    /// 控件（按钮 / 输入框 / 分段控件）与**图片块**。
    static let control: CGFloat = 16
    /// 小件（定宽图标盒、缩略图）。
    static let small: CGFloat = 8
    /// 一整张**页**的顶角（首页那两张叠着的面）。
    ///
    /// 比容器大一档，是刻意的：24 是按「面板 / 卡」定的 —— 一张 700pt 高、
    /// 顶边贴着屏幕的页，24 的圆角读起来还是方的。系统自己的全屏 sheet 也是同一档
    /// 思路（`UISheetPresentationController` 的圆角比任何控件都大）。控件里该用
    /// 16 / 24 的仍然用它们，这一档只给「一张页」。
    static let page: CGFloat = 32
  }

  /// 行与图标。
  enum Row {
    /// 前槽定宽：图标或插画都填满它——这样每一屏的文字左缘都是同一条线。
    static let leading: CGFloat = 40
    /// 一行字的最小行高。
    static let minHeight: CGFloat = 56
    /// 两行字（标题 + 说明）的最小行高。
    static let minHeightTwoLine: CGFloat = 72
    /// 系统符号的两档尺寸（web `--icon-size-*`）。
    static let icon: CGFloat = 20
    static let iconSmall: CGFloat = 16
    /// 相邻行之间的发丝线。
    static let hairline: CGFloat = 0.5
  }
}
