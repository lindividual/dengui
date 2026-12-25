# Dengui Architecture v3 演进路线与 Signal 更新模型评估（RFC）

> 本文档固化面向**强 AI 时代**的 Dengui v3 目标架构、当前更新模式剖析、Signal 模式评估，以及可分阶段落地的演进路线图。

---

## 1. 背景与设计目标

经过 v2 精简（移除 DGW2 二进制协议、`codec_wire`、`inline_content` 与旧版 v0.8 codegen 后），Dengui 已具备优秀的纯函数底座与跨端验证能力，但仍存在 **5 处结构性包袱**：

1. **三套平行 UI 树**：`UiSection.items`（`UiItem`，见 [`ui/types.mbt`](../ui/types.mbt)）、`UiSection.composition`（`NodeSpec` 靠隐式 `slot: Int32` 下标引用 `items`，见 [`ui/composition.mbt`](../ui/composition.mbt)），以及 `ui/dynamic` 的 14 种 `Kind` 节点（见 [`ui/dynamic/surface.mbt`](../ui/dynamic/surface.mbt)）。这导致组合布局与 `$lists` / `reorderable` / `grid` 互斥，并迫使校验逻辑拆成 `active` / `passive` / `interactiveSlot` 三套。
2. **四端手写编解码与三套重复 patch**：[`ui/codec.mbt`](../ui/codec.mbt)、[`ui/codec_item.mbt`](../ui/codec_item.mbt)、[`hosts/apple/DengSemanticModels.swift`](../hosts/apple/DengSemanticModels.swift)、[`hosts/android/.../DengSemanticModels.kt`](../hosts/android/dengui-android/src/main/java/ai/dengui/android/DengSemanticModels.kt)、[`hosts/web/deng-semantic.js`](../hosts/web/deng-semantic.js) 重复维护同一协议；Apple / Android 上同时存在 `applyValuesPatchJSON`、`applyingValuesPatch`/`applyValuesPatch`、`DengSlotStore.applyPatch` 三套实现。
3. **高层复合组件下沉到宿主协议**：`Toast`、`Banner`、`Progress`、`SearchPicker`、`DataTable`、`Chart`、`Metric` 等被写死在协议枚举里，导致三端宿主重复实现上千行控件渲染代码。
4. **扁平“上帝结构体” `ModifierSpec` 与四端重复防御性校验**：[`ui/modifier.mbt`](../ui/modifier.mbt) 将 25 种异构修饰符拍平为单个多可选字段结构体，丢失代数类型约束；Swift / Kotlin 重复执行 MoonBit [`ui/audit.mbt`](../ui/audit.mbt) 已完成的树深度/节点数/合法性校验。
5. **`core` 双轨状态**：[`core/app.mbt`](../core/app.mbt) 同时维护 `view_model`（含 `last_vm_str` 全量序列化对比）、`slices` 与 `mirror=true` 镜像同步，而语义 UI 早已完全运行在 `slices` 上。

### 面向强 AI 时代的核心设计原则

| 原则 | 旧假设（防弱模型） | 新原则（放大强 AI） |
|---|---|---|
| **小内核** | 封闭组件白名单（`maxComponents` / 固定枚举） | 极少数**正交原生原语** + 纯 MoonBit 组合组件库 |
| **单一规则** | JSON 协议里塞特例与受限迷你语言（`host_bind` / 魔法后缀 `.$error`） | 统一递归树 + 通用 `SignalId` 绑定 + 可生成的宿主微模块 |
| **确定性验证优先** | 硬编码 UX 拒绝门禁拦死渲染 | 可配置 **Policy（error / warning）** + 毫秒级无头 `UiSession` / `trace_replay` 闭环 |
| **薄运行时 + 强边界** | `EffectRuntime` 内置大而全业务能力 | 稳定的异步 Effect/Stream 通道 + Schema 驱动的项目级 `Capability` / `CustomSlot` 插件 |

---

## 2. 目标三层架构

