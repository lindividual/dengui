///|
pub(all) enum TaskCol {
  Todo
  Done
}

///|
pub(all) struct KanbanTask {
  id : String
  title : String
  col : TaskCol
}

///|
pub(all) struct PriorityItem {
  id : String
  title : String
  subtitle : String
}

///|
pub(all) struct StudioModel {
  shader_id : String
  webgl_enabled : Bool
  hero_taps : Int32
  tasks : Array[KanbanTask]
  priority_queue : Array[PriorityItem]
  sheet_placement : String?
  popover_open : Bool
  nav_stack_depth : Int32
  progress_pct : Int32
  offset_y : Int32
  hover_pct : Int32
}

///|
pub(all) enum StudioEvent {
  TapHero
  ToggleWebGL
  CycleShader
  MoveTask(String, TaskCol)
  ToggleTask(String)
  DeleteTask(String)
  MovePriorityUp(String)
  MovePriorityDown(String)
  ReorderPriority(String, String)
  OpenSheet(String)
  CloseSheet
  OpenPopover
  ClosePopover
  NavPush
  NavPop
  SetProgressPct(Int32)
  SetOffsetY(Int32)
  SetHoverPct(Int32)
}

///|
fn default_tasks() -> Array[KanbanTask] {
  [
    {
      id: "task_shader",
      title: "真机验证 Metal / AGSL Shader",
      col: TaskCol::Todo,
    },
    {
      id: "task_scroll",
      title: "测试 120Hz 滚动视差绑定",
      col: TaskCol::Todo,
    },
    {
      id: "task_dgw2",
      title: "DGW2 二进制编解码全绿",
      col: TaskCol::Done,
    },
  ]
}

///|
fn default_priority_queue() -> Array[PriorityItem] {
  [
    {
      id: "prio_nav",
      title: "1. 原生 NavigationStack 侧滑返回",
      subtitle: "SwiftUI NavigationStack + Android PredictiveBackHandler",
    },
    {
      id: "prio_shared",
      title: "2. 跨子树 matched_id 共享元素",
      subtitle: "SwiftUI @Namespace + Compose SharedTransitionLayout + Web View Transitions",
    },
    {
      id: "prio_hostvar",
      title: "3. 120Hz 零 FFI HostVar 实时绑定",
      subtitle: "scroll / geometry / clock / focused 直接驱动属性与 uniform",
    },
    {
      id: "prio_shader",
      title: "4. 内置 Metal / AGSL GPU Shader",
      subtitle: "liquid_aurora / prism_grid 原生着色器预设",
    },
    {
      id: "prio_reorder",
      title: "5. 列表项上下拖拽排序体验",
      subtitle: "按住右侧 ⋮⋮ 手柄上下拖动，或使用 ↑/↓ 即时提交新顺序",
    },
  ]
}

///|
fn clamp_int(v : Int32, lo : Int32, hi : Int32) -> Int32 {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn parse_int(raw : String, fallback : Int32) -> Int32 {
  let trimmed = raw.trim().to_owned()
  let mut acc = 0
  let mut seen = false
  let mut neg = false
  for i, ch in trimmed {
    let code = ch.to_int()
    if i == 0 && ch == '-' {
      neg = true
    } else if code >= 48 && code <= 57 {
      acc = acc * 10 + (code - 48)
      seen = true
    } else {
      break
    }
  }
  if !seen {
    fallback
  } else if neg {
    -acc
  } else {
    acc
  }
}

///|
fn is_same_col(a : TaskCol, b : TaskCol) -> Bool {
  match (a, b) {
    (Todo, Todo) => true
    (Done, Done) => true
    _ => false
  }
}

///|
fn col_key(col : TaskCol) -> String {
  match col {
    Todo => "todo"
    Done => "done"
  }
}

///|
fn section_header(text : String, theme : @v3.Theme) -> @wire_v3.Node {
  @wire_v3.text(text, modifiers=[
    @wire_v3.Modifier::FontSize(12.0),
    @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Bold),
    @wire_v3.Modifier::Foreground(theme.text_secondary),
  ])
}

