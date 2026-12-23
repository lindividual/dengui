# RFC: 对齐 SwiftUI / Jetpack Compose 的 UI 表达能力架构草案

**Status**: Draft  
**Target**: `dengui` v2.0 UI Expressiveness & Unified Node Architecture  
**Related Docs**: `docs/adr-host-architecture.md`, `docs/agent-native-v2.md`, `docs/hybrid-custom-slot.md`, `docs/semantic-ui.md`

---

## 1. 目标与架构底线

### 目标
让开发者在 MoonBit 中使用 `dengui` 时，获得与 **SwiftUI / Jetpack Compose 同等上限的 UI 表达能力**——覆盖任意嵌套组合、二维网格与编程式滚动、富文本、多级导航与浮层、物理动画与共享元素转场、系统微交互，以及 Metal / AGSL / WebGL 着色器扩展。

### 三条不可妥协的架构底线
1. **API 范式对标 Compose，渲染落地保持三端真原生**
   - MoonBit 没有宏和 `@ViewBuilder` / `@State` 语法魔法，因此上层采用 **Jetpack Compose / Elm 风格的函数式组件 + Slot API + 链式 Modifier**。
   - 三端宿主依然映射到真正的 **SwiftUI（Apple）**、**Jetpack Compose（Android）** 和 **Web DOM / CSS（Web）**，不做像素级自绘模拟，保留各平台的导航、字体、无障碍与系统手感。
2. **零跨 FFI 同步每帧回调**
   - MoonBit 的单线程异步模型本身不是瓶颈，真正的红线是“在宿主 120Hz（8.3ms）布局或动画帧内同步往返 FFI”。
   - 所有高频连续交互（手势物理、滚动联动、容器几何响应、属性动画插值、Shader uniform 驱动）必须表达为**声明式绑定规则，留在宿主 UI 线程同步求值**；MoonBit Core 负责状态机与离散事件，并逐步移至独立串行线程 / Web Worker。
3. **平滑演进、不破坏既有投资**
   - 保持冻结的 v1.0 6 符号 ABI（`deng_setup` / `deng_snapshot` / `deng_dispatch` / `deng_resolve` / `deng_set_env` / `deng_debug`）及二进制增量出口向后兼容。
   - 现有 `UiScreen` / `UiSection` / `UiItem` 保留为高层语义预设，不要求现有 demo 一次性重写。

---

## 2. 核心升级一：统一节点树（`UiNode` v2）与 Slot API

### 现状瓶颈
当前协议是双层半语义结构：`UiScreen -> UiSection -> 封闭的 UiItem 枚举`，另挂一棵通过整型 `slot` 索引指向 `items` 的 `composition` 树。这带来三个结构限制：
- `Table` 单元格、`Picker` 选项、`Row` 内容区只能填纯 `UiText` 或固定字段，无法嵌入任意子组件（例如表格列里放“头像 + 进度条 + 开关”）。
- `composition` 仅挂在单个 `Section` 上，且手势子树内禁止嵌套 `scroll`/`pager`/`custom`。
- 复杂页面同时维护 `items` 数组与 `composition` 树的心智负担高。

### 新模型：统一可任意嵌套节点树
将布局、视觉、交互控件与容器统一为单一 `UiNode` 树，并引入 **Compose 风格 Slot API**——高层组件不再锁死纯文本字段，而是接收任意 `UiNode` 子树作为槽位：

```moonbit
// 示意：MoonBit 侧 Compose 风格函数式树 + Slot API + 链式 Modifier
pub fn asset_card(asset : Asset, on_open : () -> Event) -> UiNode {
  row(align=Center, gap=12, [
    avatar(asset.icon, size=40),
    column(weight=1, gap=2, [
      rich_text([
        span(asset.symbol, weight=600),
        span(" · " + asset.name, tone=Secondary),
      ], line_limit=1),
      text(asset.subtitle, size=13, tone=Secondary),
    ]),
    column(align=End, gap=2, [
      text(asset.balance_usd, weight=600, monospaced_digit=true),
      badge(asset.change_pct, tone=if asset.up { Positive } else { Destructive }),
    ]),
  ])
  .pad(h=16, v=12)
  .bg(surface_paint())
  .radius(14)
  .matched_id("asset-card-\{asset.id}")
  .on_tap(on_open())
  .context_menu([
    menu_item("Buy", icon=Plus, action=Buy(asset.id)),
    menu_item("Hide", icon=Trash, role=Destructive, action=Hide(asset.id)),
  ])
}
```

