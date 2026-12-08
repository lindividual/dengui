# Dengui semantic protocol v0.1

Dengui 的权威 UI 模型是 **semantic tree**。平台 shell 只镜像这棵树并回传事件；semantic backend 是唯一产品级后端形态。canvas/display-list 不再是与 semantic 平行的完整应用后端，而是 semantic tree 内部的 raster leaf 表达能力；现有 whole-canvas shell 仅保留为 legacy/reference renderer。

目标分工：

- semantic backend：todo、chat、snake 等完整应用界面；平台原生控件带来 IME、accessibility、text selection 与系统键盘行为。
- raster leaf：snake 棋盘、图表、波形、自定义像素/矢量区域；它只占 semantic tree 中一个有边界的叶子节点。

## Node 与 identity

每个语义节点有：

- `kind`：`column`、`overlay`、`row`、`scroll`、`text`、`button`、`text-input`、`image`、`spacer`、`shape`、`raster` 或 `custom:<name>`（wire 上使用连字符）。`image` 的 `text` 槽携带宿主导入资源的名字（Apple 上为 bundle/asset 名），宿主按 fill/crop 渲染进节点盒；无法解析时显示占位符。`shape` 是矢量图形：`text` 槽携带 SVG path data（`d` 属性，M/L/H/V/C/Q/Z），默认按 `shape-viewport`（默认 24）方形 authoring viewport 渲染；可用 `shape-viewport-size` 指定非方形矩形 authoring viewport。两种形式都等比 aspect-fit 进节点盒并在未占满轴上居中，不做非等比拉伸；`color` prop 填充。`raster` 是 paint-only leaf，结构化绘制 payload 在 op 的 `raster` 字段中携带
- `key`：reconciliation identity；同层 keyed 节点按 `(key, kind)` 匹配，可移动复用
- `test-id`：testing/automation 稳定标识，不参与 reconciliation
- `semantic-role`：语义角色，供 agent 与 accessibility 共用
- `accessibility-label` / `accessibility-hint`：面向 assistive tooling 与自动化
- `semantic-state`：业务状态投影，如 `selected`、`disabled`、`loading`
- `props`：尺寸、颜色、placeholder、value、focused、caret-hidden、anchor-bottom、edge padding、layout weight、min/max/fraction size、offset、scroll-axis 等渲染/编辑/布局属性；`backdrop-blur` 与 `fade-transition` 是呈现提示，backend 可用平台材质/原生 transition 实现，不能改变语义状态
- `events`：`click`、`input`、`submit`、`hover`、`scroll`、`viewport`

`key` 与 `test-id` 不得混用：`key` 可随局部列表结构调整，`test-id` 必须跨重构稳定。

`shape` 的 path number grammar 遵循 SVG：sign、decimal、exponent，以及无分隔符的隐式 number boundary（例如 `10-5` 是 `10` 与 `-5`，`1.99.9` 是 `1.99` 与 `.9`）。backend 不得把非法或截断的 path 当作静默成功：允许渲染已成功解析的前缀，但至少应在 host/debug 日志报告 unsupported command、truncated command 或 no renderable verbs。`shape` 默认是 icon/fit 语义：viewport（方形或 `shape-viewport-size` 矩形）等比缩放到节点盒能容纳的最大尺寸，并在另一轴居中；如果未来需要 fill/stretch，应作为显式 fit-mode prop，而不是改变默认语义。

## Raster leaf v0

`raster` leaf 用来在 semantic UI 内嵌入自定义高频视觉，而不是重新引入第二个应用后端。边界如下：

- semantic tree 仍拥有节点 identity、layout footprint、accessibility metadata 和 node-level events；
- raster payload 只拥有该叶子矩形内部的像素；v0 不提供 leaf-internal hit testing、text input、focus 或 accessibility subtree；
- leaf 应是叶子节点。backend 可以忽略其子节点；应用不应依赖 raster children；
- `click`/`hover` 等 node-level events 仍可按普通语义节点使用，但坐标细节不进入 v0 事件 payload；
- accessibility 默认是 opaque leaf：用 `accessibility-label`/`hint` 描述整体含义，交互控件应放在 raster leaf 外部。

`create`/`update` 中的 `raster` 字段结构为：