///|
fn render_task_card(task : KanbanTask, theme : @v3.Theme) -> @wire_v3.Node {
  let col_tag = match task.col {
    Todo => "Todo"
    Done => "Done"
  }
  @wire_v3.column(
    key="task:\{task.id}",
    modifiers=[
      @wire_v3.Modifier::Padding(10.0, 12.0, 10.0, 12.0),
      @wire_v3.Modifier::Gap(6.0),
      @wire_v3.Modifier::Background(theme.surface),
      @wire_v3.Modifier::CornerRadius(10.0),
      @wire_v3.Modifier::Border(1.0, theme.border),
      @wire_v3.Modifier::Shadow(1),
      @wire_v3.Modifier::Draggable(task.id),
      @wire_v3.Modifier::HoverStyle(None, Some(1.02), None, None),
      @wire_v3.Modifier::ContextMenu([
        @wire_v3.ContextMenuItem::new("切换列", "toggle_task:\{task.id}"),
        @wire_v3.ContextMenuItem::new(
          "删除任务",
          "delete_task:\{task.id}",
          destructive=true,
        ),
      ]),
      @wire_v3.Modifier::TestId("task-\{task.id}"),
    ],
    children=[
      @wire_v3.text(task.title, modifiers=[
        @wire_v3.Modifier::FontSize(13.0),
        @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Semibold),
        @wire_v3.Modifier::Foreground(theme.text_primary),
      ]),
      @wire_v3.text("拖拽到另一列 · (\{col_tag})", modifiers=[
        @wire_v3.Modifier::FontSize(11.0),
        @wire_v3.Modifier::Foreground(theme.text_secondary),
      ]),
      @wire_v3.wrap(modifiers=[@wire_v3.Modifier::Gap(6.0)], children=[
        @wire_v3.button("切换列", action="toggle_task:\{task.id}", modifiers=[
          @wire_v3.Modifier::Padding(4.0, 9.0, 4.0, 9.0),
          @wire_v3.Modifier::CornerRadius(6.0),
          @wire_v3.Modifier::Background(theme.surface_subtle),
          @wire_v3.Modifier::Foreground(theme.text_primary),
          @wire_v3.Modifier::FontSize(11.0),
          @wire_v3.Modifier::TestId("toggle-\{task.id}"),
        ]),
        @wire_v3.button("删除任务", action="delete_task:\{task.id}", modifiers=[
          @wire_v3.Modifier::Padding(4.0, 9.0, 4.0, 9.0),
          @wire_v3.Modifier::CornerRadius(6.0),
          @wire_v3.Modifier::Background("#FEE2E2"),
          @wire_v3.Modifier::Foreground("#B91C1C"),
          @wire_v3.Modifier::FontSize(11.0),
          @wire_v3.Modifier::TestId("delete-\{task.id}"),
        ]),
      ]),
    ],
  )
}

///|
fn render_kanban_column(
  col : TaskCol,
  title : String,
  tasks : Array[KanbanTask],
  theme : @v3.Theme,
) -> @wire_v3.Node {
  let ckey = col_key(col)
  let items : Array[@wire_v3.Node] = []
  for t in tasks {
    if is_same_col(t.col, col) {
      items.push(render_task_card(t, theme))
    }
  }
  let children : Array[@wire_v3.Node] = [
    @wire_v3.row(
      modifiers=[
        @wire_v3.Modifier::JustifyContent(@wire_v3.Justify::SpaceBetween),
        @wire_v3.Modifier::AlignItems(@wire_v3.Align::Center),
      ],
      children=[
        @wire_v3.text("\{title} (\{items.length()})", modifiers=[
          @wire_v3.Modifier::FontSize(13.0),
          @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Bold),
          @wire_v3.Modifier::Foreground(theme.text_primary),
        ]),
        @wire_v3.text("drop_target · [\"task\"]", modifiers=[
          @wire_v3.Modifier::FontSize(11.0),
          @wire_v3.Modifier::Foreground(theme.text_secondary),
        ]),
      ],
    ),
  ]
  if items.is_empty() {
    children.push(
      @wire_v3.text("拖拽任务卡片到此处", modifiers=[
        @wire_v3.Modifier::Padding(16.0, 8.0, 16.0, 8.0),
        @wire_v3.Modifier::FontSize(12.0),
        @wire_v3.Modifier::Foreground(theme.text_secondary),
        @wire_v3.Modifier::TextAlign(@wire_v3.TextAlign::Center),
      ]),
    )
  } else {
    for n in items {
      children.push(n)
    }
  }
  @wire_v3.column(
    key="col:\{ckey}",
    modifiers=[
      @wire_v3.Modifier::Flex(1.0),
      @wire_v3.Modifier::MinWidth(220.0),
      @wire_v3.Modifier::Padding(12.0, 12.0, 12.0, 12.0),
      @wire_v3.Modifier::Gap(8.0),
      @wire_v3.Modifier::Background(theme.surface_subtle),
      @wire_v3.Modifier::CornerRadius(14.0),
      @wire_v3.Modifier::Border(1.0, theme.border),
      @wire_v3.Modifier::DropTarget("move_task:\{ckey}"),
      @wire_v3.Modifier::TestId("col-\{ckey}"),
    ],
    children~,
  )
}

