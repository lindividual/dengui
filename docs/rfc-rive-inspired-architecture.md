# RFC: 吸收 Rive 架构精髓的 DengUI 交互与视觉扩展设计

**Status**: Revised Draft（已评审收口：R1/R2 纳入 v0.9–v1.0，R3/R4 划为 Post-1.0 门禁项）  
**Target**: 类型化 `CustomSlot` ViewModel 契约（P0）、独立分包的官方 `rive` 图形岛适配器（P1），以及 Post-1.0 备选的宿主本地表现状态机与稀疏节点内存模型  
**Related Docs**: `docs/adr-host-architecture.md`, `docs/rfc-compose-level-expressiveness.md`, `docs/rfc-host-capabilities.md`, `docs/hybrid-custom-slot.md`, `docs/agent-native-v2.md`

---

## 1. 背景与架构底线

Rive 已从早期的矢量动效工具演进为集 **State Machine、Data Binding（ViewModel）、Layouts、Luau Scripting 与自研 GPU 渲染器（Rive Renderer）** 于一体的跨端交互式图形运行时。

对照 DengUI 当前架构（MoonBit Core + `DGW2` 零 JSON 二进制协议 + Apple/Android/Web 三端原生宿主 + `HostVar` / `ui/gesture.mbt` + `CustomSlot`），DengUI 在**二进制传输、离主线程执行、帧合并与 120 Hz 本地手势绑定**上已自发走通了相似的工程方向；但在**多状态微交互编排、`CustomSlot` 强类型双向数据契约、跨端像素级一致的复杂矢量动效，以及宿主侧节点内存稀疏化**上，仍有明确的高 ROI 吸收空间。

### 明确的非目标与架构红线

1. **不以 Rive（`.riv` Runtime）替代三端原生宿主**
   - DengUI 的核心护城河是 **Semantic UI + 原生控件树**（SwiftUI / Jetpack Compose / HTML），直接继承各平台的文本输入法（IME）、无障碍语义树（VoiceOver / TalkBack / ARIA）、滚动物理与系统交互惯例。
   - 此外，Rive 虽开源 Runtime，但无水印 `.riv` 生产导出受限于 Rive 编辑器与付费计划，不应将框架主渲染层绑定到第三方商业格式。
2. **v1.x–v2.x 不引入 `rive-renderer` 作为主自绘引擎**
   - MIT 开源的 `rive-renderer`（基于 Pixel Local Storage 与矢量羽化）只解决底层 GPU 矢量绘制，不包含布局引擎、文本排版与编辑（HarfBuzz / SheenBidi）、IME、无障碍与系统控件库。将其作为主渲染层等同于重写一套 Flutter/Impeller，违背 DengUI 的演进重心。
   - 仅在未来拓展**无原生控件树平台**（Linux 嵌入式、车机 HMI、游戏内嵌 UI）时，保留通过 `DGW2` 协议对接 `rive-renderer` 作为**可选第 4 端自绘 Host** 的架构通道。
3. **不破坏 Agent-Native 无头确定性验证与 `DGW2` 热路径**
   - 所有新增原语必须满足静态可校验、`dengui inspect` 无头可观测与可仿真、且不引入 120 Hz 跨 FFI 同步回调。

---

## 2. 提案一：宿主本地表现状态机（Host-Local State Machine，Post-1.0 需求门禁项）

### 现状、重叠边界与触发门禁
`ui/gesture.mbt`（`UiGestureBinding` + `UiSpringSnap`）与 `docs/rfc-compose-level-expressiveness.md` 中的 `HostVar` 已支持 120 Hz 宿主本地的连续属性映射（如 `drag.dx -> offset_x`、`scroll.y -> opacity`），而常规 `idle ↔ hover ↔ pressed` 反馈本身已可由 SwiftUI `ButtonStyle`、Compose `interactionSource` 与 CSS `:hover/:active` 原生 120 Hz 处理。

考虑到跨三端实现带瞬时速度继承的可打断弹簧状态机（尤其 Web 端 WAAPI 原生不支持物理弹簧打断，需额外维护 JS 弹簧积分器）及扩充 `DGW2` / `Driver` 的复杂度较高，本提案**不纳入 v1.0 主线**；仅当真实业务中出现 `HostVar` + `UiGestureBinding` 无法覆盖的多阶段微交互（如 `dragging ↔ settling ↔ committed` 复合状态流转）时再启动。

### 设计：声明式受限有限状态机（`UiStateMachine`）
借鉴 Rive State Machine，在 MoonBit `ui/` 中引入轻量级、可静态校验的宿主本地状态机，经 `DGW2` 原生二进制下发至三端宿主，在 UI 线程 120 Hz 本地求值：

