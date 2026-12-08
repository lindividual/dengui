# 交互协议扩展计划：hover / drag / pinch

原始起点：dengui 的事件协议只有 `click` / `input` / `submit` 三种。当前
hover v0 已落地（见下方状态），drag / pinch 仍没有基建；语义端原生控件
内部处理掉的交互，只有节点显式 opt-in 的手势会穿透到 MoonBit。

本文档是把这三类交互补进 core 的设计。实施顺序：hover → drag → pinch，
每一步都是 core + CanvasApp + 全部宿主一遍过。

## 核心设计决策：协议只定义手势语义，不定义裸指针流

两类后端对指针事件的需求根本不同：

- **canvas 端**什么都要在 MoonBit 里命中测试，需要裸坐标驱动；
- **语义端**原生控件自己处理大部分交互，只有节点显式 opt-in 的
  手势需要穿透到 MoonBit。

因此协议层（`Event` / `Handler` / ops wire）只出现**手势语义**：
hover 状态、drag 增量、pinch 比例。裸坐标只在 canvas 管线内部使用
（`CanvasApp` 命中测试、手势状态机），不出现在 `Msg` 层。语义端用原生
gesture recognizer 组装出同样语义的事件，app 代码两端一致。

这延续现有架构原则：shell 是哑执行者，语义都在 MoonBit——只是这一次
"哑"的程度不同：语义宿主的手势识别器本身吃掉了裸事件流，组装的
手势事件和 canvas 端 MoonBit 状态机组装出的必须同构。

## hover

状态：v0 已落地 core、CanvasApp、semantic event round-trip、macOS/iOS
canvas FFI、Apple semantic、Android Compose、web canvas/DOM 与 debug
`ui_hover`。macOS real-pointer 与 web DOM browser-pointer 验证已通过；
iOS canvas hover、Android hover-capable 输入验证仍未覆盖。drag/pinch 仍未实现。

最简单，用于验证事件通道基建。

- `Event` 新增 `Hover`；`Handler` 需要携带 enter/leave 两态——
  候选编码：`Handler::Bool((Bool) -> Msg)`（true=enter），
  比拆成 `HoverEnter`/`HoverLeave` 两个事件紧凑。
- canvas：`CanvasApp` 新增 `pointer_move(x, y)`，复用 click 的
  deepest-first 命中测试，维护当前 hovered 节点链；移动时 diff
  链，对进出节点分别发 leave/enter。clip 语义与 click 一致
  （滚出视口不可 hover，正如不可见）。
- 语义端：SwiftUI `.onHover`（macOS 有效，iOS 上无鼠标概念——
  iPad 指针除外，可接受空实现）；Compose `pointerInput` 的
  `awaitPointerEventScope` enter/exit；web DOM `mouseenter/leave`。
- FFI：shell 侧新增 `deng_pointer_move`（canvas）或语义端直接
  走 handler id 通道（`sendUIEvent` 现有机制，payload 编码状态）。

## drag

状态机最复杂的一类。关键约束来自 Apple 的 fluid interface 原则
（见 Wei Agent AGENTS.md §8，同样适用于本框架）：

- 内容与手指 1:1 跟随——drag 事件必须是**连续增量流**，不是结束才触发；
- 手势可中断、可改向——状态机必须有 cancel 路径（被滚动容器抢占、
  被系统手势抢占）。

- `Event` 新增 `Drag`；`Handler` 新增类型化变体
  `Handler::Drag((DragEvent) -> Msg)`，其中
  `DragEvent = { phase: Started | Moved | Ended | Cancelled, dx, dy }`
  ——dx/dy 是相对 drag 起点的累计位移，不是逐帧增量（增量可由
  app 自行差分，累计值对"跟随"场景直接可用）。
  不要复用 `Handler::Text` 塞序列化字符串——那是逃避类型系统。
- canvas：`CanvasApp` 内部状态机——pointer down 命中带 drag
  handler 的节点即捕获后续 move 流直至 up/cancel。需要 FFI 新增
  `deng_pointer_down/move/up` 三个入口（tap 语义由 down+up 无移动
  合成，与现有 `deng_tap` 并存一段时间后再决定是否统一）。
- 语义端：SwiftUI `DragGesture`（`.onChanged`/`.onEnded`，translation
  直接是累计位移，与协议同构）；Compose `detectDragGestures`；
  web pointer events + `setPointerCapture`。
- 与滚动的竞争：scroll 容器内的 drag 谁赢，按平台惯例——语义端
  交给原生 gesture 竞争机制（SwiftUI/Compose 内建），canvas 端
  需要协议决策（建议：水平分量占优则 drag 赢，垂直分量占优则
  scroll 赢，阈值 ~10pt 内不裁决）。这条要在实施时写进协议文档。

## pinch

事件通道与 drag 同构，最后做。

- `Event` 新增 `Pinch`；payload 是 scale 相对手势起点的累计比例
  （+可选 rotation，v0 不做）。
- 平台映射：macOS trackpad `magnify(with:)` / SwiftUI
  `MagnifyGesture`；iOS `UIPinchGestureRecognizer` 系；
  Android `detectTransformGestures`；web 注意触控板 pinch 在浏览器里
  映射为 ctrl+wheel（Safari 另有 gesturestart/change/end 非标准事件，
  v0 只用 ctrl+wheel）。
- canvas 端 pinch 没有命中测试歧义：作用于整个 app 或当前
  hover/焦点节点？建议 v0：作用于 pinch 开始时指针位置命中的
  带 pinch handler 的最深节点。

## 与既有工作的关系

- 矢量图形原语（`Kind::Shape`）已完成，是本计划的姊妹工程：
  交互让图形可拖可缩放，图形让交互有对象。两者合起来才撑得起
  "自定义画布类应用"（地图、画板、图表）这条产品线。
- hover/drag 落地后，macOS 点击吞掉事件那类 bug 的测试基建
  （CGEvent 真鼠标注入，`/tmp/dengui-mouse.swift`）应收进 `scripts/`——
  hover 的端到端验证非它不可，debug bridge 的 `ui_tap` 绕过 hit test，
  覆盖不到这条路径。
- 遗留小事：语义宿主里 `spacer` kind 在 Row/Column 中无条件拿
  weight/flex，显式尺寸被覆盖。有了 Shape 之后不再有正当用途踩它，
  但"Spacer 不是固定盒子"这条要写进 protocol 文档，或给 core 加
  固定尺寸的 `Box`/`rect` 节点类型（很轻， Shape 的兄弟）。

## 不在本计划内

- 裸指针流（raw pointer stream）导出给 app：违反"语义不出壳"原则，
  等出现真实需求（画板类压感笔迹）再议，届时更可能走 Custom 节点
  + 平台专用通道。
- 键盘修饰键状态（shift/ctrl 在 click 时的修饰）：正交问题，
  随 keyboard 协议演进单独处理。
- rotation / 三指以上手势 / 压感：v0 不做。
