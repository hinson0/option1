# Spec Delta: 菜单栏默认轻量快捷菜单与辅助功能权限实时同步

Status: implemented  
Base Spec: [docs/specs/SPEC.md](./SPEC.md)（V1） / [docs/specs/SPEC-option1-redesign.md](./SPEC-option1-redesign.md)（V2）

## 目标（Objective）

解决 `option1` 当前两处高频体验断层：

1. **菜单栏点击默认值过重**：新装/无本地配置时，点击菜单栏图标默认直接弹出独立主窗口，不如「轻量快捷菜单」轻快顺手；将默认行为调整为「轻量快捷菜单」，同时尊重老用户既有配置。
2. **辅助功能授权后必须重启才变绿**：主窗口保持打开状态下，用户在系统设置中开启或关闭辅助功能权限后，应用不会自动刷新权限状态，导致用户必须退出重开应用才能看到绿色「已授权」状态；同时优化点击「前往授予权限」时系统弹窗与跳转设置页叠加的问题。

## 已确认决策（Confirmed Decisions）

1. **仅修改新装/缺省默认值**：`UIConfig.menuBarClickAction` 的默认值由 `.openMainWindow` 改为 `.showQuickMenu`（轻量快捷菜单）；已有本地配置文件且显式保存了 `openMainWindow` 的老用户配置保持原样，不强制覆写。
2. **不改菜单栏其他交互与启动引导**：快捷菜单内容、右键唤出快捷菜单、首次启动未授权/未配置 API Key 时自动打开主窗口的逻辑均保持不变。
3. **理顺点击动作 + 实时秒绿**：点击「前往授予权限」不再反复叠弹系统提示框与设置页；系统设置里拨开（或关闭）辅助功能开关后，无需重启应用，主窗口「通用与外观」按钮与左下角状态锚点自动实时同步为「已授权」绿色（或回退为未授权）。
4. **保持界面克制**：不在设置页堆叠排查教程文案，也不新增额外向导弹窗。

## 现有行为（Current Behavior）

- **菜单栏默认点击行为**：
  - `Sources/Option1Core/Config.swift`（第 289、308 行）：`UIConfig.init` 默认参数与 `init(from:)` 解码回退值均为 `.openMainWindow`。
  - `Tests/Option1CoreTests/ConfigTests.swift`（第 18 行）：单元测试断言 `AppConfig.default.ui.menuBarClickAction == .openMainWindow`。
  - 相关基础规格：`docs/specs/SPEC-option1-redesign.md` 第 27 行描述「默认点击菜单栏图标打开/激活 `option1` 独立主窗口」。
- **辅助功能权限检测与授权交互**：
  - `Sources/Option1App/Option1ViewModel.swift`（第 131、229–232、453–456 行）：
    - `refreshSystemState()` 仅在初始化、`MainWindowController.showAndActivate()`、`MainWindowView.onAppear` 和 `showQuickStatusMenu()` 这 4 个离散入口调用；主窗口保持打开时无任何监听或轮询。
    - `requestAccessibilityPermission()` 每次点击均无条件连续调用 `promptAccessibilityPermission()` 与 `openAccessibilitySettings()`，导致系统授权弹窗与系统设置窗口同时出现/重叠。
  - `Sources/Option1App/GeneralTabView.swift`（第 14–46 行）与 `Sources/Option1App/MainWindowView.swift`（第 54–65、207–215 行）：两处 UI 均绑定 `viewModel.accessibilityTrusted`，但因上游未刷新而停留在未授权态。

## 新行为（New Behavior）

### 1. 菜单栏图标默认点击行为

- 将 `UIConfig.init` 中 `menuBarClickAction` 的默认值与 `UIConfig.init(from:)` 的缺失字段回退值统一改为 `.showQuickMenu`。
- 当本地 `~/.option1/config.json` 中已存在 `"menuBarClickAction": "openMainWindow"` 时，解码后完整保留 `.openMainWindow`，不做强制迁移。
- 「通用与外观」中的下拉选择器选项仍完整保留「打开主窗口」与「轻量快捷菜单」，用户可随时自由切换并持久化。