```moonbit
// 示意：MoonBit 侧声明宿主本地表现状态机
let card_sm = @ui.state_machine(
  id="card_press",
  initial="idle",
  states=[
    @ui.sm_state("idle", targets=[Scale(1.0), Opacity(1.0), Elevation(2.0)]),
    @ui.sm_state("hover", targets=[Scale(1.02), Elevation(6.0)]),
    @ui.sm_state("pressed", targets=[Scale(0.96), Opacity(0.92), Elevation(1.0)]),
  ],
  transitions=[
    @ui.sm_transition(from="idle", to="hover", on=PointerEnter, curve=Spring(320.0, 28.0)),
    @ui.sm_transition(from="hover", to="idle", on=PointerExit, curve=Spring(280.0, 26.0)),
    @ui.sm_transition(from="hover", to="pressed", on=PointerDown, curve=Spring(500.0, 34.0)),
    @ui.sm_transition(from="idle", to="pressed", on=PointerDown, curve=Spring(500.0, 34.0)),
    @ui.sm_transition(from="pressed", to="idle", on=PointerUp, curve=Spring(340.0, 24.0), emit=Some(@ui.ui_event(OpenCard))),
    @ui.sm_transition(from="pressed", to="idle", on=PointerCancel, curve=Spring(340.0, 24.0)),
  ],
)
```

### 核心约束
- **状态与转移受限**：单节点状态数与转移数设硬上限（例如 `<= 16` 个状态、`<= 32` 条转移），避免图灵完备脚本化，确保三端宿主求值确定、无死循环。
- **可打断过渡**：状态在动画中途被新触发器打断时，宿主保留当前瞬时速度与插值位置，平滑转向新目标（SwiftUI `withAnimation(.spring)` / Compose `Animatable.animateTo` / Web WAAPI 或弹簧积分器）。
- **离散提交边界**：状态机内部状态切换**不触发** MoonBit Core `dispatch`；仅在显式声明 `emit` 的转移完成时向 Core 发送语义事件。

---

## 3. 提案二：Schema 驱动的 `CustomSlot` ViewModel 双向契约

### 现状与缺口
从 `demos/hybrid_wave/` 可以看到，当前使用 `@ui.custom_slot` + 辅助 `view_slices` 时存在两项摩擦：
1. 三端宿主都要手写样板代码解析辅助 slice 的 JSON（Swift `Decodable`、Kotlin `WaveSlice.fromJson`、JS 裸对象读取），并手写字符串拼接 `dispatchJSON("{\"event\":[\"SetPhase\",...]}")`。
2. 缺乏统一的 Schema 真源，容易出现 Core 改了字段名而某一端宿主静默失效的漂移。

### 设计：借鉴 Rive Data Binding 的强类型 Slot ViewModel（P0，近期优先）
结合 DengUI 已有的 `codegen/` 管线，为 `CustomSlot` 引入强类型 **ViewModel 契约**：

- **复用现有 `codegen` 类型体系（禁止另起第 4 套 Schema 语法）**：
  直接复用 `codegen/schema.mbt` 现有的基础类型、枚举与事件模型，扩展支持 `Number` (`f64`)、`Int` (`i64`)、`String`、`Bool`、`Color`、`Enum`、`Trigger`、`List<T>` 及受限嵌套 `Struct`。
- **Schema 驱动三端代码生成**：
  在 Schema 中声明 `slot_view_models`，通过 `dengui codegen --slots` 自动生成：
  - **MoonBit**：强类型 Slice 编码器与入站 Trigger/Event 解码器；
  - **Apple (Swift)** / **Android (Kotlin)** / **Web (JS + `.d.ts`)**：强类型 `ViewModel` 订阅封装与类型安全的 `emit<Trigger>(...)` 方法，彻底消灭手写 `JSONObject` 解析和 `dispatchJSON`。
- **增量补丁渐进收敛**：
  首版辅助 `view_slices` 的 `$values` 字段级增量更新仅针对**扁平标量 / `Enum` / `Trigger`**（收益最高、实现最简）；`List<T>` 与嵌套 `Struct` 保持整块更新，避免过早引入复杂结构 diff。

---

## 4. 提案三：官方标准 `rive` CustomSlot（“交互式图形岛”）

### 定位与收益
现有 `CustomSlot` 要求开发者在 Web（Canvas2D）、Apple（SwiftUI Canvas）和 Android（Compose Canvas）各写一遍绘图与手势代码。将 Rive 封装为 DengUI 的一等标准 `CustomSlot` 能力后：
- 三端 Host 只需实现**一次**通用 Rive 适配器；
- 此后所有品牌动效、引导页、状态驱动仪表盘、复杂微交互图标与游戏化反馈只需交付单一 `.riv` 资产，三端零手绘代码、像素级一致，且连续动画与状态机留在 GPU 120 Hz 本地运行。