```json
{
  "viewport_width": 375,
  "viewport_height": 375,
  "commands": [
    {"cmd":"rect","x":0,"y":0,"w":375,"h":375,"color":-16777216,"radius":14}
  ]
}
```

`commands` 复用 canvas display-list 的 command vocabulary（`rect`、`text`、`clipPush`、`clipPop`、`shape`），但坐标相对于 leaf 的 authoring viewport，而不是 window。`shape` command 在保留 legacy square `viewport` 字段的同时携带显式 `viewport_width`/`viewport_height`；新宿主优先使用两个显式维度，旧宿主继续读取 legacy `viewport`。backend 将 viewport 等比 aspect-fit 到节点实际矩形并在未占满轴上居中；内容必须 clipped 到节点边界。非 raster 节点的 `raster` 字段为 `null`。

这个字段是结构化协议数据，不是应用手写的 opaque JSON string。MoonBit app 应使用 `@core.raster(...)` 构造 typed `DrawCmd` payload；序列化只发生在 wire boundary。v0 每次 raster 内容变化都会携带完整 payload；不做 command-level delta/compression。只有当测量证明 payload 成为瓶颈时才应引入增量编码，不能为了优化提前增加协议复杂度。

## Ops wire format

`deng_ops` 返回 JSON object：

```json
{"version":1,"seq":12,"input_seq":4,"ops":[{"op":"create","id":1,"parent":0,"index":0,"kind":"text","key":"","props":[],"text":"hello","raster":null,"on":[]}]}
```

字段：

- `version`：协议版本，目前为 `1`
- `seq`：进程级单调递增 output commit 序号；canvas frame 与 semantic op batch 共用同一序号空间，shell 完成该 commit 的后端应用/绘制后调用 ack 入口；ack stage 必须如实区分 `mirror_applied`、`raster_draw` 或可被宿主证明的 `presented`
- `input_seq`：semantic shell 在 render 该 batch 前已接受进 app update 的 `input` event 数量（进程级单调游标）；backend 用它判断本地 echo 是否已经被这个 batch 因果覆盖。旧 producer 可能省略该字段，此时 backend 只能退化为按当前已发送 input 估算
- `ops`：按顺序应用

操作：

- `create`：创建节点。当前 reconciler 对新增兄弟采用 append，再通过 `move` 达到目标顺序。
- `update`：替换 props/text/raster/events；实例 identity 保留，存活事件的 handler id 保持稳定。
- `remove`：递归删除实例，并释放全部 handler id。
- `move`：`{"op":"move","id":1,"parent":0,"index":2}`，把节点移动到目标父节点的目标位置。v0.1 主要用于同父重排；跨父移动按同一字段定义，backend 必须支持。

事件 payload：

- `click`：无 payload
- `input`：完整候选 text，不是增量 key event
- `submit`：无 payload
- `hover`：字符串 `"true"` / `"false"`，分别表示 enter / leave；裸指针坐标只属于 backend hit testing，不进入 `Msg` 层
- `scroll`：十进制数字字符串，表示沿节点 `scroll-axis` 的滚动偏移（host logical units）；无 `scroll-axis` 时是 vertical/y 偏移，`horizontal` 时是 x 偏移。这是位置 readback，不是 controlled prop 或滚动命令；只有节点显式 opt-in 时，canvas 目前在 wheel 改变偏移后合成同一事件（framework/bottom-anchor 自发移动尚未统一上报）；semantic host 在原生 scroller 实际移动后上报，连续滚动可能按帧产生一串位置事实，消费者需要按自身策略合并
- `viewport`：十进制数字字符串，表示 scroll container 可见区域的高度（host logical units）。无论 `scroll-axis` 是 vertical 还是 horizontal，payload 都是高度：horizontal scroll 上报的是交叉轴高度，绝不是主轴宽度；只改变宽度不构成新的 viewport fact。各 host 必须读取可见盒的高度，而不是“滚动轴方向的 viewport 尺寸”类 API（例如 Compose `ScrollState.viewportSize` 在 horizontalScroll 下是宽度）。这是布局几何 readback，不是 controlled size prop；semantic host 在原生布局/resize 后上报，canvas 在 framework layout 完成后排队并在帧接受后应用，避免 render 期间重入更新模型。首次布局前不存在真实 viewport，app 应保留合理的初始估算；未知/非法几何仍需按 `virtual_list` 文档回退。若 app 把该值再用于布局，周边 UI 的几何必须独立于该值的文本/内容尺寸（例如固定高度）；否则 readback 会改变剩余 viewport，下一轮 viewport 又反向改变 readback 尺寸，形成不收敛的逐帧振荡