### 节点分类收口（统一在一棵 `UiNode` 树内）
- **布局原语**：`Column`、`Row`、`Overlay`（ZStack）、`Wrap`（Flow）、`Grid`、`Spacer`、`Scroll`、`LazyList`、`LazyGrid`、`Pager`、`Refresh`
- **内容原语**：`Text`（支持 `UiText::Rich`）、`Icon`、`Image`、`Graphic`（矢量/图表）、`Progress`、`Divider`
- **交互与输入原语（支持 Slot）**：`Button(content: UiNode)`、`TextField`、`TextArea`、`Toggle(label: UiNode)`、`Slider`、`DatePicker`、`Picker`、`SearchPicker`、`Menu(trigger: UiNode)`、`Table(cells: Array[UiNode])`
- **高层语义预设（纯 MoonBit 组合函数）**：`list_item(leading?, title, subtitle?, trailing?)`、`section_card(header?, footer?, content)`、`banner(...)`——内部直接组装上述原语，零协议特例。
- **宿主扩展原语**：`CustomSlot`（叶子画布，沿用现有 `id` + `slice` + `ratio` + `fallback`）。

---

## 3. 核心升级二：确定性链式 `UiModifier` 与包裹式 Shader Effect

### 确定性 Modifier 顺序
严格对标 Jetpack Compose，Modifier 按**从外到内**的链式列表序列化并依次应用，避免“背景画在 padding 内还是 padding 外”的歧义：

1. 尺寸与布局约束：`size` / `min_size` / `max_size` / `aspect_ratio` / `weight` / `align_self`
2. 间距与安全区：`padding` / `safe_area_inset`
3. 外观与材质：`background` / `gradient` / `material` / `clip(shape)` / `border` / `shadow`
4. 变换与动画：`offset` / `scale` / `rotation` / `opacity` / `animate(curve)` / `transition(...)` / `matched_id(...)`
5. **后期特效（Shader Wrapper）**：`effect(id, uniforms, bindings)`
6. 交互与语义：`on_tap` / `gesture(...)` / `hover_style(...)` / `context_menu(...)` / `swipe_actions(...)` / `draggable` / `drop_target` / `accessibility(...)`

### Metal / AGSL / WebGL Shader 双路径方案
不把着色器代码塞进跨端协议，而是用**“叶子槽位 + 包裹式特效槽位”**完整覆盖 SwiftUI 的图形与着色器能力：

| 场景 | 协议原语 | Apple（SwiftUI） | Android（Compose） | Web |
| :--- | :--- | :--- | :--- | :--- |
| **独立画布 / 粒子 / 3D / 波形** | `CustomSlot(id, slice, ratio)`（已有） | `Canvas` / `TimelineView` / `MTKView` / `ShaderLibrary` | `Canvas` / `AndroidView` / `RuntimeShader` | `<canvas>` / WebGL / WGSL |
| **子树后期滤镜 / 液态玻璃 / 波纹变形** | `Modifier::Effect(id, uniforms, bindings)`（新增） | `.layerEffect` / `.distortionEffect` / `.colorEffect` | `graphicsLayer { renderEffect = ... }`（AGSL，API 33+；低版本降级 blur/tint） | CSS / SVG Filter 或 WebGL 后处理层 |

---

## 4. 核心升级三：宿主响应式变量（Host Reactive Vars）

延续 Phase 3 已落地的 `ui/gesture.mbt`（`UiGestureBinding` + `UiSpringSnap`），将其泛化为统一的**宿主响应式变量系统**，在 UI 线程本地实现 120Hz 联动：

### 宿主数据源（`HostVarSource`）
- `Gesture(id, dx | dy | scale | rotation | velocity_x | velocity_y)`（已有）
- `Scroll(id, offset_x | offset_y | progress)`（滚动驱动视差、吸顶标题缩放/透明）
- `Geometry(id, width | height | min_x | min_y)`（替代同步 `GeometryReader`）
- `Interaction(id, hovered | pressed | focused)`（桌面端悬停反馈、按压缩放）
- `Clock(id, elapsed_sec)`（持续时间线驱动 Shader uniform）

