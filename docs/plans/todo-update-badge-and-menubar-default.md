# Tasks: 4 小时静默更新检查、绿色「新版」提醒与菜单栏默认打开主窗口

配套实施计划：[plan-update-badge-and-menubar-default.md](./plan-update-badge-and-menubar-default.md)

## Task 1: macOS Core — 4 小时自动检查间隔与菜单栏左键默认 `openMainWindow`

**Description:** 将 `Option1Core` 中的默认自动检查更新间隔从 24 小时调整为 4 小时，并将 `UIConfig.menuBarClickAction` 默认值及缺省解码回退改回 `.openMainWindow`（同时保留显式 `.showQuickMenu` 配置），同步更新 `UpdateTests` 和 `ConfigTests`。

**Acceptance criteria:**
- [ ] `UpdateInstallerPlan.defaultCheckInterval` 为 `4 * 60 * 60`（14400 秒），3h59m 不触发、满 4h 触发
- [ ] `UIConfig.default.menuBarClickAction == .openMainWindow`，缺失该字段的旧 JSON 解码为 `.openMainWindow`
- [ ] JSON 中显式写入 `"menuBarClickAction": "showQuickMenu"` 时仍准确解码为 `.showQuickMenu`

**Verification:**
- [ ] Tests pass: `swift test --filter "UpdateTests|ConfigTests"`
- [ ] Build succeeds: `swift build`
- [ ] Manual check: 无（纯 Core 逻辑由单测覆盖）

**Dependencies:** None

**Files likely touched:**
- `Sources/Option1Core/UpdateInstallerPlan.swift`
- `Sources/Option1Core/Config.swift`
- `Tests/Option1CoreTests/UpdateTests.swift`
- `Tests/Option1CoreTests/ConfigTests.swift`

**Estimated scope:** Small: 4 files

---

## Task 2: macOS App — 侧边栏绿色「新版」胶囊、菜单栏下拉绿点、30 分钟唤醒节拍与文案同步

**Description:** 将主窗口侧边栏「通用与外观」右侧的蓝色圆点升级为浅绿底绿字「新版」小胶囊徽章；在菜单栏快捷菜单的「发现新版本 vX.Y.Z…」项前添加绿色圆点图标（不改动顶栏 `⌥1` 图标本体）；将 `AppUpdater` 后台唤醒评估节拍从 1 小时缩短为 30 分钟，并同步通用页文案明确说明每 4 小时静默检查。

**Acceptance criteria:**
- [ ] `MainWindowView` 中 `tab == .general && viewModel.hasAvailableUpdate` 时展示浅绿底绿字 `新版` 胶囊徽章，无更新时不显示
- [ ] `Option1AppMain` 菜单栏快捷菜单的 `发现新版本 …` 项附带非模板绿色圆点图标，点击跳转「通用与外观」页；顶栏 `⌥1` 图标保持原样不加角标
- [ ] `AppUpdater.startScheduledChecks` 每 30 分钟（1800s）醒来评估一次 4 小时窗口；`GeneralTabView` 副标题准确说明每 4 小时静默检查

**Verification:**
- [ ] Tests pass: `swift test`
- [ ] Build succeeds: `swift build`
- [ ] Manual check: 打开主窗口及菜单栏快捷菜单核对深/浅色下「新版」胶囊与绿点样式，以及全新配置下左键点击菜单栏直接打开主窗口

**Dependencies:** Task 1

**Files likely touched:**
- `Sources/Option1App/MainWindowView.swift`
- `Sources/Option1App/Option1AppMain.swift`
- `Sources/Option1App/AppUpdater.swift`
- `Sources/Option1App/GeneralTabView.swift`

**Estimated scope:** Small: 4 files

---

## Checkpoint: After Tasks 1–2（macOS 端验收）
- [ ] `swift test` 全量通过
- [ ] `swift build` 零报错

---

## Task 3: Windows Core — 4 小时自动检查间隔与托盘左键默认 `OpenMainWindow`

**Description:** 将 `Option1.Core` 中的 `UpdateInstallerPlan.DefaultCheckInterval` 从 24 小时调整为 4 小时，并将 `UiConfig.TrayClickAction` 默认值改回 `TrayClickAction.OpenMainWindow`（同时保证缺失字段回退 `OpenMainWindow`、显式 `"showQuickMenu"` 保留），同步更新 `UpdateTests` 和 `ConfigTests`。

**Acceptance criteria:**
- [ ] `UpdateInstallerPlan.DefaultCheckInterval == TimeSpan.FromHours(4)`，3h59m 不触发、满 4h 触发
- [ ] `UiConfig.Default.TrayClickAction == TrayClickAction.OpenMainWindow`，缺失该字段的旧 JSON 解码为 `OpenMainWindow`
- [ ] JSON 中显式写入 `"menuBarClickAction": "showQuickMenu"` 时仍准确解码为 `TrayClickAction.ShowQuickMenu`