```mermaid
flowchart TD
  subgraph L1["Layer 1: 确定性 Core (纯 MoonBit)"]
    E["Event / Dispatch"] --> U["纯函数事务 update(event, model)"]
    U --> S["Signal / Computed 脏收集 (epoch)"]
    U --> FX["通用 Effect / Sub 通道"]
    U --> TR["确定性 Trace & Replay"]
  end

  subgraph L2["Layer 2: 统一原语树 + 组合组件库"]
    COMP["MoonBit 组合组件库 (Toast / Banner / Card / Table / Chart / SearchPicker)"] --> NODE["统一递归 Node 树 (属性绑定 SignalId)"]
    DYN["ui/dynamic (同构受限子集)"] --> NODE
    NODE --> WIRE["Wire v3: signals 增量表 + TreeOp 结构指令"]
  end

  subgraph L3["Layer 3: 薄宿主与强 AI 基础设施"]
    STORE["通用 SignalStore (ObservableCell / MutableState / DOM)"]
    PRIM["~10 个原生原语 (Layout/Text/Input/Scroll/Image/Path/Gesture/Motion/Modal/CustomSlot)"]
    PLUG["Schema 驱动 Capability & CustomSlot 插件"]
    HEADLESS["极速无头 UiSession / Driver / Policy Audit"]
  end

  S --> WIRE
  NODE --> HEADLESS
  WIRE --> STORE --> PRIM
  FX --> PLUG
```

### 宿主最小正交原生原语（~10 个）

宿主只负责纯逻辑无法替代的平台原语，其余全部上移为 MoonBit 侧纯组合函数：

1. **布局容器**：`Row`、`Column`、`Overlay`、`Wrap`
2. **文本渲染**：`Text`（含富文本 span、字体/对齐、可选中、可访问语义）
3. **原生输入与焦点**：`Input`（单行/多行/密码/键盘类型/IME 合成/焦点控制）
4. **虚拟滚动与列表**：`Scroll` / `List`（分页数据源、sticky header、snap、pull-to-refresh）
5. **媒体与矢量**：`Image` / `Path`
6. **手势与动效容器**：`Gesture` / `Motion`（含 reduced-motion 遵守）
7. **系统级容器**：`Modal` / `Sheet` / `Popover` / `Navigation`
8. **逃生舱挂载点**：`CustomSlot`（绑定独立的 slice / signal）

`Toast`、`Banner`、`Progress`、`Card`、`Metric`、`SearchPicker`、`DataTable`、`Chart` 等不再作为宿主协议枚举存在，而是 MoonBit 侧可自由组合、可被 AI 直接修改扩展的组件函数。

---

## 3. 更新模式现状剖析与 Signal 模式评估

### 3.1 当前更新模式（混合三段式）

当前 Dengui 并非纯 VDOM，也不是纯 Signal，而是**“TEA 重算 + 反向结构 Diff + 宿主固定槽位 Cell”**的混合模式：

1. **MoonBit Core（TEA / Elm 架构）**：
   - [`core/app.mbt`](../core/app.mbt) 执行 `update(event, model) -> (model, effects)`。
   - [`core/slice.mbt`](../core/slice.mbt) 的 `Slice::select_with_patch` 在 `Model`/`Env` 发生变化时重建整棵 `UiLayout`（[`ui/memo.mbt`](../ui/memo.mbt) 提供手动哈希缓存）。
2. **Wire 边界（反向 Diff 降级）**：
   - [`ui/patch.mbt`](../ui/patch.mbt)（约 1,190 行）对比前后两棵 `UiLayout` 做结构匹配与 LIS 列表 diff，输出 `{ "$values": { ... }, "$lists": [...] }`，若结构不一致则退化为 `Full(Json)`。
   - 依赖大量特例约定：字符串自动展开为 `Literal`、`id.$subtitle` / `id.$value` / `id.$label` / `id.$error` 魔法后缀、`$lists` 仅支持非 `composition` section。
3. **Host 端（局部 Reactive Cell）**：
   - Apple（`@Observable DengSlotCell` + `DengSlotStore`）、Android（Compose `mutableStateOf` + `DengSlotStore`）、Web（`elementSlots` 直接修改 DOM）**已经在终点实现了局部 Signal 更新语义**。
   - 但因为 Wire 语义不够通用，宿主端被迫写死固定字段的 `DengSlotCell`，并维护三份重复的 patch 应用代码。

### 3.2 三种更新模式方案对比

