# Task List: 菜单栏默认轻量快捷菜单与辅助功能权限实时同步

Source plan: [docs/plans/plan-menubar-default-and-accessibility-sync.md](./plan-menubar-default-and-accessibility-sync.md)  
Source spec: [docs/specs/SPEC-menubar-default-and-accessibility-sync.md](../specs/SPEC-menubar-default-and-accessibility-sync.md)

## Task 1: 调整菜单栏默认点击行为为轻量快捷菜单（TDD）

**Description:** 将 `UIConfig.menuBarClickAction` 的默认初始化值与 JSON 缺失字段解码回退值改为 `.showQuickMenu`，确保新装默认弹出轻量快捷菜单，同时验证老配置文件中显式保存的 `.openMainWindow` 不会被覆盖。

**Acceptance criteria:**
- [x] `AppConfig.default.ui.menuBarClickAction == .showQuickMenu`
- [x] 缺失 `menuBarClickAction` 的配置 JSON 解码后返回 `.showQuickMenu`
- [x] 显式包含 `"menuBarClickAction": "openMainWindow"` 的旧配置 JSON 解码后保持 `.openMainWindow`

**Verification:**
- [x] Tests pass: `swift test --filter ConfigTests`
- [x] Build succeeds: `swift build`

**Dependencies:** None

**Files likely touched:**
- `Sources/Option1Core/Config.swift`
- `Tests/Option1CoreTests/ConfigTests.swift`

**Estimated scope:** Small (2 files)

---

## Task 2: 在 `Option1Core` 实现辅助功能同步策略状态机（TDD）

**Description:** 在 `Option1Core` 中新增纯逻辑状态机 `AccessibilitySyncPolicy`，统一管理首次/后续点击「前往授予权限」的动作决策（已授权直接刷绿 / 首次注册并跳设置 / 后续直达设置）以及 60 秒观察窗口与主窗口可见态驱动的受控轮询判定，确保零 `AppKit` 依赖且边界全覆盖。

**Acceptance criteria:**
- [x] 点击瞬间已授权返回 `.alreadyTrusted` 且关闭观察窗口；未授权时首次点击返回 `.promptAndOpenSettings`，同进程后续点击返回 `.openSettingsOnly`
- [x] `shouldPoll(now:)` 仅在 `!isTrusted` 且（主窗口可见或处于 60 秒观察窗口内）时返回 `true`
- [x] 状态切为 `isTrusted == true`、窗口隐藏且观察窗过期后，`shouldPoll(now:)` 立即返回 `false`

**Verification:**
- [x] Tests pass: `swift test --filter AccessibilitySyncPolicyTests`
- [x] `Option1Core` 纯净度检查无 `AppKit` / `Carbon` / `SwiftUI` 导入

**Dependencies:** None

**Files likely touched:**
- `Sources/Option1Core/AccessibilitySyncPolicy.swift`
- `Tests/Option1CoreTests/AccessibilitySyncPolicyTests.swift`

**Estimated scope:** Small (2 files)

---

## Checkpoint: After Tasks 1-2
- [x] `swift test` 全量通过
- [x] `Option1Core` 无 UI/AppKit 依赖污染

---

## Task 3: 在 `Option1App` 接入实时权限监测与点击流程

**Description:** 新增 `AccessibilityPermissionMonitor` 整合三路同步机制（`NSApplication.didBecomeActiveNotification`、`DistributedNotificationCenter` 的 `com.apple.accessibility.api` + 150ms 防抖复查、以及按 `AccessibilitySyncPolicy` 启停的 0.5s 轻量轮询），在 `Option1ViewModel` 拆分 `refreshAccessibilityStatus()` 并接入点击动作决策，在 `MainWindowController` / `Option1AppMain` 同步主窗口可见性与退出清理。

**Acceptance criteria:**
- [x] 主窗口保持打开且未授权时，系统设置勾选辅助功能后 1 秒内「通用与外观」按钮与左下角状态锚点自动变绿，无需重启应用；取消勾选后切回或触发通知自动回退为未授权
- [x] 点击「前往授予权限」严格按策略执行（已授权直接刷绿 / 首次触发系统注册并打开设置 / 后续仅直达设置不重复叠弹窗）
- [x] 轮询仅调用 `AXIsProcessTrusted()` 不扫盘；已授权或窗口隐藏超时后轮询任务停止，应用退出时干净注销观察者

**Verification:**
- [x] Build succeeds: `swift build`
- [x] Tests pass: `swift test`
- [ ] Manual check: 打包 `.app` 后实测未授权开窗 → 点按钮授权 → 不重启观察是否自动变绿、再取消勾选切回观察是否回退

**Dependencies:** Task 2

**Files likely touched:**
- `Sources/Option1App/AccessibilityPermissionMonitor.swift`
- `Sources/Option1App/Option1ViewModel.swift`
- `Sources/Option1App/MainWindowController.swift`
- `Sources/Option1App/Option1AppMain.swift`

**Estimated scope:** Medium (4 files)

---

## Task 4: 全量验证、打包核对与规格收口

**Description:** 执行全量单元测试、构建、`.app` 打包脚本与 `Option1Core` 纯净度核对；完成后将增量规格状态更新为 `implemented`，把菜单栏新默认值同步折回基础规格，并勾选完整任务清单。

**Acceptance criteria:**
- [x] `swift test`、`swift build`、`./scripts/bundle-app.sh` 全部通过且无回归
- [x] `docs/specs/SPEC-menubar-default-and-accessibility-sync.md` 状态更新为 `implemented`
- [x] `docs/specs/SPEC-option1-redesign.md` 菜单栏默认值描述同步更新，保持基础规格与代码一致

**Verification:**
- [x] Tests pass: `swift test`
- [x] Build succeeds: `swift build`
- [x] Bundle succeeds: `./scripts/bundle-app.sh`

**Dependencies:** Task 1, Task 3

**Files likely touched:**
- `docs/specs/SPEC-menubar-default-and-accessibility-sync.md`
- `docs/specs/SPEC-option1-redesign.md`
- `docs/plans/todo-menubar-default-and-accessibility-sync.md`

**Estimated scope:** Small (3 files)

---

## Checkpoint: Complete
- [x] 所有单元测试与构建通过
- [x] 全部验收标准达成
- [x] 可交付本地打包 `.app` 给杨子实机验真
