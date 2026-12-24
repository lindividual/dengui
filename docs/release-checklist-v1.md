# DengUI 1.0.0 分平台验收检查单

配合自动化脚本 [`scripts/verify-release-v1.sh`](../scripts/verify-release-v1.sh) 使用：

```sh
./scripts/verify-release-v1.sh all
# 或按平台单独运行：core | web | macos | ios | android | packaging
```

---

## 1. Core 与协议门禁

- [ ] `./scripts/verify-release-v1.sh core` 全部通过（native / js / wasm-gc 编译与单测无警告）
- [ ] 三组 codegen drift 校验通过（`semantic_ui_v1`、`capabilities_v1`、`hybrid_wave slots`）
- [ ] `./scripts/verify_ffi_asan.sh` 10k 次 UTF-16 FFI 往返无内存泄漏或越界
- [ ] 公开 API 变更后已运行 `moon info` 并核对 `pkg.generated.mbti` 与 [`docs/api-freeze-v1.md`](./api-freeze-v1.md) 一致

## 2. Web 平台

### 自动化
- [ ] `./scripts/verify-release-v1.sh web` 全部通过（Wire / Semantic / Gestures / Slots / Expressiveness / Navigation / Icons）
- [ ] `moon run hosts/web/test-interactions.mbtx`（Chrome 粘性分组头、拖拽排序、表格、表单与路由恢复）通过

### 手工与嵌入验收
- [ ] 桌面浏览器（Chrome / Safari / Firefox）打开 `dist/web/reading.html`，验证中文/日文 IME 组合输入不触发误提交、不丢字
- [ ] 纯键盘导航（`Tab` / `Shift+Tab` / `Enter` / `Escape` / 快捷键）焦点环可见，弹窗关闭后焦点正确回落
- [ ] 屏幕阅读器（VoiceOver / NVDA）正确朗读标题、按钮角色、错误提示与状态变化
- [ ] 离线嵌入验收：将 `dengui build web` 产物嵌入一个已有独立前端工程（非 `preview.html`），确认无全局 CSS/JS 冲突且 `CustomSlot` 正常挂载

## 3. macOS 平台

### 自动化
- [ ] `./scripts/verify-release-v1.sh macos` 全部通过（SwiftPM 测试、Release 构建、确认 `DENGUI_DEBUG_PORT` 已剥离、`Info.plist` 与 `codesign` 校验）

### 手工与分发验收
- [ ] 打开 `dist/mac/Reading Journal.app`，验证窗口缩放（紧凑/分栏切换）、深浅色模式与系统字体缩放无截断
- [ ] 验证中文 IME 输入、外接键盘快捷键、VoiceOver 朗读与滚动恢复
- [ ] Developer ID 签名与公证（notarization）后，在另一台 macOS 设备或干净账户下可无警告启动，且覆盖安装新版后本地存储数据完整保留

## 4. iOS / iPadOS 平台（真机必测）

### 自动化
- [ ] `./scripts/verify-release-v1.sh ios` 全部通过（Todo / Chat / Madolumo Register / Reading 模拟器构建与脚手架）
- [ ] 模拟器交互套件（`hosts/ios/catalog-tests.yml` Lists 套件）通过

### 真机专项验收
- [ ] **输入与外接键盘**：iPhone 真机中文拼音/九宫格 IME 组合输入、候选词确认、焦点切换、`submit_label` 与错误态正常；iPad 外接键盘快捷键与 Tab 切换正常
- [ ] **无障碍（VoiceOver）**：开启 VoiceOver 遍历列表、表单、弹窗与 `TableCell` 交互槽位，标签/值/提示朗读准确
- [ ] **生命周期与布局**：横竖屏旋转（含 iPad Split View / Slide Over）、切后台再切回、系统强杀进程冷重启后，路由栈、滚动位置与本地草稿正确恢复
- [ ] **合成器性能追踪**：在 Instruments（Core Animation / Hitches）下抓取真实设备列表滚动与路由转场 trace，无明显掉帧或主线程卡顿
- [ ] **签名分发与覆盖升级**：通过 Xcode Archive / TestFlight 安装旧版本并写入本地状态（含 Keychain 凭证），覆盖升级新版本后状态与 Keychain 数据正常迁移

## 5. Android 平台（真机必测）

### 自动化
- [ ] `./scripts/verify-release-v1.sh android` 全部通过（Gradle 单测、ARM64 Reading / Madolumo Register APK 及 `libdeng_core.so` 校验、外部项目脚手架）
- [ ] 模拟器/真机交互测试 `moon run hosts/android/test-reading.mbtx lists` 通过

### 真机专项验收
- [ ] **输入与外接键盘**：真机 Gboard / 搜狗等 IME 中文组合输入、`TextField` 安全输入与错误提示、外接键盘导航正常
- [ ] **无障碍（TalkBack）**：开启 TalkBack 遍历语义控件、分组与交互表格，焦点顺序与朗读文案正确
- [ ] **生命周期与配置变更**：旋屏、深浅色切换、字体缩放、多窗口分屏，以及开启开发者选项「不保留活动（Don't keep activities）」/ 杀进程冷重启后，状态、路由与滚动位置正常恢复
- [ ] **合成器性能追踪**：使用 Perfetto / `adb shell dumpsys gfxinfo` 采集真机滚动与页面转场帧指标，P95/P99 无严重 jank
- [ ] **签名分发与覆盖升级**：使用正式 Release keystore 签名 AAB/APK，安装旧版写入本地数据与 `AndroidKeyStore` 加密存储，覆盖升级新版后数据读取正常

## 6. CLI 打包与发布验收

- [ ] `./scripts/verify-release-v1.sh packaging` 全部通过（tarball 打包、`.sha256` 校验、`dengui new → test → inspect → build web` 端到端冒烟）
- [ ] 从 GitHub Release 下载发布 tarball 在干净环境解压安装，验证 `dengui dev` 热重载正常
- [ ] 核对 `moon.mod`、`CHANGELOG.md`、`README.md` 版本号已更新至 `1.0.0`
- [ ] 确认 `.github/workflows/ci.yml` 全绿后再打 `v1.0.0` tag 触发 `.github/workflows/release.yml`