///|
fn render_host_card(
  title : String,
  subtitle : String,
  test_id : String,
  interaction_mod : @wire_v3.Modifier,
  theme : @v3.Theme,
) -> @wire_v3.Node {
  @wire_v3.column(
    key="host-card:\{test_id}",
    modifiers=[
      @wire_v3.Modifier::Flex(1.0),
      @wire_v3.Modifier::MinWidth(180.0),
      @wire_v3.Modifier::Padding(14.0, 14.0, 14.0, 14.0),
      @wire_v3.Modifier::Gap(6.0),
      @wire_v3.Modifier::Background(theme.surface),
      @wire_v3.Modifier::CornerRadius(14.0),
      @wire_v3.Modifier::Border(1.0, theme.border),
      interaction_mod,
      @wire_v3.Modifier::Shadow(1),
      @wire_v3.Modifier::TestId(test_id),
    ],
    children=[
      @wire_v3.text(title, modifiers=[
        @wire_v3.Modifier::FontSize(14.0),
        @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Bold),
        @wire_v3.Modifier::Foreground(theme.text_primary),
      ]),
      @wire_v3.text(subtitle, modifiers=[
        @wire_v3.Modifier::FontSize(12.0),
        @wire_v3.Modifier::Foreground(theme.text_secondary),
      ]),
    ],
  )
}

///|
fn render_overlay_modals(
  model : StudioModel,
  theme : @v3.Theme,
) -> Array[@wire_v3.Node] {
  let modals : Array[@wire_v3.Node] = []

  // Sheet / Fullscreen Modal
  let is_fullscreen = model.sheet_placement == Some("fullscreen")
  let sheet_open = model.sheet_placement is Some(_)
  modals.push(
    @wire_v3.modal(
      sheet_open,
      on_dismiss="close_sheet",
      key="demo-sheet-modal",
      modifiers=[
        @wire_v3.Modifier::Presentation(
          if is_fullscreen {
            @wire_v3.ModalStyle::Fullscreen
          } else {
            @wire_v3.ModalStyle::Sheet
          },
          None,
        ),
        @wire_v3.Modifier::TestId(
          if is_fullscreen {
            "demo-fullscreen"
          } else {
            "demo-sheet"
          },
        ),
      ],
      children=[
        @wire_v3.column(
          modifiers=[
            @wire_v3.Modifier::MaxWidth(
              if is_fullscreen {
                760.0
              } else {
                420.0
              },
            ),
            @wire_v3.Modifier::Padding(20.0, 22.0, 20.0, 22.0),
            @wire_v3.Modifier::Gap(12.0),
            @wire_v3.Modifier::Background(theme.surface),
            @wire_v3.Modifier::CornerRadius(16.0),
            @wire_v3.Modifier::Border(1.0, theme.border),
            @wire_v3.Modifier::Shadow(3),
          ],
          children=[
            @wire_v3.text(
              if is_fullscreen {
                "Fullscreen Modal"
              } else {
                "Sheet Inspector"
              },
              modifiers=[
                @wire_v3.Modifier::FontSize(18.0),
                @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Bold),
                @wire_v3.Modifier::Foreground(theme.text_primary),
              ],
            ),
            @wire_v3.text("顶层交互保护已激活", modifiers=[
              @wire_v3.Modifier::FontSize(13.0),
              @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Semibold),
              @wire_v3.Modifier::Foreground("#2563EB"),
            ]),
            @wire_v3.text(
              "Sheet 处于最顶层：此时底层 Popover 与 NavigationStack 不会响应命令。",
              modifiers=[
                @wire_v3.Modifier::FontSize(13.0),
                @wire_v3.Modifier::Foreground(theme.text_secondary),
              ],
            ),
            @wire_v3.button("关闭 Sheet", action="close_sheet", modifiers=[
              @wire_v3.Modifier::Padding(8.0, 14.0, 8.0, 14.0),
              @wire_v3.Modifier::CornerRadius(8.0),
              @wire_v3.Modifier::Background("#2563EB"),
              @wire_v3.Modifier::Foreground("#FFFFFF"),
              @wire_v3.Modifier::TestId("close-sheet-btn"),
            ]),
          ],
        ),
      ],
    ),
  )

  // Popover Modal
  modals.push(
    @wire_v3.modal(
      model.popover_open,
      on_dismiss="close_popover",
      key="demo-popover-modal",
      modifiers=[
        @wire_v3.Modifier::Presentation(
          @wire_v3.ModalStyle::Popover,
          Some("btn-popover"),
        ),
        @wire_v3.Modifier::TestId("demo-popover"),
      ],
      children=[
        @wire_v3.column(
          modifiers=[
            @wire_v3.Modifier::MaxWidth(340.0),
            @wire_v3.Modifier::Padding(16.0, 18.0, 16.0, 18.0),
            @wire_v3.Modifier::Gap(10.0),
            @wire_v3.Modifier::Background(theme.surface),
            @wire_v3.Modifier::CornerRadius(14.0),
            @wire_v3.Modifier::Border(1.0, theme.border),
            @wire_v3.Modifier::Shadow(2),
          ],
          children=[
            @wire_v3.text("Anchored Popover", modifiers=[
              @wire_v3.Modifier::FontSize(15.0),
              @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Bold),
              @wire_v3.Modifier::Foreground(theme.text_primary),
            ]),
            @wire_v3.text("点击外部遮罩或下方按钮关闭。", modifiers=[
              @wire_v3.Modifier::FontSize(13.0),
              @wire_v3.Modifier::Foreground(theme.text_secondary),
            ]),
            @wire_v3.button("关闭 Popover", action="close_popover", modifiers=[
              @wire_v3.Modifier::Padding(6.0, 12.0, 6.0, 12.0),
              @wire_v3.Modifier::CornerRadius(8.0),
              @wire_v3.Modifier::Background(theme.surface_subtle),
              @wire_v3.Modifier::Foreground(theme.text_primary),
              @wire_v3.Modifier::TestId("close-popover-btn"),
            ]),
          ],
        ),
      ],
    ),
  )

  // NavigationStack Modal
  modals.push(
    @wire_v3.modal(
      model.nav_stack_depth > 0,
      on_dismiss="nav_pop",
      key="demo-nav-modal",
      modifiers=[
        @wire_v3.Modifier::Presentation(@wire_v3.ModalStyle::Drawer, None),
        @wire_v3.Modifier::TestId("demo-nav-stack"),
      ],
      children=[
        @wire_v3.column(
          modifiers=[
            @wire_v3.Modifier::MaxWidth(440.0),
            @wire_v3.Modifier::Padding(18.0, 20.0, 18.0, 20.0),
            @wire_v3.Modifier::Gap(12.0),
            @wire_v3.Modifier::Background(theme.surface),
            @wire_v3.Modifier::CornerRadius(16.0),
            @wire_v3.Modifier::Border(1.0, theme.border),
            @wire_v3.Modifier::Shadow(3),
          ],
          children=[
            @wire_v3.row(
              modifiers=[
                @wire_v3.Modifier::JustifyContent(
                  @wire_v3.Justify::SpaceBetween,
                ),
                @wire_v3.Modifier::AlignItems(@wire_v3.Align::Center),
              ],
              children=[
                @wire_v3.button("← 返回", action="nav_pop", modifiers=[
                  @wire_v3.Modifier::Padding(6.0, 10.0, 6.0, 10.0),
                  @wire_v3.Modifier::CornerRadius(8.0),
                  @wire_v3.Modifier::Background(theme.surface_subtle),
                  @wire_v3.Modifier::Foreground(theme.text_primary),
                  @wire_v3.Modifier::TestId("nav-pop-btn"),
                ]),
                @wire_v3.text("Navigation Level \{model.nav_stack_depth}", modifiers=[
                  @wire_v3.Modifier::FontSize(16.0),
                  @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Bold),
                  @wire_v3.Modifier::Foreground(theme.text_primary),
                ]),
              ],
            ),
            @wire_v3.text(
              "详情页 #\{model.nav_stack_depth} · 栈深度 \{model.nav_stack_depth}",
              modifiers=[
                @wire_v3.Modifier::FontSize(13.0),
                @wire_v3.Modifier::Foreground(theme.text_secondary),
              ],
            ),
            @wire_v3.button("再 Push 一层", action="nav_push", modifiers=[
              @wire_v3.Modifier::Padding(8.0, 14.0, 8.0, 14.0),
              @wire_v3.Modifier::CornerRadius(8.0),
              @wire_v3.Modifier::Background("#2563EB"),
              @wire_v3.Modifier::Foreground("#FFFFFF"),
              @wire_v3.Modifier::TestId("nav-push-more-btn"),
            ]),
          ],
        ),
      ],
    ),
  )

  modals
}

