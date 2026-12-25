# Dengui Architecture v3（北极星修订版）：统一原语树、保留树 Diff 与强 AI 验证闭环

> **版本与纠偏说明（2026-12-25）**：本版文档取代并彻底抛弃了早期的“Signal 投影主线”v3 实现（已从仓库删除 `signal/`、`signal_core/`、`demos/v3_counter/` 与旧 Web `SignalStore`/`SignalTree`）。早期实验暴露出核心路线偏差——**将有状态 Signal 图与手动 `BindingScope`/`RowBindingScopes` 生命周期暴露给应用层，反而削弱了纯函数声明式 UI 对强 AI 的友好度**。
>
> 本版回归 Dengui 面向**强 AI 时代**的北极星，并在坚持“MoonBit 纯逻辑核 + 薄原生语义宿主”的前提下，吸收 **Rune UI** 在**纯函数视图、保留树增量 Diff、渲染线程解析弹簧、确定性虚拟时钟与 Agent 验证闭环**上的核心优点。

---

## 1. 背景、旧版包袱与纠偏原则

### 1.1 旧版（v0.9 / v2）真正需要砍掉的 5 处包袱

1. **三套平行 UI 树**：`UiSection.items`（`UiItem`，[`ui/types.mbt`](../ui/types.mbt)）、`UiSection.composition`（靠隐式 `slot: Int32` 引用 `items` 的 `NodeSpec`，[`ui/composition.mbt`](../ui/composition.mbt)），以及 `ui/dynamic` 的独立 14 种 `Kind` 节点（[`ui/dynamic/surface.mbt`](../ui/dynamic/surface.mbt)）。这造成组合布局与 `$lists`/`reorderable`/`grid` 互斥，并迫使校验拆成多套。
2. **高层复合组件下沉到宿主协议**：`Toast`、`Banner`、`Progress`、`Card`、`Metric`、`SearchPicker`、`DataTable`、`Chart` 写死在协议枚举中，导致 Apple / Android / Web 三端重复维护数千行控件渲染与交互代码；AI 想改一个组件必须跨四端改协议。
3. **四端手写编解码与三套重复 patch**：[`ui/codec.mbt`](../ui/codec.mbt)、[`ui/codec_item.mbt`](../ui/codec_item.mbt) 与三端宿主重复维护协议；Apple/Android 同时存在 `applyValuesPatchJSON`、`applyingValuesPatch`/`applyValuesPatch`、`DengSlotStore.applyPatch` 三套实现，且依赖 `.$subtitle`/`$value`/`$error` 魔法后缀；结构一变动就退化为整屏重算与全量解码。
4. **扁平“上帝结构体” `ModifierSpec` 与重复防御校验**：[`ui/modifier.mbt`](../ui/modifier.mbt) 将 25 种异构修饰符拍平为单结构体，丢失代数类型约束；Swift/Kotlin 重复执行 MoonBit [`ui/audit.mbt`](../ui/audit.mbt) 已完成的树深度与合法性校验。
5. **`core` 双轨状态**：[`core/app.mbt`](../core/app.mbt) 同时维护 `view_model`（含 `last_vm_str` 全量序列化比对）、`slices` 与 `mirror=true` 镜像同步，而语义 UI 早已完全运行在 `slices` 上。

### 1.2 为什么修正原 v3 的 Signal 主线