| 维度 | 方案 A：纯可变 Signal 图（SolidJS/MobX 风格） | 方案 B：确定性 Core 事务 + Signal 投影（推荐） | 方案 C：维持现状 TEA + `Slice`/`Memo` |
|---|---|---|---|
| **写路径 / 确定性回放** | 弱（散落可变写操作，破坏 `trace_replay` 与 `UiSession::fork`） | **强**（保持纯函数 `update` 事务边界，完整保留时间旅行与回放） | 强 |
| **细粒度更新开销** | 极低 | **极低**（属性直连 `SignalId`，无反向整树 diff） | 中高（每次重建 `UiLayout` 再反向 diff） |
| **Wire 与宿主复杂度** | 低 | **最低**（通用 `signals` + `TreeOp`，消灭 `ui/patch.mbt` 与 3 套 patch） | 高（1,190 行反向 diff + 魔法后缀 + 3 套 patch） |
| **跨 native/js/wasm-gc 内存安全** | 风险高（闭包订阅生命周期与释放易泄漏） | **安全**（单向 revision epoch，push-pull 无 glitch，易清理） | 安全 |
| **宿主 60fps 交互融合** | 自然 | **统一**（区分 Core-owned / Host-owned Signal 源） | 割裂（另造 `host_bind` 迷你语言） |
| **AI 友好度** | 中（隐式副作用难静态推理） | **高**（写纯函数、读细粒度绑定、无魔法特例） | 中（需理解大量隐式规则） |

### 3.3 推荐方案 B：确定性 Core 事务 + 细粒度 Signal 投影

1. **写路径保持纯事务**：应用状态变更仍然通过 `dispatch(event)` 进入纯函数事务（`Event -> update -> (Model, Effects)`），100% 保留 [`core/debug.mbt`](../core/debug.mbt) 的 `trace_replay`、离线测试和并发安全性。
2. **读 / 派生 / 绑定路径引入轻量 `Signal[T]` / `Computed[T]`**：
   - 约 150–200 行纯 MoonBit 实现的 push-pull 无 glitch 信号图，使用单调 `epoch` 标记脏节点。
   - 统一原语树的属性直接持有静态值或 `SignalId`（例如 `text: Text(Signal(s12))`、`opacity: Signal(s15)`），不再在每次事件后重新构造并 diff 整棵树。
3. **Wire v3 只传输两种增量**：
   - `signals: Map[SignalId, Json]`：本事务中值发生变化的信号（一次性批量刷出）。
   - `ops: Array[TreeOp]`：极少数真正发生节点增删移的结构操作（Mount / Insert / Remove / Move）。
4. **宿主端退化为极薄 `SignalStore`**：
   - Apple / Android / Web 各自只需维护一个通用的 `Map<SignalId, ObservableCell>`（分别对接 `@Observable`、`mutableStateOf`、DOM listener）。
   - 彻底消灭 `DengSlotCell` 固定字段限制、`applyValuesPatchJSON` / `applyingValuesPatch` / `DengSlotStore.applyPatch` 三套重复实现，以及 `.$subtitle` / `.$error` 魔法后缀。
5. **统一 Core-owned 与 Host-owned Signal**：
   - 滚动偏移、手势位移、悬停态、帧时钟作为 Host-owned Signal 注入同一信号模型，逐步替代 [`ui/host_var.mbt`](../ui/host_var.mbt) 中割裂的 `host_bind` JSON 表达式语言。

---

## 4. v2 → v3 模块映射与删减清单