///|
fn render_studio_view(
  model : StudioModel,
  env : @core.Environment,
) -> @wire_v3.Node {
  let compact = env.is_compact()
  let theme = @v3.Theme::for_env(env)

  // 1. Phase D · Shader Hero (real WebGL mounted via custom_slot)
  let hero_section = @wire_v3.column(
    key="sec-shader-hero",
    modifiers=[@wire_v3.Modifier::Gap(8.0)],
    children=[
      section_header("Phase D · Effect + HostVar Shader Hero", theme),
      @wire_v3.custom_slot(
        "shader_hero",
        slice_key="shader_hero",
        key="shader-hero-slot",
        modifiers=[
          @wire_v3.Modifier::Height(132.0),
          @wire_v3.Modifier::CornerRadius(18.0),
          @wire_v3.Modifier::Shadow(2),
          @wire_v3.Modifier::OnTap("tap_hero"),
          @wire_v3.Modifier::TestId("shader-hero"),
        ],
      ),
      @wire_v3.row(
        modifiers=[
          @wire_v3.Modifier::Gap(8.0),
          @wire_v3.Modifier::AlignItems(@wire_v3.Align::Center),
        ],
        children=[
          @wire_v3.button("切换 Aurora / Prism", action="cycle_shader", modifiers=[
            @wire_v3.Modifier::Padding(6.0, 10.0, 6.0, 10.0),
            @wire_v3.Modifier::CornerRadius(8.0),
            @wire_v3.Modifier::TestId("shader-cycle-btn"),
          ]),
          @wire_v3.button(
            if model.webgl_enabled {
              "WebGL: On"
            } else {
              "WebGL: Off"
            },
            action="toggle_webgl",
            modifiers=[
              @wire_v3.Modifier::Padding(6.0, 10.0, 6.0, 10.0),
              @wire_v3.Modifier::CornerRadius(8.0),
              @wire_v3.Modifier::TestId("shader-webgl-btn"),
            ],
          ),
        ],
      ),
    ],
  )

  // 2. Phase D · 3 HostVar Interactive Cards
  let host_cards : Array[@wire_v3.Node] = [
    render_host_card(
      "Hover Spring",
      "interaction:card_a:hovered → scale 1.0 → 1.05",
      "card-hover",
      @wire_v3.Modifier::HoverStyle(None, Some(1.05), None, None),
      theme,
    ),
    render_host_card(
      "Press Clamp",
      "interaction:card_b:pressed → scale 1.0 → 0.94",
      "card-press",
      @wire_v3.Modifier::PressStyle(Some(0.94), None, None),
      theme,
    ),
    render_host_card(
      "Hover Tilt",
      "interaction:card_c:hovered → rotation 0° → -2.5°",
      "card-tilt",
      @wire_v3.Modifier::HoverStyle(None, None, None, Some(-2.5)),
      theme,
    ),
  ]
  let cards_section = @wire_v3.column(
    key="sec-host-cards",
    modifiers=[@wire_v3.Modifier::Gap(8.0)],
    children=[
      section_header(
        "Phase D · 零脚本 HostVar 交互卡片（悬停 / 按压实时驱动）",
        theme,
      ),
      if compact {
        @wire_v3.column(
          key="cards-compact",
          modifiers=[@wire_v3.Modifier::Gap(10.0)],
          children=host_cards,
        )
      } else {
        @wire_v3.row(
          key="cards-wide",
          modifiers=[@wire_v3.Modifier::Gap(12.0)],
          children=host_cards,
        )
      },
    ],
  )

  // 3. Phase B / C-1 · Kanban Drag & Drop (Todo / Done)
  let cols = [
    render_kanban_column(TaskCol::Todo, "待办", model.tasks, theme),
    render_kanban_column(TaskCol::Done, "已完成", model.tasks, theme),
  ]
  let kanban_section = @wire_v3.column(
    key="sec-kanban",
    modifiers=[@wire_v3.Modifier::Gap(8.0)],
    children=[
      section_header(
        "Phase B / C-1 · 拖拽看板 + 快捷操作菜单", theme,
      ),
      if compact {
        @wire_v3.column(
          key="kanban-compact",
          modifiers=[@wire_v3.Modifier::Gap(12.0)],
          children=cols,
        )
      } else {
        @wire_v3.row(
          key="kanban-wide",
          modifiers=[
            @wire_v3.Modifier::Gap(14.0),
            @wire_v3.Modifier::AlignItems(@wire_v3.Align::Start),
          ],
          children=cols,
        )
      },
    ],
  )

  // 4. Reorderable Priority Queue (5 items, drag + ↑/↓)
  let prio_nodes : Array[@wire_v3.Node] = []
  let total_prio = model.priority_queue.length()
  for idx, item in model.priority_queue {
    prio_nodes.push(
      @wire_v3.row(
        key="prio:\{item.id}",
        modifiers=[
          @wire_v3.Modifier::Padding(10.0, 12.0, 10.0, 12.0),
          @wire_v3.Modifier::Gap(10.0),
          @wire_v3.Modifier::AlignItems(@wire_v3.Align::Center),
          @wire_v3.Modifier::JustifyContent(@wire_v3.Justify::SpaceBetween),
          @wire_v3.Modifier::Background(theme.surface),
          @wire_v3.Modifier::CornerRadius(12.0),
          @wire_v3.Modifier::Border(1.0, theme.border),
          @wire_v3.Modifier::Draggable(item.id),
          @wire_v3.Modifier::DropTarget("reorder_prio:\{item.id}"),
          @wire_v3.Modifier::TestId("prio-\{item.id}"),
        ],
        children=[
          @wire_v3.column(
            modifiers=[
              @wire_v3.Modifier::Flex(1.0),
              @wire_v3.Modifier::Gap(2.0),
            ],
            children=[
              @wire_v3.text(item.title, modifiers=[
                @wire_v3.Modifier::FontSize(13.0),
                @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Semibold),
                @wire_v3.Modifier::Foreground(theme.text_primary),
              ]),
              @wire_v3.text(item.subtitle, modifiers=[
                @wire_v3.Modifier::FontSize(11.0),
                @wire_v3.Modifier::Foreground(theme.text_secondary),
              ]),
            ],
          ),
          @wire_v3.row(
            modifiers=[
              @wire_v3.Modifier::Gap(4.0),
              @wire_v3.Modifier::AlignItems(@wire_v3.Align::Center),
            ],
            children=[
              @wire_v3.text("#\{idx + 1}", modifiers=[
                @wire_v3.Modifier::FontSize(12.0),
                @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Bold),
                @wire_v3.Modifier::Foreground("#2563EB"),
                @wire_v3.Modifier::Padding(0.0, 6.0, 0.0, 0.0),
              ]),
              @wire_v3.button(
                "↑",
                action="prio_up:\{item.id}",
                disabled=idx == 0,
                modifiers=[
                  @wire_v3.Modifier::Padding(4.0, 8.0, 4.0, 8.0),
                  @wire_v3.Modifier::CornerRadius(6.0),
                  @wire_v3.Modifier::Background(theme.surface_subtle),
                  @wire_v3.Modifier::Foreground(theme.text_primary),
                  @wire_v3.Modifier::TestId("prio-up-\{item.id}"),
                ],
              ),
              @wire_v3.button(
                "↓",
                action="prio_down:\{item.id}",
                disabled=idx == total_prio - 1,
                modifiers=[
                  @wire_v3.Modifier::Padding(4.0, 8.0, 4.0, 8.0),
                  @wire_v3.Modifier::CornerRadius(6.0),
                  @wire_v3.Modifier::Background(theme.surface_subtle),
                  @wire_v3.Modifier::Foreground(theme.text_primary),
                  @wire_v3.Modifier::TestId("prio-down-\{item.id}"),
                ],
              ),
              @wire_v3.text("⋮⋮", modifiers=[
                @wire_v3.Modifier::FontSize(14.0),
                @wire_v3.Modifier::Foreground(theme.text_secondary),
                @wire_v3.Modifier::Padding(0.0, 2.0, 0.0, 4.0),
              ]),
            ],
          ),
        ],
      ),
    )
  }
  let prio_section = @wire_v3.column(
    key="sec-priority",
    modifiers=[@wire_v3.Modifier::Gap(8.0)],
    children=[
      section_header(
        "可拖拽排序列表 · 拖动行或点击 ↑/↓ 即时重排", theme,
      ),
      @wire_v3.column(
        key="prio-list",
        modifiers=[@wire_v3.Modifier::Gap(6.0)],
        children=prio_nodes,
      ),
    ],
  )

  // 5. Phase C-2 · Overlays
  let overlay_section = @wire_v3.column(
    key="sec-overlays",
    modifiers=[@wire_v3.Modifier::Gap(8.0)],
    children=[
      section_header(
        "Phase C-2 · Sheet / Popover / NavigationStack 顶层浮层独占", theme,
      ),
      @wire_v3.wrap(modifiers=[@wire_v3.Modifier::Gap(8.0)], children=[
        @wire_v3.button("打开 Sheet", action="open_sheet:modal", modifiers=[
          @wire_v3.Modifier::Padding(8.0, 14.0, 8.0, 14.0),
          @wire_v3.Modifier::CornerRadius(8.0),
          @wire_v3.Modifier::Background(theme.surface),
          @wire_v3.Modifier::Foreground(theme.text_primary),
          @wire_v3.Modifier::Border(1.0, theme.border),
          @wire_v3.Modifier::TestId("btn-sheet"),
        ]),
        @wire_v3.button("打开 Fullscreen", action="open_sheet:fullscreen", modifiers=[
          @wire_v3.Modifier::Padding(8.0, 14.0, 8.0, 14.0),
          @wire_v3.Modifier::CornerRadius(8.0),
          @wire_v3.Modifier::Background(theme.surface),
          @wire_v3.Modifier::Foreground(theme.text_primary),
          @wire_v3.Modifier::Border(1.0, theme.border),
          @wire_v3.Modifier::TestId("btn-fullscreen"),
        ]),
        @wire_v3.button("打开 Popover", action="open_popover", modifiers=[
          @wire_v3.Modifier::Padding(8.0, 14.0, 8.0, 14.0),
          @wire_v3.Modifier::CornerRadius(8.0),
          @wire_v3.Modifier::Background(theme.surface),
          @wire_v3.Modifier::Foreground(theme.text_primary),
          @wire_v3.Modifier::Border(1.0, theme.border),
          @wire_v3.Modifier::TestId("btn-popover"),
        ]),
        @wire_v3.button("Push 导航页", action="nav_push", modifiers=[
          @wire_v3.Modifier::Padding(8.0, 14.0, 8.0, 14.0),
          @wire_v3.Modifier::CornerRadius(8.0),
          @wire_v3.Modifier::Background("#2563EB"),
          @wire_v3.Modifier::Foreground("#FFFFFF"),
          @wire_v3.Modifier::TestId("btn-nav-push"),
        ]),
      ]),
    ],
  )

  let root_children : Array[@wire_v3.Node] = [
    hero_section, cards_section, kanban_section, prio_section, overlay_section,
  ]
  for m in render_overlay_modals(model, theme) {
    root_children.push(m)
  }

  @wire_v3.column(
    key="v2-studio-root",
    modifiers=[
      @wire_v3.Modifier::Gap(18.0),
      @wire_v3.Modifier::Padding(4.0, 0.0, 24.0, 0.0),
    ],
    children=root_children,
  )
}