| 维度 | 早期 v3（Signal 图 + `BindingScope` 主线） | 本版 v3（纯函数视图 + 保留树 Diff + 宿主弹簧） |
|---|---|---|
| **应用层心智模型** | 半命令式：需手动建图、`bind_signal`、维护 `BindingScope`/`RowBindingScopes` 并严格按序 `dispose` | **纯函数声明式**：`view(model, env) -> Node`，无 hooks、无订阅图、无手动生命周期 |
| **强 AI 编写可靠性** | 容易漏 `dispose`、搞错跨 `flush` 时序或图所有权 | **极高**：纯数据构建 + 显式 `key` + `memo`，零订阅泄漏可能 |
| **跨边界增量效率** | 靠 `SignalId` 推送增量，但仍需手写 `TreeOp` 同步结构变化 | **自动增量**：MoonBit 内部保留树 Arena 自动完成 `memo` 截断、分类脏位与 keyed LIS Diff，统一输出极简 `TreeOp` |
| **120 Hz 动效与手势** | Signal 图不适合跑 120 Hz 连续插值 | **吸收 Rune 铁律**：MoonBit 只下发目标态 + 解析弹簧参数，宿主渲染线程独立 120 Hz 求值 |
| **时间旅行与无头快照** | 外围挂有状态 `Graph`/`Bindings`/`Scopes`，快照与 `fork` 复杂 | **天然无状态**：任意 `Model + Env` 可直接重算完整 `Node` 树，秒级 `trace_replay` 与 `UiSession::fork` |

### 1.3 面向强 AI 时代的四条核心原则

1. **做薄内核，统一原语树**：宿主只实现 ~10 个无法纯逻辑替代的原生原语（含一等无障碍与系统容器语义）；一切高层复合组件上移为 MoonBit 纯组合函数库。
2. **协议单一事实源**：废掉 `view_model`/`mirror` 双轨，只留 `slices`；废掉三端手写重复 patch，由极小原语树配合统一的保留树 Diff + Keyed Patch（`TreeOp`）解决。
3. **吸收 Rune 的精华，不背全自绘的税**：借用 Rune 的纯函数视图、显式 `key` + `memo`、扁平 Arena 保留树 + 分类脏位、渲染线程解析弹簧、确定性虚拟时钟与命令流回放；同时保留 Dengui 的核心护城河——**把字体塑形、CJK/RTL、原生 IME、系统无障碍与平台滚动惯性交给原生宿主**，局部高定图形走 `CustomSlot`。
4. **把重火力投到“强 AI 基础设施”**：极速无头验证闭环（`UiSession` + 确定性 `trace_replay` + 虚拟时钟 + 语义/无障碍/几何溢出检查）与可插拔的 `Capability`/`CustomSlot` 代码生成边界。

---

## 2. 目标三层架构

```mermaid
flowchart TD
  subgraph L1["Layer 1: 确定性 Core & 纯函数视图 (纯 MoonBit)"]
    E["Event / Dispatch / Env"] --> U["纯函数事务 update(event, model) -> (model, effects)"]
    U --> V["纯函数视图 view(model, env) -> Node (显式 key + memo)"]
    U --> FX["通用 Effect / Sub 通道 (slices 单一出口)"]
    U --> TR["确定性虚拟时钟 & Trace Replay"]
  end

  subgraph L2["Layer 2: 统一原语树、保留树 Diff 与组合组件库 (纯 MoonBit)"]
    COMP["MoonBit 纯组合组件库 (Toast / Banner / Card / Table / Chart / SearchPicker / Progress)"] --> V
    DYN["ui/dynamic (同构受限原语子集 + 可配置 Policy)"] --> V
    V --> ARENA["保留树 Arena + 分类脏位 (PROPS / LAYOUT / CHILDREN) + Keyed LIS Diff"]
    ARENA --> WIRE["Wire v3: 极简 TreeOp 增量流 (+ FullSnapshot 自愈兜底)"]
  end

  subgraph L3["Layer 3: 薄原生宿主与强 AI 基础设施"]
    TREE["薄原语树执行器 (Apple SwiftUI / Android Compose / Web DOM)"]
    SPRING["宿主渲染线程: 解析弹簧轨道 & 原生手势 (120 Hz 零过界)"]
    PRIM["~10 个正交原生原语 (含一等 Semantics / Focus / System Containers)"]
    PLUG["Schema 驱动 Capability & CustomSlot 逃生舱 (含局部 GPU 岛)"]
    AGENT["强 AI 验证闭环: 无头 UiSession / Policy 审计 / 布局几何溢出检测"]
  end

  WIRE --> TREE --> PRIM
  TREE --> SPRING
  FX --> PLUG
  V --> AGENT
  WIRE --> AGENT
```