### 绑定表达式（`HostExpr`）
保持受限、可静态校验、零脚本引擎依赖：
- 仿射映射 + 截断：`clamp(input * scale + offset, min, max)`
- 分段线性插值：`interpolate(input, stops: [(x0, y0), (x1, y1), ...])`
- 物理弹簧跟随：`spring(target, stiffness, damping)`

### 目标属性（`HostVarTarget`）
- `OffsetX` / `OffsetY` / `Scale` / `Rotation` / `Opacity` / `CornerRadius` / `BlurRadius` / `ShaderUniform(name)`

### 回传 Core 的时机
仅在**离散状态跃迁**时发送事件回 MoonBit Core（例如手势结束、吸附落位、滚动越过阈值、进入/离开可见区），绝不在拖动或滚动过程中逐帧往返 FFI。

---

## 5. 核心能力对齐矩阵（对标 SwiftUI & Jetpack Compose）

| 能力域 | MoonBit 协议新增原语 | Apple（SwiftUI） | Android（Compose） | Web（DOM/CSS） |
| :--- | :--- | :--- | :--- | :--- |
| **二维懒加载网格** | `LazyGrid(columns: Fixed/Adaptive, spacing)` | `LazyVGrid` / `LazyHGrid` | `LazyVerticalGrid` / `LazyHorizontalGrid` | CSS Grid + 虚拟窗口（`deng-keyed.js` 扩展） |
| **编程式滚动** | `ScrollCommand(target_id, anchor, animated, seq)` | `ScrollViewReader.scrollTo` | `LazyListState.animateScrollToItem` | `scrollIntoView` / 虚拟列表偏移计算 |
| **滚动吸附分页** | `ScrollSnap(Page | Aligned)` | `.scrollTargetBehavior(.viewAligned/.paging)` | `SnapFlingBehavior` / `HorizontalPager` | CSS `scroll-snap-type` |
| **富文本排版** | `UiText::Rich(Array[UiTextSpan])` + `line_limit` + `truncation` + `selectable` | `AttributedString` + `.lineLimit` + `.textSelection(.enabled)` | `AnnotatedString` + `maxLines` + `SelectionContainer` | `<span>` / `<a>` 树 + `-webkit-line-clamp` + `user-select` |
| **多级导航栈** | `NavigationStack(path: Array[RouteNode], on_pop)` | `NavigationStack(path:)`（原生侧滑返回） | `NavHost` / 预测性返回手势 | History API + 视图转场 |
| **锚定气泡与全屏浮层** | `Popover(anchor_id, edge, content)`、`FullScreenCover`、`Dialog` | `.popover` / `.fullScreenCover` / `.overlay` | `Popup` / `ModalBottomSheet` / `Dialog` | Popover API / Floating UI 锚定定位 |
| **状态属性动画** | `Modifier::Animate(spring/bezier)`、`Transition(fade/slide/scale)` | `.animation(...)` / `.transition(...)` | `animate*AsState` / `AnimatedVisibility` | CSS Transitions / WAAPI |
| **共享元素转场** | `Modifier::MatchedId(id, group)` | `.matchedGeometryEffect(id:in:)` | `SharedTransitionLayout` + `sharedElement` | View Transitions API（降级为淡入淡出） |
| **系统微交互** | `ContextMenu`、`SwipeActions(leading/trailing)`、`DragSource`/`DropTarget` | `.contextMenu` / `.swipeActions` / `.draggable` / `.dropDestination` | `DropdownMenu` / `SwipeToDismissBox` / `dragAndDropSource` | `contextmenu` / Pointer Swipe / HTML5 DnD |
| **多窗口与检查器** | `Scene(Window | Inspector)`（桌面端可选） | `WindowGroup` / `.inspector` | 大屏双窗格 / `SupportingPaneScaffold` | 侧边抽屉 / 弹出面板降级 |

---

## 6. 性能与协议底座联动（支撑复杂树的必要前提）

表达能力对齐 SwiftUI / Compose 后，单屏节点数和局部更新频率会显著上升，因此必须与底层性能优化协同推进：

1. **子树 Memo 与稳定 Keyed Diff（MoonBit Core）**
   - 提供 `memo(key, deps_hash, () -> UiNode)`，依赖未变化时直接复用旧节点引用，跳过子树重建与 Diff。
   - 对 `LazyList` / `LazyGrid` 引入 **Keyed List 增量补丁**（`Insert` / `Move` / `Remove` / `Update`），替代整段重传。