### 2. 辅助功能权限点击交互理顺

- 在 `Option1ViewModel` 中拆出轻量的 `refreshAccessibilityStatus()`（仅检查 `AXIsProcessTrusted()`，不反复读盘检测 LaunchAgent plist），`refreshSystemState()` 内部复用该方法并补充刷新 `launchAtLogin`。
- 点击「前往授予权限」（`requestAccessibilityPermission()`）时：
  1. 先立即调用一次 `refreshAccessibilityStatus()`；若此时系统已授权，直接同步变绿并结束，不再弹窗或跳转系统设置。
  2. 若仍未授权：
     - 进程生命周期内**首次**点击时，调用 `promptAccessibilityPermission()` 让 macOS 将 `option1` 自动注册进辅助功能列表，同时短暂触发（或直达）系统设置辅助功能页，避免系统静默吞掉弹窗时点击无反馈；
     - 进程生命周期内**后续再次**点击时，仅直接打开/置前「系统设置 -> 隐私与安全性 -> 辅助功能」，不再重复弹系统提示框。
  3. 同时激活受控的权限同步监测，等待用户拨开开关。

### 3. 辅助功能权限实时自动同步（免重启变绿）

通过三路轻量机制协同同步 `accessibilityTrusted`，兼顾实时性与后台零耗电：

1. **应用激活与窗口聚焦刷新**：监听 `NSApplication.didBecomeActiveNotification`（以及主窗口变为 key window），切回 `option1` 时立即执行 `refreshSystemState()`。
2. **系统辅助功能分布式通知**：监听 `DistributedNotificationCenter.default()` 的 `com.apple.accessibility.api` 通知；收到通知后延迟约 `150ms` 调用 `refreshAccessibilityStatus()`（规避 TCC 通知早于 `AXIsProcessTrusted()` 读数落盘的瞬时竞态）。
3. **受控高频轮询（仅按需运行）**：
   - 仅在 **「主窗口可见且当前 `!accessibilityTrusted`」** 或 **「点击『前往授予权限』后的 60 秒观察窗口内且 `!accessibilityTrusted`」** 时，以 `0.5s` 间隔轮询 `refreshAccessibilityStatus()`。
   - 一旦 `accessibilityTrusted` 变为 `true`、或主窗口关闭/隐藏（且不在授权观察窗口内）、或观察窗口超时，立即停止并释放轮询任务。
   - 常驻后台且已授权（或主窗口隐藏）时，**零轮询、零额外 CPU 唤醒**。

> **macOS 平台现实边界（透明说明）**：对于首次授权或正常关闭后重开开关，上述机制可在不重启应用的前提下秒级自动变绿；但因当前应用采用本地 ad-hoc 签名，若覆盖升级后系统设置里残留旧签名的失效勾选，仍需用户在系统设置中删除旧项重加或重新勾选，一旦系统侧重新生效，应用依然会立刻自动变绿。

## 涉及结构与命令（Structure & Commands）

- **预计改动范围**：
  - `Sources/Option1Core/Config.swift`：调整 `UIConfig.menuBarClickAction` 默认值与解码回退值。
  - `Sources/Option1App/Option1ViewModel.swift`：拆分 `refreshAccessibilityStatus()`、理顺 `requestAccessibilityPermission()`、接入通知监听与受控轮询生命周期。
  - `Sources/Option1App/MainWindowController.swift` / `Sources/Option1App/MainWindowView.swift`：同步主窗口可见状态给权限监测器（窗口显示开启按需轮询、隐藏/关闭停止轮询）。
  - `Tests/Option1CoreTests/ConfigTests.swift`：更新默认值断言并补充旧配置保留测试；如在 `Option1Core` 抽离纯状态轮询/状态机逻辑则同步补测。