---

## 3. 统一原语树与薄宿主边界（~10 个正交原语）

宿主**只承担纯逻辑无法替代的平台原语**。边界划分不按视觉复杂度，而按**“平台语义、系统交互与原生能力不可替代性”**：

1. **布局容器**：`Row`、`Column`、`Overlay`、`Wrap`（统一承担间距、对齐、安全区与弹性布局）
2. **文本渲染**：`Text`（含富文本 span、字体/对齐/截断、可选中）
3. **原生输入与焦点**：`Input`（单行/多行/密码/键盘类型/IME 合成保护/提交语义/`disabled`/焦点控制）
4. **虚拟滚动与列表**：`Scroll` / `VirtualList`（分页数据源、sticky header、snap、pull-to-refresh、路由级滚动位置恢复）
5. **媒体与矢量**：`Image` / `Path`（位图缓存、矢量路径，支撑纯 MoonBit 组合图表与图标）
6. **手势与目标态动效容器**：`Gesture` / `Motion`（手势在宿主原生线程跟手响应，松手或达阈值再派发语义事件；`Motion` 接收目标态与弹簧参数）
7. **系统级交互容器**：`Navigation` / `Modal` / `Sheet` / `Popover` / `Menu`（保留平台原生导航栈、跟手阻尼 Sheet 与系统上下文菜单手感）
8. **一等无障碍与语义属性**：`Semantics`（`role`、`label`、`hint`、`value`、`live_region` 播报、焦点顺序）——作为所有原语的一等修饰符直通 VoiceOver / TalkBack / ARIA，防止组合组件退化为无语义容器
9. **逃生舱挂载点**：`CustomSlot`（绑定强类型 slice ViewModel，用于挂载地图、摄像头、Rive 或局部 Metal/WebGPU 自绘岛）

### 上移到 MoonBit 纯组合层的高层组件

`Toast`（布局 + `Motion` + `Semantics(live_region)`）、`Banner`、`Progress`、`Card`、`Metric`、`SearchPicker`、`DataTable`、`Chart`、`EmptyState` 全部移除出宿主协议，改写为 `ui/components/` 中的纯 MoonBit 组合函数：
- 宿主端代码量预计可再削减 **40%–50%**；
- 强 AI 可直接阅读、修改、扩展任何高层组件，并立刻通过 MoonBit 类型检查与无头测试，不再需要同步改动三端宿主协议。

### 代数类型 `Modifier`

废弃 [`ui/modifier.mbt`](../ui/modifier.mbt) 中 25 种字段拍平的大结构体 `ModifierSpec`，重构为紧凑的代数枚举 `Array[Modifier]`（如 `Padding(...)`、`Background(...)`、`Border(...)`、`Opacity(...)`、`Transform(...)`、`Spring(...)`、`Semantics(...)`、`Accessibility(...)`、`Hover(...)`），消除非法字段组合，并支持由单一 Schema 自动生成三端编解码器。

---

## 4. 更新模型：纯函数视图 + 保留树 Diff + 渲染线程弹簧

这是本版吸收 **Rune UI** 精华后最核心的设计取舍——把**离散状态更新**、**增量传输**和**连续 120 Hz 动效**彻底分层解耦：

### 4.1 离散状态更新：纯函数 `view(model, env) -> Node` + `memo`
- 写路径保持 `Core` 的纯函数事务：`dispatch(event) -> (model, effects)`，100% 保留 `trace_replay`、离线测试与并发确定性。
- 视图层保持纯函数 `view(model, env) -> Node`，**同时接收 `Model` 与 `Env`**（消除旧版与早期 v3 中 `Env` 割裂的问题）。
- 吸收 Rune 的 **`memo(key, deps_hash, () => Node)`**：大子树（如长列表单行、侧边栏、复杂图表）可通过显式依赖哈希/版本号实现早退截断（early cutoff），未变化子树在视图构建与 Diff 阶段直接 $O(1)$ 跳过，避免无意义的节点重建与分配。