### 场景分工矩阵

| 场景类型 | 推荐方案 | 原因 |
| :--- | :--- | :--- |
| 表单、列表、导航、设置、富文本、弹窗 | **DengUI 原生语义 UI** | 保留原生 IME、无障碍树、系统滚动与平台惯例 |
| 算法实时绘图（示波器/K 线）、地图、视频、相机 | **原生 `CustomSlot`** | 强依赖宿主 SDK 或动态算法生成海量采样点 |
| 品牌动效、微交互组件、角色/插画、仪表盘、游戏化反馈 | **官方 `rive` CustomSlot** | 一份 `.riv` 跨三端像素一致，支持骨骼、矢量羽化与本地状态机 |

### MoonBit Core 侧契约（复用 `@ui.custom_slot` + `rfc-host-capabilities.md`）

```moonbit
// 高层封装（底层仍编译为标准 CustomSlot，保持协议极简）
pub fn rive_slot(
  id : String,
  asset : String,          // 资源路径或逻辑 asset key
  slice : String,          // 绑定 ViewModel 的独立辅助 slice 名
  fallback : UiText,       // 无头测试或未启用 Rive 宿主时的降级文本
  artboard? : String,
  state_machine? : String,
  ratio~ : Double = 1.0,
) -> UiNode
```

- **数据流（Core → Rive）**：辅助 `slice` 内的 ViewModel 字段变化时，三端 Rive 适配器自动按字段名写入 Rive Data Binding / State Machine Inputs（`Number / String / Boolean / Color / Enum / Trigger`）。
- **事件流（Rive → Core）**：Rive 内部触发命名 Event / ViewModel Trigger 时，适配器按 `rfc-host-capabilities.md` 统一信封封装，通过 `core.dispatch` 回传 MoonBit Core。
- **独立可选分包红线（禁止进入主宿主核心依赖）**：
  Rive 原生/WASM 运行时会引入数 MB 体积与额外构建依赖，因此必须作为基于提案二（Slot ViewModel）的**可选图形岛适配器之一**（与 Lottie / 原生 Canvas 并列）独立分包，不进入 `hosts/apple`、`hosts/android`、`hosts/web` 核心包与 `scripts/test-quiet.sh` 默认构建链：
  - **Apple**：独立 SwiftPM target `DenguiRive`（依赖 MIT 开源 `rive-ios`，开启 Rive Renderer / Metal）。
  - **Android**：独立 Gradle 模块 `dengui-android-rive`（依赖 MIT 开源 `rive-android`）。
  - **Web**：独立适配器包 `@dengui/rive`（默认 `@rive-app/webgl2`，支持矢量羽化；提供可选轻量模式 `@rive-app/canvas-lite` 以在多实例列表/网格中规避浏览器 WebGL Context 上限）。
- **错误与降级**：
  - 未接入对应可选包的宿主自动渲染 `fallback` 文本；
  - 资产缺失或加载失败通过标准 `CapabilityErrorCode`（`unsupported` / `io_error`）上报，禁止静默吞错或假成功。

---

## 5. 提案四：宿主内存模型稀疏属性化（Sparse Property Storage，Post-1.0 基准门禁项）

### 启发来源
Rive 核心运行时通过“未设置属性不在对象中预留存储空间”显著降低了复杂布局与组件树的内存开销。

### DengUI 侧落地方向与反优化风险
DengUI 的 `DGW2` 二进制线协议已通过 bitflags 实现高传输稀疏度（500 节点全量解码 Apple `0.193 ms` / Android `0.401 ms` / Web `0.262 ms`，百万行虚拟列表仅挂载 24 行），当前并非性能瓶颈。若贸然拆分 `NodeSpec` / `ModifierSpec` 为热结构体 + 按需分配的冷属性包，在三端存在不同反优化风险：

- **Apple (Swift)**：将值类型 `struct` 内联可选字段改为堆分配冷包（`class` / `indirect`）会引入额外 ARC 分配与指针间接访问，可能拖慢解码热路径。
- **Android (ART)**：拆分对象会增加 12–16 B 对象头开销，仅当绝大多数节点完全无冷属性时才净赚。
- **Web (V8)**：按需省略字段可能破坏对象 Hidden Class 单态性，反而降低属性访问速度。

因此本提案**严格实行基准门禁**：先构建 500 / 5,000 节点实测解码耗时与堆内存峰值基线，仅对实测净收益显著的宿主端分端实施，不做一刀切重构。

---

## 6. 未来可选通道：`rive-renderer` 作为第 4 端自绘 Host