2. **`DGW2` 零 JSON 二进制帧 + 全量 `codegen/`**
   - 将当前 `DGW1`（外层二进制、内层 UTF-8 JSON）升级为 `DGW2`（Tag-Length-Value + 字符串表/枚举整型编码），消灭字段名重复和文本扫描。
   - 用 `codegen/` 从单一 Schema 生成三端完整 DTO 与 `DGW2` 编解码器，彻底消掉手写数千行解码模型的维护负担与三端语义漂移。
3. **Core 离主线程化 + 帧合并**
   - 在 Apple（独立 serial `DispatchQueue`/actor）、Android（单线程 `CoroutineDispatcher`）、Web（可选 Web Worker）中运行 MoonBit Core；宿主侧按帧合并（`CADisplayLink` / `Choreographer` / `requestAnimationFrame`）消费最新状态，确保 UI 线程永不被 Core 逻辑阻塞。

---

## 7. 分阶段落地路线图（衔接当前仓库进度）

### Phase A：夯实性能底座 + 补齐最高频表达缺口（衔接 Step 3）
- 完成 **Keyed List Patch**、**通用帧合并** 与 **`DGW2` + 全量 DTO `codegen/`**。
- 在现有语义协议内先落地 3 个 ROI 最高的表达增强：
  1. `UiText::Rich`（行内富文本）+ `line_limit` / `selectable`
  2. 编程式滚动 `scroll_to(id, anchor, animated)`
  3. `LazyGrid`（自适应与固定列二维懒加载网格）

### Phase B：统一节点树（`UiNode` v2）+ Slot API + 链式 Modifier
- 在 MoonBit `ui/` 引入统一 `UiNode` v2、Compose 风格构建器与确定性 `UiModifier` 链。
- 放开 `Button` / `TableCell` / `Row` / `Menu` 的子节点 Slot 能力，同时保留旧 `UiSection`/`UiItem` 为兼容层。

### Phase C：多级导航、浮层与系统微交互
- 落地 `NavigationStack(path)`、`Popover(anchor_id)`、`FullScreenCover`、`ContextMenu`、`SwipeActions`、`Drag & Drop`。
- 补齐声明式 `Animate` / `Transition` 与共享元素 `MatchedId`。

### Phase D：宿主响应式变量（`HostVar`）与包裹式 Shader Effect
- 将现有 `gesture.bindings` 泛化为 `HostVar`（统一覆盖手势、滚动、几何、悬停、时钟）。
- 新增 `Modifier::Effect(shader_id, uniforms, bindings)`，打通 Apple Metal `ShaderLibrary`、Android AGSL `RuntimeShader` 与 Web Filter/WebGL 后期管线。