### 4.2 跨边界增量：MoonBit 保留树 Arena + 分类脏位 Diff
- 不再需要 1,190 行带魔法后缀的反向 `UiLayout` diff，也不再要求业务层手写 `Signal` / `BindingScope` / `TreeOp`。
- 框架在 MoonBit 内部维护一棵扁平 **Arena 保留树**（`RetainedTree`），每个保留节点带稳定 `NodeId`、显式 `key` 与分类脏位（`PROPS` / `LAYOUT` / `CHILDREN`）：
  - **单节点属性变更** → 仅标记 `PROPS`，生成极小的 `UpdateProps(node_id, changed_props)`；
  - **列表增删重排** → 基于显式 `key` 做 LIS 调和，只输出受影响行的 `Mount` / `Move` / `Remove`；
  - **未变 `memo` 子树** → 零遍历、零分配、零 op 输出。
- 解决旧版“500 项屏一动结构就全量重算解码（9.41 ms 击穿 120 Hz 帧预算）”的根因，同时对外维持纯函数声明式 API。

### 4.3 Wire v3 协议：单一事实源与自愈兜底
Wire v3 统一为极薄的 **TreeOp 增量流**（与 `slices` 合并进单一事务信封，废弃 `view_model` / `mirror`）：

```json
{
  "version": 3,
  "rev": 12,
  "ops": [
    { "op": "update_props", "id": 42, "props": { "text": "Count: 1" } },
    { "op": "move", "id": 108, "parent": 10, "index": 0 }
  ],
  "effects": [],
  "sub_ops": [],
  "slices": { "custom_chart": { "...": "..." } }
}
```

- **核心操作集仅 5 个**：`Mount(id, parent, index, node)`、`UpdateProps(id, props)`、`Move(id, parent, index)`、`Remove(id)`、`Reset(tree)`。
- **确定性自愈兜底**：宿主对整批 `ops` 做先预检后提交；若检测到 `rev` 断层或异常错误，宿主可直接请求 `Reset` 全量快照重建，避免树状态永久漂移。
- **编码演进**：初期用单一 Schema 生成的紧凑 JSON 快速打通三端与 Agent 可读调试；热路径验证稳定后，可基于同一 Schema 透明切换紧凑二进制帧（吸收旧版 DGW2 经验），无需改动上层 API。

### 4.4 连续动效与手势：目标态声明 + 宿主渲染线程解析弹簧
- **铁律**：绝不通过 MoonBit Core 或 Wire 边界跑 120 Hz 逐帧插值。
- **吸收 Rune 的解析弹簧轨道（Analytic Spring Tracks）**：
  - MoonBit 侧只声明目标属性与弹簧参数（如 `Modifier::Spring(prop=TranslateY, target=0.0, stiffness=320, damping=28)`），遵守系统 `reduced_motion` 偏好；
  - Apple（CADisplayLink / SwiftUI Spring）、Android（Compose Animatable / Choreographer）、Web（WAAPI / rAF 轨道求值器）在宿主渲染线程独立完成 120 Hz 连续插值，主线程繁忙时动效不掉帧；
  - MoonBit 侧保留同一套纯数学闭式解析弹簧公式（`motion/`），专门供无头虚拟时钟在任意时间戳 $t$ 精确采样位置与速度，保证动效逻辑也可确定性测试。

---

## 5. 强 AI 基础设施（核心护城河）

代码生成越来越廉价，**验证闭环的速度、确定性与覆盖面**才是 Dengui v3 的真正差异化壁垒：