///|
fn swap_priority(
  list : Array[PriorityItem],
  from_idx : Int32,
  to_idx : Int32,
) -> Array[PriorityItem] {
  if from_idx < 0 ||
    to_idx < 0 ||
    from_idx >= list.length() ||
    to_idx >= list.length() ||
    from_idx == to_idx {
    return list
  }
  let next = list.copy()
  let item = next.remove(from_idx)
  next.insert(to_idx, item)
  next
}

///|
fn update_studio(
  event : StudioEvent,
  model : StudioModel,
) -> @core.UpdateResult[StudioModel, StudioEvent] {
  match event {
    TapHero => @core.pure({ ..model, hero_taps: model.hero_taps + 1, })
    ToggleWebGL => @core.pure({ ..model, webgl_enabled: !model.webgl_enabled, })
    CycleShader => {
      let next = if model.shader_id == "liquid_aurora" {
        "prism_grid"
      } else {
        "liquid_aurora"
      }
      @core.pure({ ..model, shader_id: next, })
    }
    MoveTask(id, col) =>
      @core.pure({
        ..model,
        tasks: model.tasks.map(fn(t) {
          if t.id == id {
            { ..t, col, }
          } else {
            t
          }
        }),
      })
    ToggleTask(id) =>
      @core.pure({
        ..model,
        tasks: model.tasks.map(fn(t) {
          if t.id == id {
            let next_col = match t.col {
              Todo => TaskCol::Done
              Done => TaskCol::Todo
            }
            { ..t, col: next_col, }
          } else {
            t
          }
        }),
      })
    DeleteTask(id) =>
      @core.pure({ ..model, tasks: model.tasks.filter(fn(t) { t.id != id }), })
    MovePriorityUp(id) => {
      let mut idx = -1
      for i, item in model.priority_queue {
        if item.id == id {
          idx = i
        }
      }
      @core.pure({
        ..model,
        priority_queue: swap_priority(model.priority_queue, idx, idx - 1),
      })
    }
    MovePriorityDown(id) => {
      let mut idx = -1
      for i, item in model.priority_queue {
        if item.id == id {
          idx = i
        }
      }
      @core.pure({
        ..model,
        priority_queue: swap_priority(model.priority_queue, idx, idx + 1),
      })
    }
    ReorderPriority(src_id, dst_id) => {
      let mut from_idx = -1
      let mut to_idx = -1
      for i, item in model.priority_queue {
        if item.id == src_id {
          from_idx = i
        }
        if item.id == dst_id {
          to_idx = i
        }
      }
      @core.pure({
        ..model,
        priority_queue: swap_priority(model.priority_queue, from_idx, to_idx),
      })
    }
    OpenSheet(placement) =>
      @core.pure({ ..model, sheet_placement: Some(placement), })
    CloseSheet => @core.pure({ ..model, sheet_placement: None, })
    OpenPopover => @core.pure({ ..model, popover_open: true, })
    ClosePopover => @core.pure({ ..model, popover_open: false, })
    NavPush =>
      @core.pure({ ..model, nav_stack_depth: model.nav_stack_depth + 1, })
    NavPop =>
      @core.pure({
        ..model,
        nav_stack_depth: if model.nav_stack_depth > 0 {
          model.nav_stack_depth - 1
        } else {
          0
        },
      })
    SetProgressPct(v) =>
      @core.pure({ ..model, progress_pct: clamp_int(v, 0, 100), })
    SetOffsetY(v) => @core.pure({ ..model, offset_y: clamp_int(v, 0, 300), })
    SetHoverPct(v) => @core.pure({ ..model, hover_pct: clamp_int(v, 0, 100), })
  }
}