### 当前落地状态（2026-12）
- **Phase A–D 核心能力**：已全量落地 MoonBit Core 与 Apple / Android / Web 三端宿主。
- **P1 表达力长尾补齐（已完成）**：`UiScrollSnap(Page | Aligned)`、`SafeAreaInset`、`HoverStyle`、`Accessibility` 及 `TableCell` 交互式 Slot（`ui_interactive_slot` / `with_interactive_cell_content` + `UiSession` 自动发现）。
- **P2 跨端 Conformance Fixture（已完成）**：新增 `testing/conformance/expressiveness_v1.json`，覆盖 `HostVar` 表达式求值、Phase B/C/D + P1 节点与交互式 Slot 校验、`NavStack` / `Popover` / `FullScreen` Sheet，并接入 Apple / Android / Web 三端自动回归与 `scripts/test-quiet.sh`。
- **P3 `NodeSpec` / `ModifierSpec` 原生 DGW2 二进制编码（已完成）**：在 `ui/wire_dgw2.mbt` 与 Apple / Android / Web 三端 `DengWireBinary` 中彻底替换 `section.composition`、`button.content`、`row.content`、`menu.content`、`table_row.cell_contents` 上的通用 `BVAL` 编码，改为紧凑位图 + 枚举序号直编直解。
- **P4 Core 离主线程化 + 帧合并（已完成）**：在 Apple（`DengCore(offMainThread: true)` 独立串行 `DispatchQueue` + `@MainActor` 提交 + `awaitCoreIdle()`）、Android（`DengCore(offMainThread = true)` 独立单线程 `CoroutineDispatcher` + `Channel` 串行队列 + `awaitCoreIdle()`）与 Web（`attachDengCoreWorker` + `createWorkerDengCore` 异步 Worker 适配 + `createFrameCoalescer` 帧合批提交）三端落地可选离主线程执行模式，保持既有同步默认路径与全部单测零破坏。
- **Agent-Native 审计闭环（已完成）**：`UiSession::inspect_ui()` 与 `Driver::audit_fields()`（`dengui inspect` / `audit`）已统一暴露 `custom_slots`（含 `has_fallback` / `fallback` / `ratio`）与 `effects`（`id` / `uniforms` / `bindings_count`），并验证 `simulate_host_var` 可经由 `Driver` 直接无头仿真。
- **子树 Memo（已完成）**：新增 `ui/memo.mbt`（`UiMemoCache`、`memo(key, deps_hash, builder)`、`memo_hash_string` / `memo_hash_combine`、`evict` / `prune` / `clear` 及命中统计），依赖哈希未变化时直接复用缓存的 `UiNode` 子树，零协议改动。
- **`codegen/` DGW2 枚举真源收口（已完成）**：在 `ui/protocol/semantic_ui_v1.schema.json` 补齐 10 个 DGW2 二进制枚举表（`DengUiCurve`、`DengUiSheetPlacement`、`DengUiPopoverEdge`、`DengUiNodeKind`、`DengUiNodeAlign`、`DengUiNodeAxis`、`DengUiScrollSnap`、`DengUiModifierCurve`、`DengUiHostSourceKind`、`DengUiA11yRole`），并将 Apple / Android / Web 三端 `DengWireBinary` 中手写的 `srcKinds`、`curves`、`roles`、`kinds`、`aligns` 数组全部切换为直接引用生成的协议枚举。

---

## 8. Agent-Native 可观测性与无头验证契约

`dengui` 区别于 SwiftUI / Jetpack Compose / NitroUI 的核心护城河之一，是 `docs/agent-native-v2.md` 定义的**无头确定性验证体系**（`dengui inspect`、`actions` 发现、`explore` 状态空间 BFS、虚拟时钟 `clock`/`advance`、`flush_storage`/`restart`、`trace_replay`）。所有新增表达能力都必须满足以下 4 条 Agent-Native 契约，避免表达力上升把 UI 变成 Agent 看不见的黑盒：

1. **统一节点树全量可发现与可操作**
   - 任何带交互的节点（包括嵌套在 `TableCell`、`Button`、`Popover`、`NavigationStack` 栈顶页面、`ContextMenu` 或 `SwipeActions` 里的控件）都必须具备稳定语义 `id` 与 `role`。
   - `dengui inspect` 的 `actions`、`control`、`explore` 直接遍历 `UiNode` v2 树，保持带 `rev` 校验的无头触发与状态探索能力不退化。
2. **宿主响应式变量（`HostVar`）可无头仿真**
   - 延续现有 `layout` + `elapsed_ms` 预测动画帧的做法，在 `dengui inspect` 中增加 `simulate_host_var`（如模拟滚动偏移 `scroll.y = 420`、手势位移 `drag.dx = 120` 或视口宽度变化），直接返回绑定表达式计算出的目标属性与应触发的离散事件，无需启动模拟器即可验证交互闭环。
3. **视觉扩展（`CustomSlot` / `Modifier::Effect`）声明式可审计**
   - `CustomSlot` 的 `id`、`slice`、`fallback` 文本，以及 `Modifier::Effect` 的 `shader_id` 与静态 `uniforms` 均对 `inspect` / `explore` 可见；Agent 能自动校验对比度、无障碍 fallback 是否缺失，以及降级路径是否合法。
4. **面向 Coding Agent 的“编译即校验”闭环**
   - 坚持纯 MoonBit Compose 风格函数式树 + 强类型枚举，不做私有 DSL 或 JS 运行时桥接：Coding Agent 写完页面后，通过 `moon check`（毫秒级类型诊断）→ `dengui inspect --script`（无头验证交互、虚拟时钟、多宽度布局与对比度）→ `trace_replay`（确定性回归），形成零模拟器依赖的端到端开发闭环。