若未来 DengUI 拓展至缺乏成熟原生 UI 控件树的目标环境（如 Linux 嵌入式设备、车机仪表/HMI、跨端游戏内 UI），可依托已冻结的 `DGW2` 二进制协议新增一个**独立、可选的自绘 Host**：
- **渲染后端**：MIT 开源 `rive-renderer`（C++，支持 Metal / Vulkan / D3D12 / OpenGL / WebGL2 / WebGPU，具备 PLS 矢量光栅化与 Vector Feathering）；
- **配套补齐层**：布局（Yoga 或 Taffy）+ 文本塑形（HarfBuzz + SheenBidi）+ 窗口/输入/无障碍桥接 + MoonBit Native/C FFI。

该路径与现有 Apple / Android / Web 原生宿主完全正交，不作为当前 v1.x/v2.0 的阻塞项。

---

## 7. Agent-Native 双向协作工作流与无头验证契约

### “代码声明 + 外部视觉资产”双向协作模式
借鉴 Rive 的 agent-native 演进方向（同一份 `.riv` 既能由 Coding Agent 通过 CLI 生成，又能被设计师在编辑器中直接精修并上线），结合 DengUI 已有的无头验证体系，形成清晰的职责解耦：
- **语义与业务层（MoonBit + Coding Agent）**：用纯 MoonBit 声明页面结构、业务状态机、`Slot ViewModel` 契约与 `fallback` 文本，靠 `moon check`、`dengui inspect` 和 headless driver 完成毫秒级闭环校验。
- **视觉与动效层（外部资产 + 设计师 / 视觉 Agent）**：复杂动效、骨骼插画与微交互由设计师在 Rive Editor 中精修，或由视觉 Agent 通过 Rive CLI 生成与迭代，产出独立 `.riv` 文件直接替换上线，无需修改三端宿主代码。
- **解耦边界**：双方只通过提案二定义的强类型 **ViewModel 契约**（属性 + Trigger）对齐，互不踩脚；视觉迭代不破坏业务测试，业务重构也不需要重做动效资产。

### 无头验证与 Conformance 契约
延续 `docs/agent-native-v2.md` 的验证闭环，所有本 RFC 能力均需纳入自动化测试与无头审计：

1. **跨端 Conformance Fixtures**：
   - `testing/conformance/state_machine_v1.json`：覆盖状态转移、条件守卫、打断重入与 `emit` 离散事件语义，接入 MoonBit / Apple / Android / Web 四端回归。
   - `testing/conformance/rive_slot_v1.json`：覆盖 ViewModel 字段绑定映射、Trigger 回传信封、`unsupported` / `io_error` 错误码与 `fallback` 降级行为。
2. **无头审计与仿真（`dengui inspect` / `Driver`）**：
   - `Driver::audit_fields()` 扩展暴露 `state_machines`（状态数、转移合法性、死状态检测）与 `rive_slots`（`asset`、`slice`、`has_fallback`）。
   - 新增 `simulate_state_machine` 命令，支持在无模拟器环境下注入 `PointerEnter / PointerDown / PointerUp` 等触发序列并断言最终状态与回传事件。

---

## 8. 分阶段落地路线图

| 阶段 | 目标窗口 | 核心交付 | 门禁与验证 |
| :--- | :--- | :--- | :--- |
| **R1：类型化 `CustomSlot` ViewModel** | **v0.9 / v1.0（P0，已落地）** | 复用 `codegen/schema.mbt` 新增 `slot_view_models` + `codegen --slots` 三端生成器 + 扁平标量/Enum/Trigger `$values` 增量补丁 | 迁移 `demos/hybrid_wave`（`slot_schema.json`）验证，消除三端手写 JSON 胶水，CI 加 `--check` 防漂移 |
| **R2：官方 `rive` 图形岛适配器** | **v0.9 / v1.0（P1）** | MoonBit `@ui.rive_slot` + 独立可选包（`DenguiRive` / `dengui-android-rive` / `@dengui/rive`）+ `rive_slot_v1.json` | 跨三端 `.riv` 示例验证 120 Hz 本地交互与 `dengui inspect` fallback，不增加主宿主默认依赖 |
| **R3：宿主本地表现状态机** | **Post-1.0（需求门禁）** | `UiStateMachine` + `DGW2` 编码 + 三端执行器 + `state_machine_v1.json` | 需先由真实业务证明 `HostVar` + `UiGestureBinding` 存在明确缺口后再立项 |
| **R4：宿主稀疏内存优化** | **Post-1.0（基准门禁）** | 分端评估 `NodeSpec` / `ModifierSpec` 热冷拆分 | 需先跑 500 / 5,000 节点解码与内存基线，确认无 Swift ARC / ART 对象头 / V8 多态回退 |