///|
fn decode_studio_event(raw : @json.Json) -> Result[StudioEvent, String] {
  guard raw is Object(obj) else { return Err("expected JSON object") }
  match obj.get("type") {
    Some(String("dengui.action")) =>
      match obj.get("action") {
        Some(String("tap_hero")) => Ok(TapHero)
        Some(String("toggle_webgl")) => Ok(ToggleWebGL)
        Some(String("cycle_shader")) => Ok(CycleShader)
        Some(String("open_sheet:modal")) => Ok(OpenSheet("modal"))
        Some(String("open_sheet:fullscreen")) => Ok(OpenSheet("fullscreen"))
        Some(String("close_sheet")) => Ok(CloseSheet)
        Some(String("open_popover")) => Ok(OpenPopover)
        Some(String("close_popover")) => Ok(ClosePopover)
        Some(String("nav_push")) => Ok(NavPush)
        Some(String("nav_pop")) => Ok(NavPop)
        Some(String(act)) if act.has_prefix("toggle_task:") =>
          Ok(ToggleTask(act[12:].to_owned()))
        Some(String(act)) if act.has_prefix("delete_task:") =>
          Ok(DeleteTask(act[12:].to_owned()))
        Some(String(act)) if act.has_prefix("prio_up:") =>
          Ok(MovePriorityUp(act[8:].to_owned()))
        Some(String(act)) if act.has_prefix("prio_down:") =>
          Ok(MovePriorityDown(act[10:].to_owned()))
        _ => Err("unknown studio action")
      }
    Some(String("dengui.input")) =>
      match (obj.get("action"), obj.get("value")) {
        (Some(String("move_task:todo")), Some(String(id))) =>
          Ok(MoveTask(id, TaskCol::Todo))
        (Some(String("move_task:done")), Some(String(id))) =>
          Ok(MoveTask(id, TaskCol::Done))
        (Some(String("set_progress_pct")), Some(String(val))) =>
          Ok(SetProgressPct(parse_int(val, 20)))
        (Some(String("set_offset_y")), Some(String(val))) =>
          Ok(SetOffsetY(parse_int(val, 40)))
        (Some(String("set_hover_pct")), Some(String(val))) =>
          Ok(SetHoverPct(parse_int(val, 0)))
        (Some(String(act)), Some(String(src_id))) if act.has_prefix(
            "reorder_prio:",
          ) => Ok(ReorderPriority(src_id, act[13:].to_owned()))
        _ => Err("unknown studio input")
      }
    _ => Err("unknown event type")
  }
}

