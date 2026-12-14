///|
let site_style : @ui.UiStyle = {
  ..@ui.UiStyle::default(),
  light: {
    page: 0xfaf9f6,
    surface: 0xffffff,
    ink: 0x1e252b,
    muted: 0x555f67,
    accent: 0xc84420,
    hero: 0xf8f1e3,
    on_hero: 0x22282d,
    highlight: 0xfef0e6,
  },
  dark: {
    page: 0x0b111a,
    surface: 0x121b28,
    ink: 0xf3f4f6,
    muted: 0xb0bdcf,
    accent: 0xff9565,
    hero: 0x0a1019,
    on_hero: 0xf8fafc,
    highlight: 0x37251f,
  },
  inset: 0,
  gap: 0,
  max_width: 4096,
  motion_ms: 0,
}

///|
fn button(id : String, label : String, event : Event) -> @ui.UiItem {
  Button(@ui.ui_button(id, Literal(label), @ui.ui_event(event)))
}

///|
fn row(id : String, title : String) -> @ui.UiItem {
  @ui.ui_row(id, Literal(title))
}

///|
fn link(id : String, title : String, url : String) -> @ui.UiItem {
  @ui.ui_row(id, Literal(title), value=Literal(url))
}

///|
let repo = "https://github.com/lindividual/dengui"

///|
let commands =
  #|git clone https://github.com/lindividual/dengui.git
  #|cd dengui
  #|moon build --target native --release scripts/cmd/dengui
  #|DENGUI="$PWD/_build/native/release/build/scripts/cmd/dengui/dengui.exe"
  #|"$DENGUI" new ../Notes --ui --id org.example.notes
  #|cd ../Notes
  #|"$DENGUI" build web

///|
fn header(m : Model, env : @core.Environment) -> @ui.UiNavigation {
  let theme = if scheme(m, env) == "dark" {
    button("theme", "切换到浅色", Appearance("light"))
  } else {
    button("theme", "切换到深色", Appearance("dark"))
  }
  let links = [
    ("home", "首页"),
    ("playground", "Playground"),
    ("features", "框架特性"),
    ("examples", "示例"),
    ("start", "文档"),
  ]
  let routes = links.map(pair => {
    @ui.destination("to-" + pair.0, Literal(pair.1), Visit(pair.0))
  })
  @ui.navigation(
    "header",
    Literal("主导航"),
    routes,
    selected="to-" + m.location,
    env~,
  )
  .style(TopBar)
  .content(entries => {
    @ui.row([
      @ui.item(link("logo", "dengui", "#home")),
      @ui.spacer(),
      @ui.row(
        entries.map(it => it.label()),
        gap=@ui.responsive(env, compact=12, medium=18, expanded=32),
      ),
      @ui.spacer(),
      @ui.row(
        [
          @ui.item(theme),
          @ui.item(link("github", "GitHub", repo)),
          @ui.item(button("menu", "导航菜单", Menu)),
        ],
        gap=6,
      ),
    ])
  })
}

///|
fn hero() -> @ui.UiGroup {
  @ui.stack([
    @ui.ui_section("intro", [
      row("release", "v0.8.0-rc.1"),
      row("headline", "一次编写，四端原生体验"),
      row(
        "description", "用 MoonBit 共享应用逻辑与界面，由 SwiftUI、Jetpack Compose 和浏览器分别渲染。",
      ),
      link("quick", "快速开始", "#start"),
      link("try", "打开 Playground", "#playground"),
      row("web", "Web"),
      row("ios", "iOS"),
      row("android", "Android"),
      row("mac", "macOS"),
    ]),
  ])
}

///|
fn playground(m : Model) -> Array[@ui.UiGroup] {
  let tabs : Array[@ui.UiItem] = []
  for i, sample in m.samples {
    tabs.push(button("tab-" + sample.key, sample.name, Choose(i)))
  }
  [
    @ui.stack([
      @ui.ui_section("playground", tabs, header=Some(Literal("Playground"))),
    ]),
    @ui.grid(
      [
        @ui.ui_section("editor", [
          row("filename", "main.mbt"),
          button("restore", "恢复示例", Restore),
          button("copyCode", "复制源码", Copy("copyCode")),
          button("run", "运行", Run),
          @ui.text_area(
            "source",
            Literal("MoonBit 编辑器"),
            m.drafts[m.selected],
            min_lines=12,
            max_lines=24,
          ),
        ]),
        @ui.ui_section("preview", [
          row("previewTitle", "实时预览"),
          button(
            "expand",
            if m.expanded {
              "退出展开"
            } else {
              "展开预览"
            },
            Expand,
          ),
          row("output", "示例预览"),
        ]),
      ],
      min_column=360,
    ),
    @ui.stack([
      @ui.ui_section("feedback", [
        row("status", "载入中…"),
        row(
          "tip",
          match m.samples[m.selected].key {
            "layout" => "展开预览，观察布局随可用宽度切换"
            "reading" | "counter" => "点击按钮更新状态"
            _ => "滚轮缩放 · 拖动平移 · 点击倍率复位"
          },
        ),
      ]),
    ]),
  ]
}

///|
fn feature(id : String, name : String, body : String) -> @ui.UiNode {
  @ui.column(
    [
      @ui.text(id, Literal(name), size=19, weight=650, heading=3),
      @ui.text(
        id + "-body",
        Literal(body),
        line_height=1.8,
        color=@ui.paint(site_style.light.muted, dark=site_style.dark.muted),
      ),
    ],
    gap=6,
  )
}