1. **极速无头验证闭环（`UiSession` + 虚拟时钟 + `trace_replay`）**
   - `UiSession` 直接驱动 `Core + RetainedTree`，在毫秒级内执行事件序列、推进虚拟时钟（含定时 Effect 与解析弹簧时间戳）、支持 `fork` 分支探索与完整 `Wire v3` 命令流录制/回放。
   - 所有断言直接作用于统一原语树（节点存在性、文本内容、可访问性角色/标签、焦点链、触发事件），无需启动模拟器。
2. **分层审计：结构硬错误 vs. 可配置 UX Policy**
   - 重构 [`ui/audit.mbt`](../ui/audit.mbt) 与 `ui/dynamic`：树结构完整性、非法 ID、循环引用作为硬错误拦截；节点数量、嵌套深度、对比度、触控热区、无障碍缺失标签改为可配置的 `Policy`（`error` / `warning` / `off`），产出结构化机器可读报告供 AI 自动修复。
3. **补齐无头盲区：低成本真实布局与几何溢出检查**
   - 高层组件上移为 AI 自由组合后，最高频的退化是文字截断、元素重叠、小屏溢出和安全区遮挡——纯逻辑测试看不见真实排版。
   - 基于薄 Web 宿主提供一键无头几何体检（Headless DOM bounding-box 检测溢出、重叠、零尺寸可点击元素、文本截断），作为 CI 与 AI 自检闭环的标准步骤。
4. **可插拔的 `Capability` & `CustomSlot` 代码生成边界**
   - 精简 [`EffectRuntime.swift`](../hosts/apple/EffectRuntime.swift) / [`EffectRuntime.kt`](../hosts/android/dengui-android/src/main/java/ai/dengui/android/EffectRuntime.kt) 为薄异步 Effect/Stream 分发器；
   - 沿用并完善 Schema 驱动的 `dengui codegen --capabilities` 与 `--slots`，让 AI 在严格类型与权限边界内为项目生成原生能力插件和局部自绘岛（含 GPU/Rive），无需修改框架内核。

---

## 6. 现有代码与早期 v3 资产的处置清单

| 模块 / 文件 | 现状 | 本版 v3 处置 |
|---|---|---|
| [`core/app.mbt`](../core/app.mbt) | `view_model` + `slices` + `mirror` 双轨 | **瘦身**：移除 `view_model` / `last_vm_str` / `mirror`，统一为 `slices` + 统一视图事务提交 |
| [`ui/types.mbt`](../ui/types.mbt) + [`ui/composition.mbt`](../ui/composition.mbt) + [`ui/dynamic/surface.mbt`](../ui/dynamic/surface.mbt) | 三套平行 UI 树 | **合并**：统一为唯一递归原语 `Node` 树；`ui/dynamic` 退化为同构受限子集 + `CatalogPolicy` |
| [`ui/modifier.mbt`](../ui/modifier.mbt) | 扁平 25 字段 `ModifierSpec` | **重构**：改为代数枚举 `enum Modifier`（含 `Semantics` 与 `Spring`） |
| [`ui/patch.mbt`](../ui/patch.mbt) | 1,190 行反向 diff + 魔法后缀 | **替换**：改为基于扁平 Arena 保留树 + `memo` + 分类脏位的通用 `RetainedDiff` |
| [`ui/codec.mbt`](../ui/codec.mbt) + [`ui/codec_item.mbt`](../ui/codec_item.mbt) | ~1,912 行手写 JSON 编解码 | **瘦身 / 生成**：收敛为 ~10 原语 + `Modifier` 单一 Schema，由 `codegen` 生成四端代码 |
| [`wire_v3/`](../wire_v3) | 已重写为统一原语树 + 代数 `Modifier` + `RetainedTree` Arena Diff + 5-op Wire v3 | **持续演进**：对接 `Core` 事务、单一 Schema codegen 与无头 `UiSession` |
| [`hosts/web/deng-primitive-tree.js`](../hosts/web/deng-primitive-tree.js) | 新建薄 Web 原语宿主（无 `SignalStore`，支持 5-op 预检、IME 保护、ARIA 语义与 `Reset`） | **已落地首个切片**：补齐真实解析弹簧轨道与无头几何溢出体检，并同步建设 Apple/Android 对端 |
| 旧 `signal/`、`signal_core/`、`demos/v3_counter/`、`deng-signal-*` | 早期 Signal-V3 实验代码 | **已彻底删除**：不再保留旧 V3 路线包袱 |
| 三端宿主 `DengSemanticModels.*` & `EffectRuntime.*` | 三套 `applyValuesPatch` + 上千行特化控件 + 重复校验 | **大幅瘦身（-40%~50%）**：替换为薄原语树执行器 + 通用异步 Effect 分发器 + Schema 插件 |