| 模块 / 文件 | 现状 | v3 处置 |
|---|---|---|
| [`core/app.mbt`](../core/app.mbt) | `view_model` + `slices` + `mirror` 双轨 | **瘦身**：删除 `view_model` / `last_vm_str` / `mirror`，统一到 `slices` + `signals` 事务提交 |
| [`core/slice.mbt`](../core/slice.mbt) | `Slice::select_with_patch` 全树重建 + 外部 diff | **演进**：保留用于粗粒度 slice / `CustomSlot`，主 UI 接入轻量 `Signal` / `Computed` |
| [`ui/types.mbt`](../ui/types.mbt) + [`ui/composition.mbt`](../ui/composition.mbt) | `UiItem` 列表 + `NodeSpec`（`slot` 下标）双树 | **合并**：统一为唯一递归 `Node` 原语树；高层控件迁入纯 MoonBit 组件库 |
| [`ui/dynamic/surface.mbt`](../ui/dynamic/surface.mbt) | 独立 14 种 `Kind` 节点与硬上限 | **收敛**：直接以统一 `Node` 原语树为受限子集，硬限制转为可配置 `CatalogPolicy` |
| [`ui/modifier.mbt`](../ui/modifier.mbt) | 扁平 `ModifierSpec` 大结构体 | **重构**：改为代数类型 `enum Modifier`（紧凑、无非法字段组合、易 codegen） |
| [`ui/patch.mbt`](../ui/patch.mbt) | 1,190 行反向 diff + `$values` / `$lists` | **大幅删减**：被 `signals` 脏收集与通用 `TreeOp` 取代 |
| [`ui/codec.mbt`](../ui/codec.mbt) + [`ui/codec_item.mbt`](../ui/codec_item.mbt) | ~1,912 行手写 JSON 编解码 | **瘦身 / 生成**：仅保留最小原语树 schema，由 `codegen` 单一事实源生成 |
| [`ui/audit.mbt`](../ui/audit.mbt) | 硬性拒绝式审计 | **演进**：拆分为结构安全（硬错误）与 UX Policy（可配置 warning/error） |
| [`ui/host_var.mbt`](../ui/host_var.mbt) | 独立 `UiHostExpr` 迷你语言 | **收敛**：逐步并入 Host-owned Signal 绑定 |
| [`hosts/apple/DengSemanticModels.swift`](../hosts/apple/DengSemanticModels.swift) / [`hosts/android/.../DengSemanticModels.kt`](../hosts/android/dengui-android/src/main/java/ai/dengui/android/DengSemanticModels.kt) / [`hosts/web/deng-semantic.js`](../hosts/web/deng-semantic.js) | 三套 `applyValuesPatch` + 重复树校验 + 固定 `DengSlotCell` | **大幅瘦身**：替换为通用 `SignalStore` + 最小原语渲染器；只信任本地 Core，去除重复结构校验 |
| [`hosts/apple/EffectRuntime.swift`](../hosts/apple/EffectRuntime.swift) / [`hosts/android/.../EffectRuntime.kt`](../hosts/android/dengui-android/src/main/java/ai/dengui/android/EffectRuntime.kt) | 内置过多具体业务向能力 | **瘦身**：核心只留通用异步 Effect/Stream 分发器，具体系统能力走 Schema 驱动插件 |

---

## 5. 分阶段实施路线图

- **Phase 1 — Core 收敛与 Signal 内核**
  - 移除 `core` 中 `view_model` / `mirror` 双轨，只留统一增量提交。
  - 在 `core`（或独立轻量包）实现 ~150–200 行无 glitch `Signal[T]` / `Computed[T]` 与事务级脏 `SignalId` 收集。
  - 验收：`trace_replay`、确定性测试、native/js/wasm-gc 零泄漏且覆盖率 ≥ 85%。
- **Phase 2 — 统一原语树与 Wire v3（`signals` + `ops`）**
  - 将 `UiItem` 与 `NodeSpec` 合并为统一递归 `Node` 树，并将 `ModifierSpec` 重构为代数类型 `enum Modifier`。
  - 定义 Wire v3（`signals` 增量表 + `TreeOp`），在三端实现通用 `SignalStore`（替换 `$values` 反向 diff、魔法后缀与三套 `applyValuesPatch`）。
  - 验收：协议代码量显著下降，跨端 conformance 全绿，列表增量与表单高频输入零整树重建。
- **Phase 3 — 高层组件上移与宿主瘦身**
  - 将 `Toast`、`Banner`、`Progress`、`Card`、`Metric`、`SearchPicker`、`DataTable`、`Chart` 迁移为纯 MoonBit 组合组件函数。
  - 删除宿主端重复的结构校验与特化控件实现，仅保留 ~10 个最小正交原语。
  - 验收：三端宿主总代码量再下降 40%+，现有视觉与无头交互回归全绿。
- **Phase 4 — AI 基础设施与插件化收口**
  - `ui/dynamic` 直接复用统一原语树，将硬编码限制转化为可配置 Policy 报告。
  - 精简 `EffectRuntime` 为薄通用通道，完善 Schema 驱动的项目级 `Capability` / `CustomSlot` 脚手架。
  - 逐步用 Host-owned Signal 取代 `host_bind` 迷你语言。
