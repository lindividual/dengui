# RFC: DengUI 统一宿主设备能力标准（Host Capability Standard v1）

**Status**: Draft (Core 契约与 Conformance 基准已落地)  
**Target**: Apple (SwiftUI) / Android (Jetpack Compose) / Web (Browser DOM) 三端设备能力与插件契约  
**Related Docs**: `docs/adr-host-architecture.md`, `docs/agent-native-v2.md`, `testing/conformance/capabilities_v1.json`

## 1. 背景与目标

`dengui` 已经具备统一的异步跨端通信通道（`Effect[Event]` 一次性请求、`Sub[Event]` 持续事件流、`CustomSlot` 原生画布），但上层设备能力缺少统一的协议规范，导致：
- 各端返回 JSON 形状与错误格式不统一（例如 `http.upload` 三端协议各异）。
- 未注册的插件存在 mock 假成功（如 `HostPlugins.swift` 中的默认登录/相册 stub）。
- 缺少安全存储（Keychain / Keystore）、权限申请与 SSE 流式 HTTP 的标准契约。

本 RFC 定义 **v1 统一能力标准**，不另造新的 RPC 运行时，而是直接在现有 `Effect` / `Sub` / `CustomSlot` 之上收口契约。

## 2. 命名空间与生命周期映射

所有设备能力使用 `domain.action` 命名，并按生命周期归入三类现有原语：

| 生命周期 | 现有原语 | 代表能力 |
| :--- | :--- | :--- |
| 一次性请求/响应 | `Effect[Event]` | `secure_storage.get/set/remove`、`permission.check/request`、`http.request`、`biometrics.auth`、`media.pick`、`share.present` |
| 持续事件流 | `Sub[Event]` | `http.stream`（SSE）、上传/下载进度、`location.watch`、`push.messages`、`deeplink.events` |
| 嵌入原生画布 | `CustomSlot` | WebView、地图、相机预览、视频播放器 |

## 3. 统一响应信封与标准错误码

所有遵循 v1 标准的能力必须返回以下两者之一：

- **成功**：
  ```json
  { "ok": true, "value": { ... } }
  ```
- **失败**：
  ```json
  {
    "ok": false,
    "error": {
      "code": "permission_denied",
      "message": "Camera permission was denied",
      "retryable": false
    }
  }
  ```

固定错误码枚举（`CapabilityErrorCode`）：
- `unsupported`：当前平台或宿主未实现该能力（**禁止**用 fake/mock 成功替代）。
- `permission_denied`：系统或用户拒绝授权。
- `cancelled`：用户主动取消（如关闭相册/系统登录弹窗）。
- `unavailable`：硬件或服务当前不可用（如无生物识别硬件、离线）。
- `timeout`：超出请求时限。
- `invalid_input`：请求参数缺失或非法。
- `io_error`：底层存储、网络或文件系统错误。

## 4. 首批 P0 标准能力契约

### 4.1 `secure_storage.*`（Keychain / Android Keystore / Web 明确降级）
- `secure_storage.get`: `{ "key": "auth_token" }` → `{ "ok": true, "value": { "found": true, "value": "..." } }`（不存在时 `found: false, value: null`）
- `secure_storage.set`: `{ "key": "auth_token", "value": "..." }` → `{ "ok": true, "value": { "saved": true } }`
- `secure_storage.remove`: `{ "key": "auth_token" }` → `{ "ok": true, "value": { "removed": true } }`
- 宿主实现要求：Apple 使用 Keychain（`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`），Android 使用 Keystore 加密存储，Web 未配置安全后端时返回 `unsupported` 而非静默写入明文 `localStorage`。

### 4.2 `permission.*`
- `permission.check`: `{ "permission": "camera" }` → `{ "ok": true, "value": { "status": "granted" | "denied" | "undetermined" | "restricted" } }`
- `permission.request`: `{ "permission": "camera" }` → 同上；若用户拒绝且需引导系统设置，也可配合 `permission_denied` 错误码返回。

### 4.3 `http.stream`（SSE 流式订阅）
- 通过 `Sub[Event]` 启动：`kind = "http.stream"`，`payload = { "url": "...", "method": "GET"|"POST", "headers": {...}, "body"?: "..." }`。
- 流式事件统一使用 `ok` 信封：
  - 文本块：`{ "ok": true, "value": { "event": "message", "data": "...", "id"?: "..." } }`
  - 结束：`{ "ok": true, "value": { "done": true } }`
  - 失败：`{ "ok": false, "error": { "code": "...", "message": "...", "retryable": true } }`

## 5. 落地顺序

1. **阶段 1（已完成）**：`core/capabilities.mbt` + `core/capabilities_test.mbt` + `testing/conformance/capabilities_v1.json`。
2. **阶段 2（已完成：`secure_storage.*`、`permission.*`、`http.stream` 三端信封对齐）**：
   - Apple：`HostPlugins.swift`（`HostCapabilities` + `AppleKeychainStorage` + `PermissionPlugin` + 移除 4 个默认 mock stub，未注入返回 `unsupported`）、`EffectRuntime.swift` 注册完成、`SubscriptionRuntime.swift` 实现 `http.stream`（SSE）；`HostConformanceTests.swift` 已覆盖契约测试。
   - Android：`EffectRuntime.kt` 实现 `AndroidKeyStore` AES/GCM `secure_storage.get/set/remove`、统一信封助手及 `permission.check/request` 默认 `unsupported`；`SubscriptionRuntime.kt` 实现 `http.stream`（OkHttp SSE）。
   - Web：`deng-core.js` 导出 `capabilityOk`/`capabilityError`，`secure_storage.*` 与 `permission.request` 默认返回 `unsupported`（`permission.check` 优先走 `navigator.permissions.query`），`createSubscriptions` 实现 `http.stream`（`fetch` + `AbortController` SSE）；`deng-slots.test.mjs` 已覆盖 `capabilities_v1.json` 契约测试。
3. **阶段 3（已完成：`codegen --capabilities` 三端契约代码生成）**：
   - Schema 单一真相源：`core/capabilities_v1.schema.json`。
   - `codegen/capability_schema.mbt` + `codegen/emit_capabilities.mbt` + `codegen/capability_test.mbt`：自动生成 Swift (`DengCapabilityErrorCode` / `DengCapabilityKinds` / `Deng*Plugin`)、Kotlin (`DengCapabilityErrorCode` / `DengCapabilityKinds` / `Deng*Plugin`) 与 TypeScript (`DENG_CAPABILITY_ERROR_CODES` / `DENG_CAPABILITY_KINDS` / `DengCapabilityEnvelope` / `Deng*Plugin`)。
   - CLI 入口：`scripts/cmd/dengui/main.mbt` 新增 `--capabilities` 标志（支持 `--swift`、`--kotlin`、`--kotlin-package`、`--ts`、`--check`）。