---

## 7. 分阶段实施路线图

- **Phase 1 — Core 收敛与统一原语树 Schema**
  - 移除 `core` 中 `view_model`/`mirror` 双轨，统一 `slices` 与 `(Model, Env)` 视图输入。
  - 定义统一递归原语 `Node`（~10 原语）、显式 `key`、`memo` 节点与代数类型 `enum Modifier`（含一等 `Semantics` 与 `Spring` 目标态）。
  - 定义单一事实源 Schema（`wire_v3` 协议规范：`Mount` / `UpdateProps` / `Move` / `Remove` / `Reset`）并接入 `codegen`。
  - **验收**：原语树可完整表达现有核心 demo 布局，无 `UiItem`/`NodeSpec`/`ui/dynamic` 分裂。

- **Phase 2 — MoonBit 保留树 Arena 与通用 Diff 引擎**
  - 在纯 MoonBit 中实现扁平 Arena `RetainedTree`、分类脏位（`PROPS` / `LAYOUT` / `CHILDREN`）、`memo` 早退截断与 keyed LIS 列表调和，自动产出 `TreeOp` 增量。
  - 保留 `Reset` 全量快照兜底；接入无头 `UiSession` 与确定性 `trace_replay`。
  - **验收**：500 项列表单行修改与重排仅产出最小 `UpdateProps`/`Move` 增量，零整树重建；原生/JS/Wasm-GC 测试全绿。

- **Phase 3 — 三端薄原语宿主与渲染线程弹簧**
  - 将 Web 端 `deng-signal-tree.js` 重构为薄 `PrimitiveTree`，并同步实现 Apple（SwiftUI）与 Android（Compose）对端薄原语渲染器。
  - 在三端实现宿主侧解析弹簧轨道（120 Hz 零过界）、原生 IME 合成保护与一等 `Semantics`/焦点映射。
  - **验收**：三端通过统一 Wire v3 conformance 套件，支持异常 `rev` 时自动 `Reset` 自愈。

- **Phase 4 — 高层组件上移与旧协议清理**
  - 在 `ui/components/` 用纯 MoonBit 组合原语重建 `Toast`、`Banner`、`Progress`、`Card`、`Metric`、`SearchPicker`、`DataTable`、`Chart`。
  - 迁移现有 demo 至统一原语树，删除三端旧特化控件代码、三套 `applyValuesPatch`、`ui/patch.mbt` 与 `UiItem`/`NodeSpec` 旧代码。
  - **验收**：三端宿主代码总量下降 40%+，现有视觉与无头交互回归全绿。

- **Phase 5 — 强 AI 验证闭环与插件生态收口**
  - 完善 `UiSession` 虚拟时钟（含闭式解析弹簧时间戳采样）、可配置 `Policy` 审计报告，以及基于 Web 宿主的无头布局几何溢出/重叠检测。
  - 收口 `EffectRuntime` 为薄通用通道，固化 `dengui codegen --capabilities` / `--slots` 脚手架与文档。
  - **验收**：AI 修改组合组件可在本地秒级跑完“类型检查 → 无头逻辑与动画回放 → Policy 审计 → 真实 DOM 几何溢出检测”全闭环。