- **验证命令**：
  - 单元测试：`swift test`
  - 构建：`swift build`
  - 打包本地验证：`./scripts/bundle-app.sh`

## 验收标准（Success Criteria）

1. `swift test` 与 `swift build` 全部通过，`./scripts/bundle-app.sh` 正常打包。
2. **默认菜单栏行为**：
   - `AppConfig.default.ui.menuBarClickAction == .showQuickMenu`。
   - 缺失 `menuBarClickAction` 字段的 JSON 解码后为 `.showQuickMenu`。
   - 已显式保存 `"menuBarClickAction": "openMainWindow"` 的旧 `config.json` 加载后仍为 `.openMainWindow`（不覆写老配置）。
   - 全新启动（无本地配置文件）点击菜单栏图标默认弹出轻量快捷菜单。
3. **权限实时同步与点击理顺**：
   - 未授权状态下打开主窗口，在「系统设置 -> 隐私与安全性 -> 辅助功能」勾选 `option1` 后，**不退出、不重启应用**，1 秒内「通用与外观 -> 辅助功能权限」自动切换为绿色「已授权」，左侧栏左下角状态锚点同步更新。
   - 已授权状态下在系统设置中取消勾选 `option1`，切回应用或触发系统通知后，状态自动回退为未授权态。
   - 未授权时首次点击「前往授予权限」能顺利引导至系统设置且应用出现在列表中；后续再次点击仅直达系统设置，不再重复叠弹系统授权框；若点击瞬间其实已授权，直接刷绿不弹窗不跳设置。
   - 已授权或主窗口隐藏且超过观察期后，后台无持续轮询任务运行。
4. **回归保护**：
   - 右键点击菜单栏图标仍弹出轻量快捷菜单；用户手动切回「打开主窗口」后左键点击仍正常开关主窗口。
   - 首次启动未授权或未配置 API Key 时自动打开主窗口的逻辑不变。
   - `Option1Core` 仍保持零 `AppKit` / 第三方依赖。

## 边界约束（Boundaries）

继承 [SPEC.md](./SPEC.md) 与 [SPEC-option1-redesign.md](./SPEC-option1-redesign.md) 全部约束，增量补充：

- **始终遵守（Always）**：
  - 仅使用系统原生 `ApplicationServices` / `AppKit` / `Foundation` API，零第三方依赖。
  - 高频轮询只检查辅助功能信任状态，不得每周期读写配置文件或扫描 LaunchAgent plist。
  - 轮询任务与通知观察者须在释放/停止时正确取消与反注册，防止泄漏。
- **先确认再做（Ask First）**：
  - 若实现过程中需要新增任何用户可见文案、提示条或弹窗。
- **严禁做（Never）**：
  - 强行覆盖已有 `config.json` 中老用户的 `menuBarClickAction` 设置；
  - 在应用已授权或无窗口可见的常规后台态保留常驻高频定时器；
  - 尝试绕过或篡改 macOS TCC 权限数据库。

## 暂不纳入（Out of Scope / Deferred）

- **Developer ID 正式签名与公证**：需要付费 Apple Developer 账号，彻底解决覆盖升级后 TCC 签名失效问题留待正式分发阶段。
- **权限异常排查向导 / 一键重启按钮**：本次保持设置页干净，不新增额外引导 UI。
- **快捷菜单条目调整**：本次仅变更默认点击行为，不修改快捷菜单内容结构。

## 待确认问题（Open Questions）

无阻塞性未决问题。仅有一处实现细节供审核确认：

- 首次点击「前往授予权限」时，先调用一次 `AXIsProcessTrustedWithOptions(prompt: true)` 以确保 `option1` 自动注册进系统设置列表，同时打开系统设置；同一次进程生命周期内后续再点则只直接打开系统设置不再重复弹系统框。是否认可这一处理方式？