///|
fn studio_view_slices(
  model : StudioModel,
  _env : @core.Environment,
) -> Map[String, @json.Json] {
  {
    "shader_hero": @json.Json::object({
      "preset": @json.Json::string(model.shader_id),
      "taps": @json.Json::number(model.hero_taps.to_double()),
      "webgl_enabled": @json.Json::boolean(model.webgl_enabled),
      "progress": @json.Json::number(model.progress_pct.to_double() / 100.0),
      "offset_y": @json.Json::number(model.offset_y.to_double()),
      "hovered": @json.Json::number(model.hover_pct.to_double() / 100.0),
    }),
  }
}

///|
/// Construct the V3 DengUI Studio showcase replicating legacy `v2-demo`.
pub fn studio_app() -> @v3.App[StudioModel, StudioEvent] {
  @v3.App::new(
    init=fn() {
      @core.pure({
        shader_id: "liquid_aurora",
        webgl_enabled: true,
        hero_taps: 0,
        tasks: default_tasks(),
        priority_queue: default_priority_queue(),
        sheet_placement: None,
        popover_open: false,
        nav_stack_depth: 0,
        progress_pct: 20,
        offset_y: 40,
        hover_pct: 0,
      })
    },
    update=update_studio,
    view=render_studio_view,
    decode_event=decode_studio_event,
    view_slices=studio_view_slices,
  )
}