## Controlled text input contract v1

文本输入是跨平台最容易分叉的部分。语义树中的 text input 是 controlled component：

1. MoonBit model 中的 value 是权威值。
2. 每次 `input` event 携带完整候选值；update 后 reconciler 下发新的 authoritative `value` prop（在 native backend 中体现为节点 `text`）。
3. backend 必须区分 echo acknowledgement 与 authoritative reset。仅凭字符串相等会产生歧义（新输入可能被拒绝后，权威值恰好等于某个旧 echo），因此 echo 必须携带单调递增的本地序号，batch 的 `input_seq` 携带 core 已处理 input 的因果游标：
   - echo：用户输入先在本地控件可见，同时以发送顺序进入 backend 的 in-flight echo 队列；
   - acknowledgement：在序号不超过 batch `input_seq` 的 echo 中取最新者；若 authoritative value 等于该 echo，则确认该 echo（及更早 echo），不得重置用户后续输入，也不得重写本地控件；
   - reset/transform：若最新已处理 echo 不匹配 authoritative value，或 authoritative value 在本地 echo 尚未被该 batch 覆盖时独立变化，本地 echo 队列失效，以权威值替换；
   - 若 batch 没有覆盖任何本地 echo 且 authoritative value 未变化，它不是 rejection 证据，不得清掉 in-flight typing；空的 `ops` batch 仍是有效 sync point，因为输入可能在 pull 前净归零而不产生 text diff。
4. `submit` 不清空本地文本；清空必须由 model update 产生新的 authoritative empty value。
5. selection/cursor 位置、IME composition/preedit、cut/copy/paste 不进入 v0.1 wire schema（caret 是否可见由 `caret-hidden` 呈现属性控制）：semantic shell 使用平台原生 text editor，因此这些瞬态编辑行为由平台控件拥有。marked text 在提交前不得作为 `input` candidate 发给 MoonBit；若 authoritative reset 与 composition 冲突，reset 不得改写正在组合的 native editor，提交后的完整文本按新的 echo reconcile。
6. `focused` prop 是请求态，不是 backend 焦点事实。backend 尝试满足；真实焦点变化通过平台行为或后续 focus event 反映。

## Backend contract

backend 必须：

- 保序应用 ops；
- 对未知 op/kind/prop 忽略而不是崩溃；
- `remove` 递归删除子树；
- `move` 先 detach 再 insert，index clamp 到合法范围；
- handler id 只在其事件仍存在于同一实例时保持有效；实例删除后不得再 dispatch；
- 应用/绘制完一个 batch 后 ack 对应 `seq` 与真实 stage；semantic ack 当前为 `mirror_applied`，canvas ack 当前为 `raster_draw`；两者都不声称 compositor presentation 已完成；`presented` 只能在宿主确有证据时使用；
- 支持 `create` 先于 `remove` 的替换顺序；不同实例 id 保证这不是同一对象。


Canvas host wheel input is two-dimensional at the FFI boundary:
`deng_wheel_xy(x, y, delta_x, delta_y)`. The vertical-only
`deng_wheel(x, y, delta_y)` remains as a compatibility convenience. The
dominant delta chooses scroll-axis ownership. This is an input event, not the semantic `scroll` position fact;
apps still receive the fact only through nodes that opt in with an `on_scroll`
handler.

## Dengui FFI naming note

Canvas 与 semantic 后端共享一个 demo composition root，因此 `deng_key` / `deng_input_focused` 保留给既有 canvas ShellApp 路径；semantic host 使用 `deng_semantic_key` / `deng_semantic_input_focused`，避免同一进程内两个后端争用同一个 C symbol。`deng_ops`、`deng_ui_event`、`deng_dirty` 是 semantic mirror 主路径；canvas 的 `deng_frame`/`deng_tap`/`deng_pointer_move`/… 保持不变。`deng_draw_ack` 现在是两类后端共享的 output-commit acknowledgement：ack 的 `seq` 必须来自本进程 canvas frame 或 semantic op batch 的真实 pull。