**Verification:**
- [ ] Tests pass: `dotnet test windows/tests/Option1.Core.Tests/Option1.Core.Tests.csproj --filter "FullyQualifiedName~UpdateTests|FullyQualifiedName~ConfigTests"`
- [ ] Build succeeds: `dotnet build windows/tests/Option1.Core.Tests/Option1.Core.Tests.csproj`
- [ ] Manual check: 无（纯 Core 逻辑由单测覆盖）

**Dependencies:** None

**Files likely touched:**
- `windows/src/Option1.Core/UpdateInstallerPlan.cs`
- `windows/src/Option1.Core/Config.cs`
- `windows/tests/Option1.Core.Tests/UpdateTests.cs`
- `windows/tests/Option1.Core.Tests/ConfigTests.cs`

**Estimated scope:** Small: 4 files

---

## Task 4: Windows App — 补齐浅绿主题画刷并将侧边栏蓝点升级为绿色「新版」胶囊

**Description:** 在 Windows 主题资源中新增 `StatusGreenSoftBrush`（适配深色与浅色主题），并将 `MainWindow` 左侧边栏「通用与外观」右侧的 `UpdateDot` 蓝点替换为浅绿底绿字的「新版」圆角胶囊徽章（`UpdateBadge`），由 `_vm.HasUpdateAvailable` 驱动显隐。

**Acceptance criteria:**
- [ ] `Option1Theme.xaml` 与 `ThemeManager.cs` 定义并同步切换深/浅色 `StatusGreenSoftBrush`
- [ ] `MainWindow.xaml` 与 `MainWindow.xaml.cs` 在有新版本时于「通用与外观」右侧显示浅绿底绿字 `新版` 胶囊，无新版本时隐藏

**Verification:**
- [ ] Tests pass: `dotnet test windows/tests/Option1.Core.Tests/Option1.Core.Tests.csproj`
- [ ] Build succeeds: `dotnet build windows/src/Option1.App/Option1.App.csproj -p:EnableWindowsTargeting=true`
- [ ] Manual check: 在 Windows 深/浅色主题下查看主窗口侧边栏「新版」胶囊对齐与可读性

**Dependencies:** Task 3

**Files likely touched:**
- `windows/src/Option1.App/Themes/Option1Theme.xaml`
- `windows/src/Option1.App/Themes/ThemeManager.cs`
- `windows/src/Option1.App/Views/MainWindow.xaml`
- `windows/src/Option1.App/Views/MainWindow.xaml.cs`

**Estimated scope:** Small: 4 files

---

## Task 5: Windows App — 托盘菜单绿色更新标识、30 分钟唤醒节拍与通用页文案同步

**Description:** 在 Windows 托盘右键菜单的「发现新版本」项上增加绿色圆点标识（`🟢 发现新版本 …`，保持托盘图标本体干净不加角标），将 `AppUpdater` 后台评估节拍缩短为 30 分钟，并同步 `GeneralPage.xaml` 副标题从「24 小时」改为「4 小时」。

**Acceptance criteria:**
- [ ] `TrayIconManager` 菜单中有新版时显示 `🟢 发现新版本 <tag>…`，点击直达「通用与外观」页；托盘图标本体不加角标
- [ ] `AppUpdater.StartScheduledChecks` 每 30 分钟评估一次 4 小时自动检查窗口
- [ ] `GeneralPage.xaml` 自动检查更新说明改为每 4 小时静默检查

**Verification:**
- [ ] Tests pass: `dotnet test windows/tests/Option1.Core.Tests/Option1.Core.Tests.csproj`
- [ ] Build succeeds: `dotnet build windows/src/Option1.App/Option1.App.csproj -p:EnableWindowsTargeting=true`
- [ ] Manual check: 在 Windows 上右键托盘菜单核对绿色更新项显示与点击跳转

**Dependencies:** Task 3

**Files likely touched:**
- `windows/src/Option1.App/Services/TrayIconManager.cs`
- `windows/src/Option1.App/Services/AppUpdater.cs`
- `windows/src/Option1.App/Views/GeneralPage.xaml`

**Estimated scope:** Small: 3 files

---

## Checkpoint: Complete（双端全量验收）
- [ ] `swift test` 与 `swift build` 全量通过
- [ ] `dotnet test windows/tests/Option1.Core.Tests/Option1.Core.Tests.csproj` 全量通过
- [ ] `dotnet build windows/src/Option1.App/Option1.App.csproj -p:EnableWindowsTargeting=true` 零报错通过