///|
let shared_app : Ref[@v3.App[StudioModel, StudioEvent]?] = Ref(None)

///|
fn app_instance() -> @v3.App[StudioModel, StudioEvent] {
  match shared_app.val {
    Some(existing) => existing
    None => {
      let created = studio_app()
      shared_app.val = Some(created)
      created
    }
  }
}

///|
#export_name("v3_snapshot")
pub fn v3_snapshot() -> String {
  app_instance().snapshot().to_wire_json().stringify()
}

///|
#export_name("v3_dispatch")
pub fn v3_dispatch(event_json : String) -> String {
  match app_instance().dispatch_json(event_json) {
    Ok(frame) => frame.to_wire_json().stringify()
    Err(msg) =>
      @json.Json::object({ "error": @json.Json::string(msg) }).stringify()
  }
}

///|
#export_name("v3_resolve")
pub fn v3_resolve(effect_id : Int32, result_json : String) -> String {
  app_instance().resolve(effect_id, result_json).to_wire_json().stringify()
}

///|
#export_name("v3_set_env")
pub fn v3_set_env(env_json : String) -> String {
  app_instance().set_env_json(env_json).to_wire_json().stringify()
}

///|
#export_name("v3_reset")
pub fn v3_reset() -> String {
  app_instance().reset().to_wire_json().stringify()
}

///|
#export_name("deng_setup")
pub fn deng_setup() -> Unit {
  ignore(app_instance())
}

///|
#export_name("deng_snapshot")
pub fn deng_snapshot() -> String {
  v3_snapshot()
}

///|
#export_name("deng_dispatch")
pub fn deng_dispatch(event_json : String) -> String {
  v3_dispatch(event_json)
}

///|
#export_name("deng_resolve")
pub fn deng_resolve(effect_id : Int32, result_json : String) -> String {
  v3_resolve(effect_id, result_json)
}

///|
#export_name("deng_set_env")
pub fn deng_set_env(env_json : String) -> String {
  v3_set_env(env_json)
}

///|
#export_name("deng_debug")
pub fn deng_debug(command_json : String) -> String {
  let parsed : Result[@json.Json, @json.ParseError] = Ok(
    @json.parse(command_json),
  ) catch {
    e => Err(e)
  }
  match parsed {
    Ok(Object(obj)) =>
      match obj.get("cmd") {
        Some(String("reset")) => v3_reset()
        _ => v3_snapshot()
      }
    _ => v3_snapshot()
  }
}