///|
fn features(env : @core.Environment) -> @ui.UiGroup {
  let content = @ui.column(
    [
      @ui.text(
        "features-title",
        Literal("一份逻辑，适应不同屏幕"),
        heading=2,
        weight=720,
        tracking=-0.6,
        size=@ui.responsive(env, compact=24, medium=27, expanded=32),
      ),
      feature(
        "native", "原生控件", "MoonBit 描述页面，各端的原生控件负责文字输入、焦点、滚动和无障碍。",
      ),
      feature(
        "model", "单向数据流", "事件通过更新函数产生新状态。视图订阅需要的数据，只有变化的部分会更新。",
      ),
      feature(
        "test", "无界面测试", "用稳定的控件 ID 查询内容、触发操作并检查结果。命令行和图形界面共享同一个会话。",
      ),
    ],
    gap=22,
  )
  let devices = @ui.image(
    "reading",
    "reading.png",
    Literal("阅读日志在浏览器、手机、桌面与平板上的布局"),
    ratio=1672.0 / 854.0,
  ).radius(14)
  @ui.compose(
    "features",
    @ui.row(
      [content.grow(), devices.grow()],
      gap=@ui.responsive(env, compact=24, medium=32, expanded=48),
      align=Center,
      collapse_below=730,
    ).padding(y=@ui.responsive(env, compact=52, medium=64, expanded=88)),
  )
}

///|
fn example(i : Int32, title : String, chart : @ui.UiItem) -> @ui.UiSection {
  let key = i.to_string()
  @ui.ui_section("sample-" + key, [
    chart,
    button("open-" + key, "试用" + title, Choose(i)),
  ])
}

///|
/// Gallery geometry stays constant as the user types in the editor.
let gallery : @ui.UiGroup = {
  let orange = @ui.paint(0xd94e26, dark=0xff9766)
  let jade = @ui.paint(0x237c75, dark=0x6bd1bd)
  let trend = @ui.chart(
    "trend-mini",
    Literal("趋势图"),
    Literal("比较访问量和新访客的变化。"),
    [18, 36, 28, 48, 34, 58, 55, 72, 60],
    series=[
      @ui.Series(
        n => n.to_double(),
        name="访问量",
        kind=Area,
        curve=Monotone,
        color=orange,
      ),
      @ui.Series(
        n => n.to_double() * 0.55,
        name="新访客",
        curve=Monotone,
        color=jade,
      ),
    ],
    grid=false,
    height=88,
  ).unwrap()
  let bars = @ui.chart(
    "bars-mini",
    Literal("堆叠柱图"),
    Literal("按设备拆分每天的访问量。"),
    [(33, 17), (42, 25), (26, 31), (49, 22), (38, 28), (62, 18), (50, 29)],
    series=[
      @ui.Series(
        r => r.0.to_double(),
        name="手机",
        kind=Bars,
        stack="all",
        color=jade,
      ),
      @ui.Series(
        r => r.1.to_double(),
        name="桌面",
        kind=Bars,
        stack="all",
        color=orange,
      ),
    ],
    grid=false,
    height=88,
  ).unwrap()
  let layers = @ui.chart(
    "layers-mini",
    Literal("自定义图层"),
    Literal("叠加目标区间、阈值与峰值标记。"),
    [24, 35, 58, 42, 78, 51, 65, 37],
    range=(0, 100),
    height=88,
    color=@ui.paint(0x516bac, dark=0x93b3ff),
    layers=[
      Band(40, 60, @ui.paint(0x41bdb3, opacity=18)),
      Rule(70, orange),
      Data(0),
      Draw(p => {
        let (x, y) = p.point(4, 78)
        [@ui.dot(x, y, orange, radius=5)]
      }),
    ],
  ).unwrap()
  @ui.grid(
    [
      example(0, "趋势图", trend),
      example(1, "堆叠柱图", bars),
      example(2, "自定义图层", layers),
    ],
    columns=3,
    min_column=260,
  )
}

///|
fn view(m : Model, env : @core.Environment) -> @ui.UiLayout {
  let groups = [hero()]
  groups.append(playground(m))
  groups.push(features(env))
  groups.push(
    @ui.stack([
      @ui.ui_section("examples", [row("galleryTitle", "图表示例")]),
    ]),
  )
  groups.push(gallery)
  groups.push(
    @ui.stack([
      @ui.ui_section(
        "start",
        [
          row(
            "setup", "安装 MoonBit 和 C 工具链，运行下列命令，然后打开 dist/web/preview.html。",
          ),
          row("commands", commands),
          button("copyCommands", "复制命令", Copy("copyCommands")),
          link(
            "install", "安装 MoonBit", "https://www.moonbitlang.com/download/",
          ),
          link("guide", "开发指南", repo + "/blob/main/docs/README.md"),
          link("projects", "项目配置", repo + "/blob/main/docs/projects.md"),
          link("demos", "示例仓库", repo + "/tree/main/demos"),
        ],
        header=Some(Literal("在本地创建第一个应用")),
      ),
    ]),
  )
  groups.push(
    @ui.stack([
      @ui.ui_section("footer", [
        link("back", "dengui", "#home"),
        row("built", "本站使用 dengui 构建"),
        button("auto", "跟随系统主题", Appearance("auto")),
        link("license", "MIT License", "LICENSE.txt"),
        link("core", "MoonBit Core", "core-license.txt"),
      ]),
    ]),
  )
  @ui.ui_page(
    "website",
    Literal("dengui"),
    groups,
    style=site_style,
    navigation=header(m, env),
  )
}
