# Dengui semantic protocol v0.1

Dengui 的权威 UI 模型是 **semantic tree**。平台 shell 只镜像这棵树并回传事件；canvas/display-list 是同一模型的一种 raster backend，不是第二套 UI 协议。

目标后端分工：

- semantic backend：todo、chat 等标准控件界面；平台原生控件带来 IME、accessibility、text selection 与系统键盘行为。
- canvas backend：snake 与自定义像素界面；保留 display-list 管线。

## Node 与 identity

每个语义节点有：

- `kind`：`column`、`overlay`、`row`、`scroll`、`text`、`button`、`text-input`、`image`、`spacer`、`shape` 或 `custom:<name>`（wire 上使用连字符）。`image` 的 `text` 槽携带宿主导入资源的名字（Apple 上为 bundle/asset 名），宿主按 fill/crop 渲染进节点盒；无法解析时显示占位符。`shape` 是矢量图形：`text` 槽携带 SVG path data（`d` 属性，M/L/H/V/C/Q/Z），按 `shape-viewport`（默认 24）方形 authoring viewport 等比 aspect-fit 进节点盒并在未占满轴上居中，不做非等比拉伸；`color` prop 填充
- `key`：reconciliation identity；同层 keyed 节点按 `(key, kind)` 匹配，可移动复用
- `test-id`：testing/automation 稳定标识，不参与 reconciliation
- `semantic-role`：语义角色，供 agent 与 accessibility 共用
- `accessibility-label` / `accessibility-hint`：面向 assistive tooling 与自动化
- `semantic-state`：业务状态投影，如 `selected`、`disabled`、`loading`
- `props`：尺寸、颜色、placeholder、value、focused、anchor-bottom、edge padding、layout weight、min/max/fraction size、offset、scroll-axis 等渲染/编辑/布局属性；`backdrop-blur` 与 `fade-transition` 是呈现提示，backend 可用平台材质/原生 transition 实现，不能改变语义状态
- `events`：`click`、`input`、`submit`、`hover`、`scroll`

`key` 与 `test-id` 不得混用：`key` 可随局部列表结构调整，`test-id` 必须跨重构稳定。

`shape` 的 path number grammar 遵循 SVG：sign、decimal、exponent，以及无分隔符的隐式 number boundary（例如 `10-5` 是 `10` 与 `-5`，`1.99.9` 是 `1.99` 与 `.9`）。backend 不得把非法或截断的 path 当作静默成功：允许渲染已成功解析的前缀，但至少应在 host/debug 日志报告 unsupported command、truncated command 或 no renderable verbs。`shape` 默认是 icon/fit 语义：viewport 等比缩放到节点盒能容纳的最大正方形，并在另一轴居中；如果未来需要 fill/stretch，应作为显式 fit-mode prop，而不是改变默认语义。

## Ops wire format

`deng_ops` 返回 JSON object：

```json
{"version":1,"seq":12,"ops":[{"op":"create","id":1,"parent":0,"index":0,"kind":"text","key":"","props":[],"text":"hello","on":[]}]}
```

字段：

- `version`：协议版本，目前为 `1`
- `seq`：进程级单调递增 output commit 序号；canvas frame 与 semantic op batch 共用同一序号空间，shell 完成该 commit 的后端应用/绘制后调用 ack 入口；ack stage 必须如实区分 `mirror_applied`、`raster_draw` 或可被宿主证明的 `presented`
- `ops`：按顺序应用

操作：

- `create`：创建节点。当前 reconciler 对新增兄弟采用 append，再通过 `move` 达到目标顺序。
- `update`：替换 props/text/events；实例 identity 保留，存活事件的 handler id 保持稳定。
- `remove`：递归删除实例，并释放全部 handler id。
- `move`：`{"op":"move","id":1,"parent":0,"index":2}`，把节点移动到目标父节点的目标位置。v0.1 主要用于同父重排；跨父移动按同一字段定义，backend 必须支持。

事件 payload：

- `click`：无 payload
- `input`：完整候选 text，不是增量 key event
- `submit`：无 payload
- `hover`：字符串 `"true"` / `"false"`，分别表示 enter / leave；裸指针坐标只属于 backend hit testing，不进入 `Msg` 层
- `scroll`：十进制数字字符串，表示沿节点 `scroll-axis` 的滚动偏移（host logical units）；无 `scroll-axis` 时是 vertical/y 偏移，`horizontal` 时是 x 偏移。这是位置 readback，不是 controlled prop 或滚动命令；只有节点显式 opt-in 时，canvas 目前在 wheel 改变偏移后合成同一事件（framework/bottom-anchor 自发移动尚未统一上报）；semantic host 在原生 scroller 实际移动后上报，连续滚动可能按帧产生一串位置事实，消费者需要按自身策略合并

## Controlled text input contract v1

文本输入是跨平台最容易分叉的部分。语义树中的 text input 是 controlled component：

1. MoonBit model 中的 value 是权威值。
2. 每次 `input` event 携带完整候选值；update 后 reconciler 下发新的 authoritative `value` prop（在 native backend 中体现为节点 `text`）。
3. backend 必须区分 echo acknowledgement 与 authoritative reset：
   - echo：用户输入先在本地控件可见，同时进入 backend 的 in-flight echo 队列；
   - acknowledgement：收到的 value 等于某个 in-flight echo 时，只确认该 echo（及更早 echo），不得重置用户后续输入；
   - reset/transform：收到的 value 不匹配任何 in-flight echo 时，本地 echo 队列失效，以权威值替换。
4. `submit` 不清空本地文本；清空必须由 model update 产生新的 authoritative empty value。
5. selection/cursor、IME composition/preedit、cut/copy/paste 不进入 v0.1 wire schema：semantic shell 使用平台原生 text editor，因此这些瞬态编辑行为由平台控件拥有。marked text 在提交前不得作为 `input` candidate 发给 MoonBit；若 authoritative reset 与 composition 冲突，reset 不得改写正在组合的 native editor，提交后的完整文本按新的 echo reconcile。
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
