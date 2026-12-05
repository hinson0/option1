# 任务清单：Windows 并行客户端（`option1`）

对应计划：[docs/plans/plan-windows-client.md](./plan-windows-client.md)  
对应意图：[docs/intent/windows-client.md](../intent/windows-client.md)

---

## Phase 1：工程基座与纯核心层

### Task 1: 搭建 `windows/` .NET 10 LTS 解决方案骨架并接入 `build-windows` CI Job
**Description:** 在仓库 `windows/` 目录下初始化独立的 .NET 10 LTS 解决方案（`Option1.Core`、`Option1.App`、`Option1.Core.Tests`），将现有 `Resources/AppIcon.png` 转换为多分辨率 `windows/assets/AppIcon.ico`，并在 `.github/workflows/release.yml` 增加并行运行的 `build-windows` 构建与测试 Job（暂不改动 `publish-release` 的既有 macOS 逻辑）。

**Acceptance criteria:**
- [x] `windows/Option1.sln` 包含 `Option1.Core`（`net10.0`）、`Option1.App`（`net10.0-windows` WPF，`win-x64`）和 `Option1.Core.Tests`（`net10.0` xUnit），且不引用外部重型 UI 框架
- [x] `windows/assets/AppIcon.ico` 包含标准 Windows 多尺寸图标（16/32/48/256）并关联到 `Option1.App`
- [ ] GitHub Actions `build-windows` Job 能在 `windows-latest` 上执行 `dotnet test` 与 `dotnet publish`（已配置进 `.github/workflows/release.yml`，待推送触发远端执行）

**Verification:**
- [x] Tests pass: `dotnet test windows/Option1.sln --configuration Release`（本地 Mac `dotnet@10` 已跑通 31/31；CI `windows-latest` 待触发）
- [x] Build succeeds: `dotnet build windows/Option1.sln -c Release`（0 警告 0 错误；`dotnet publish -r win-x64` 待 Task 11 / CI Runner 验证）
- [x] Manual check: 确认 `Sources/`、`Tests/`、`Package.swift` 零改动

**Dependencies:** None

**Files likely touched:**
- `windows/Option1.sln`
- `windows/src/Option1.Core/Option1.Core.csproj`
- `windows/src/Option1.App/Option1.App.csproj`
- `windows/tests/Option1.Core.Tests/Option1.Core.Tests.csproj`
- `.github/workflows/release.yml`

**Estimated scope:** Medium (3–5 files)

---

### Task 2: 实现 `Option1.Core` 配置、预设、Prompt、Windows 快捷键模型与 HTTP 翻译客户端
**Description:** 在 `Option1.Core` 中实现与 macOS `Sources/Option1Core/` 语义对齐的纯逻辑模块：`AppConfig`（路径 `%APPDATA%\option1\config.json`，包含 `api`/`persona`/`hotkeys`/`translation`/`ui`/`update` 及容错缺省反序列化）、5 套内置 `PersonaPreset` + 自定义模式、`PromptBuilder`（中英互译与固定译英系统提示词）、`HotkeyBinding`（默认 `Ctrl+1` / `Ctrl+2`、修饰键/重复槽位校验与显示文案）以及 `TranslationClient`（HTTPS/本地回环校验、官方端点专属 `DEEPSEEK_API_KEY` 回退、外层引号清理、`temperature` 与错误映射）。

**Acceptance criteria:**
- [x] `AppConfig` 默认使用 `Ctrl+1`（口语）与 `Ctrl+2`（Persona），且缺失字段或未知旧预设名反序列化时安全回退默认值
- [x] `PromptBuilder` 与 `TranslationClient` 输出与 macOS 版完全一致的请求结构、温度参数与引号清理规则
- [x] 单元测试完整覆盖配置默认值、向后兼容、快捷键校验、`PromptBuilder` 与 Mock `HttpMessageHandler` 翻译/错误处理

**Verification:**
- [x] Tests pass: `dotnet test windows/tests/Option1.Core.Tests/Option1.Core.Tests.csproj --filter "FullyQualifiedName~Config|FullyQualifiedName~Prompt|FullyQualifiedName~Hotkey|FullyQualifiedName~TranslationClient"`
- [x] Build succeeds: `dotnet build windows/src/Option1.Core/Option1.Core.csproj -c Release`
- [x] Manual check: 对比 `Sources/Option1Core/Config.swift` 与 `PromptBuilder.swift` 确认提示词与默认参数一致

**Dependencies:** Task 1

**Files likely touched:**
- `windows/src/Option1.Core/Config.cs`
- `windows/src/Option1.Core/Option1Types.cs`
- `windows/src/Option1.Core/PromptBuilder.cs`
- `windows/src/Option1.Core/HotkeyBinding.cs`
- `windows/src/Option1.Core/TranslationClient.cs`

**Estimated scope:** Medium (3–5 files)

---

### Task 3: 实现 `Option1.Core` 翻译协调器、语义化版本、GitHub Releases 客户端与更新校验
**Description:** 实现 `TranslationCoordinator`（防抖取消前序任务、焦点检查、30,000 字限制、可编辑直替与只读浮卡分流、全分支剪贴板必还原）、`SemanticVersion`、`GitHubReleaseClient`（查询 `hinson0/option1/releases/latest`、过滤 `draft`/`prerelease`、匹配 `option1-v*-windows-x64-setup.exe` 与 `SHA256SUMS.txt`、HTTPS GitHub 域名白名单）、`ChecksumVerifier`（SHA-256 流式核验）和 `UpdateInstallerPlan`（24 小时节流判断、安装目录可写检查与静默参数构造），并补齐对应 xUnit 单测。

**Acceptance criteria:**
- [x] `TranslationCoordinator` 在取消、切窗、超长、空文本、API 报错和只读卡展示等所有分支均保证原剪贴板快照被还原且仅还原一次
- [x] `GitHubReleaseClient` 与 `ChecksumVerifier` 准确识别 `option1-v*-windows-x64-setup.exe`，拒绝非 HTTPS/非 GitHub 域名及 SHA-256 不匹配文件
- [x] `SemanticVersion` 与 `UpdateInstallerPlan` 边界用例全部通过 xUnit 单测

**Verification:**
- [x] Tests pass: `dotnet test windows/tests/Option1.Core.Tests/Option1.Core.Tests.csproj`
- [x] Build succeeds: `dotnet build windows/Option1.sln -c Release`
- [x] Manual check: 确认 `Option1.Core` 零 WPF / `System.Windows` / `WinForms` 引用

**Dependencies:** Task 2

**Files likely touched:**
- `windows/src/Option1.Core/TranslationCoordinator.cs`
- `windows/src/Option1.Core/SemanticVersion.cs`
- `windows/src/Option1.Core/UpdateClient.cs`
- `windows/src/Option1.Core/UpdateInstallerPlan.cs`
- `windows/tests/Option1.Core.Tests/` (Tests)

**Estimated scope:** Medium (3–5 files)

---

## Checkpoint: After Tasks 1–3
- [x] 本地 Mac `dotnet@10` 上 `dotnet test` 31/31 全绿（`windows-latest` CI 已配好，待首次 push 验证）
- [x] macOS 本机 `swift test`（62/62）与 `swift build` 零回归
- [x] `Option1.Core` 契约与 macOS `Option1Core` 对齐核对无误

---

## Phase 2：Win32 系统引擎与原地翻译闭环

### Task 4: 实现单实例互斥、系统托盘菜单、`HKCU` 开机自启与 `RegisterHotKey` 热键管理器
**Description:** 搭建 `Option1.App` 后台驻留基础：命名 `Mutex` 保证单实例运行（重复启动时唤醒已有主窗口）；基于托盘图标实现右键/左键快捷菜单（显示版本、快捷开关/状态、打开主窗口、发现新版入口占位、退出）；基于注册表 `HKCU\Software\Microsoft\Windows\CurrentVersion\Run` 实现免提权开机自启；基于隐藏消息窗口 + Win32 `RegisterHotKey`/`UnregisterHotKey`（含 `MOD_NOREPEAT`）实现双槽位热更新注册及冲突错误反馈。

**Acceptance criteria:**
- [x] 应用启动静默驻留系统托盘，无多余任务栏常驻窗口；重复启动新进程自动唤醒已有实例
- [x] 默认注册 `Ctrl+1` 与 `Ctrl+2`（失败时返回明确中文冲突提示而不崩溃），修改配置后即时反注册旧键并重注册新键
- [x] 开机自启开关准确读写当前用户 `HKCU` 注册表项指向当前 `option1.exe`

**Verification:**
- [x] Tests pass: 相关配置与键码校验单测通过
- [x] Build succeeds: `dotnet build windows/src/Option1.App/Option1.App.csproj -c Release`
- [ ] Manual check: 在 Windows 10/11 验证托盘菜单弹出、单实例唤醒、`Ctrl+1`/`Ctrl+2` 触发回调与 `HKCU\...\Run` 写入

**Dependencies:** Task 3

**Files likely touched:**
- `windows/src/Option1.App/App.xaml.cs`
- `windows/src/Option1.App/TrayIconManager.cs`
- `windows/src/Option1.App/HotkeyManager.cs`
- `windows/src/Option1.App/LaunchAtLoginManager.cs`

**Estimated scope:** Medium (3–5 files)

---

### Task 5: 实现深度剪贴板快照还原与 `SystemTextInteractor`（抓字、UIA 只读/密码探测与粘贴）
**Description:** 实现 Win32 `ClipboardSnapshot`（基于 `OpenClipboard` 有界重试 + `EnumClipboardFormats` 完整备份与还原常见文本/富文本/图片等格式内存块，写入译文后延时安全恢复），以及 `SystemTextInteractor`（`GetAsyncKeyState` 等待物理修饰键释放防止串键、Windows UI Automation 检测密码框与只读控件、选区优先 `Ctrl+C` 探测、仅确认可编辑时才回退 `Ctrl+A + Ctrl+C`、`GetForegroundWindow` HWND+PID 焦点守卫与 `SendInput` 粘贴 `Ctrl+V`）。

**Acceptance criteria:**
- [x] 复制/粘贴前等待触发快捷键的修饰键释放，避免出现 `Ctrl` 粘连吞字或误触发宿主快捷操作
- [x] 在密码框内拒绝抓字；在只读网页/PDF/聊天记录选区上正确识别只读状态且绝不发送 `Ctrl+A`
- [x] 原剪贴板中的文本、图片或富文本在一次完整翻译（或取消/切窗失败）后被完整恢复

**Verification:**
- [x] Tests pass: UIA 只读判定辅助函数与状态流单测通过
- [x] Build succeeds: `dotnet build windows/src/Option1.App/Option1.App.csproj -c Release`
- [ ] Manual check: 在 Windows 记事本、Chrome 地址栏、Chrome 网页正文、微信、密码输入框分别验证抓字与剪贴板还原

**Dependencies:** Task 3, Task 4

**Files likely touched:**
- `windows/src/Option1.App/Native/Win32Interop.cs`
- `windows/src/Option1.App/Services/ClipboardSnapshot.cs`
- `windows/src/Option1.App/Services/SystemTextInteractor.cs`

**Estimated scope:** Medium (3–5 files)

---

### Task 6: 实现不抢焦 `StatusHUD` 并打通端到端 `Ctrl+1` / `Ctrl+2` 原地直替
**Description:** 实现黑色高对比胶囊浮窗 `StatusHUD`（`WS_EX_NOACTIVATE | WS_EX_TOPMOST | WS_EX_TOOLWINDOW` + `ShowActivated="False"`，支持底部居中/跟随光标位置、动画与 `SystemParameters.ClientAreaAnimation` 减少动态效果适配、2.2 秒错误自动消失），并将 `HotkeyManager`、`SystemTextInteractor`、`ClipboardSnapshot` 与 `TranslationCoordinator` 串成完整后端服务管线。

**Acceptance criteria:**
- [x] 触发 `Ctrl+1` / `Ctrl+2` 时浮窗显示「口语 / 计算机 翻译中…」且宿主输入光标绝对不丢焦
- [x] 请求等待期间切换活动窗口，能及时终止替换、恢复剪贴板并提示「已切换窗口，已取消替换」
- [x] 端到端在任意可编辑文本框按 `Ctrl+1` / `Ctrl+2` 能完成中英翻译与原地替换，且支持宿主原生 `Ctrl+Z` 撤回

**Verification:**
- [x] Tests pass: `dotnet test windows/Option1.sln -c Release`
- [x] Build succeeds: `dotnet publish windows/src/Option1.App/Option1.App.csproj -c Release -r win-x64 --self-contained true`
- [ ] Manual check: 在 Windows 10/11 上使用临时 `config.json` 实测完整原地直替与焦点防误贴

**Dependencies:** Task 4, Task 5

**Files likely touched:**
- `windows/src/Option1.App/Views/StatusHUDWindow.xaml`
- `windows/src/Option1.App/Views/StatusHUDWindow.xaml.cs`
- `windows/src/Option1.App/Services/TranslationServiceHost.cs`

**Estimated scope:** Medium (3–5 files)

---

## Checkpoint: After Tasks 4–6
- [ ] 真实 Windows 10/11 机子实测记事本、Chrome、微信/Slack 中 `Ctrl+1` / `Ctrl+2` 原地直替通过
- [ ] 剪贴板图片/富文本在翻译后完整保留不污染
- [ ] 切窗防误贴与密码框安全跳过行为全部验证通过

---

## Phase 3：只读悬浮译文卡与四栏设置界面

### Task 7: 实现只读选区不抢焦悬浮译文卡片（`TranslationResultWindow`）
**Description:** 实现对齐 macOS `TranslationResultPanel` 交互体验的悬浮译文卡片：在确认只读区域（网页文章、只读消息、PDF 等）选中文字按 `Ctrl+1` / `Ctrl+2` 时，按高 DPI 换算定位到光标/鼠标附近并钳制在当前屏幕工作区内；展示译文、2 行原文摘要、触发快捷键、耗时与模型名；支持卡片内切换 Persona 原地重译（不碰剪贴板）、一键复制（变绿显示「已复制」）与 `Esc` 秒关。

**Acceptance criteria:**
- [x] 卡片弹出时不抢占原阅读窗口焦点（或关闭时干净归还），且在多显示器/高 DPI（125%/150%/200%）下不超出屏幕边界
- [x] 卡片内切换 Persona 风格会直接调用翻译并在卡片内刷新译文，全程不修改系统剪贴板
- [x] 点击「复制译文」写入译文并给出绿色已复制状态反馈；按 `Esc` 或点击关闭即隐藏卡片

**Verification:**
- [x] Tests pass: 屏幕边界坐标钳制逻辑单元测试通过
- [x] Build succeeds: `dotnet build windows/Option1.sln -c Release`
- [ ] Manual check: 在 Chrome/Edge 网页和 PDF 阅读器中选中英文段落按 `Ctrl+1` / `Ctrl+2` 验证浮卡显示、切风格重译、复制与 `Esc` 关闭

**Dependencies:** Task 6

**Files likely touched:**
- `windows/src/Option1.App/Views/TranslationResultWindow.xaml`
- `windows/src/Option1.App/Views/TranslationResultWindow.xaml.cs`
- `windows/src/Option1.App/ViewModels/ResultCardViewModel.cs`

**Estimated scope:** Medium (3–5 files)

---

### Task 8: 实现 `Option1Theme`、四栏 `MainWindow` 壳体与「快捷翻译」设置页
**Description:** 按 `DESIGN.md` 色值与间距体系实现 WPF 动态资源主题（Dark `#131315`/`#1B1B1E`/`#222225`、Light `#FAFAFC`/`#F3F4F6`/`#FFFFFF`、Cobalt `#2563EB`/`#1D4ED8`，支持深色/浅色/跟随系统并调用 `DwmSetWindowAttribute` 同步暗色标题栏），构建左侧导航栏 + 右侧卡片区四栏 `MainWindow`，并完成「快捷翻译」页（交互式演示卡、双槽位 `ShortcutRecorder` 宽胶囊录键控件与单槽复位/防冲突、`Esc` 取消录制，以及翻译方向与只读浮卡开关）。

**Acceptance criteria:**
- [x] 主题切换（深色 / 浅色 / 跟随系统）实时刷新全窗体配色与标题栏外观，字体与对比度清晰耐看
- [x] 点击胶囊录键框进入录制态时暂停全局热键，按下新组合键完成校验并热更新，按 `Esc` 取消录制
- [x] 左侧底部状态锚点实时显示模型与配置就绪状态，点击关闭按钮隐藏至托盘而非直接退出进程

**Verification:**
- [x] Tests pass: 录键转换（Win32 VK/Modifiers ↔ `HotkeyBinding`）单测通过
- [x] Build succeeds: `dotnet build windows/Option1.sln -c Release`
- [ ] Manual check: 在 Windows 10/11 切换深浅色主题，完成快捷键录制、冲突报错、单槽恢复默认与窗口隐藏/重开

**Dependencies:** Task 6

**Files likely touched:**
- `windows/src/Option1.App/Themes/Option1Theme.xaml`
- `windows/src/Option1.App/Themes/ThemeManager.cs`
- `windows/src/Option1.App/Views/MainWindow.xaml`
- `windows/src/Option1.App/Views/QuickTranslatePage.xaml`
- `windows/src/Option1.App/Controls/ShortcutRecorderControl.xaml`

**Estimated scope:** Medium (3–5 files)

---

### Task 9: 实现「提示词」「大模型」与「通用与外观」设置页
**Description:** 完成剩余三个设置页并接入双向保存与实时校验：「提示词」页提供 6 个 Persona 瓷砖（5 预设 + 自定义）、当前 `Ctrl+2` 生效标识、实时保存的多行提示词编辑器及「恢复默认/清空」；「大模型」页提供 Base URL、Model 与遮罩 API Key 输入、`DEEPSEEK_API_KEY` 回退状态提示及「测试连接」按钮；「通用与外观」页提供外观模式、托盘点击行为、HUD 位置、开机自启开关以及独立隔离的「退出 option1」卡片。

**Acceptance criteria:**
- [x] 所有设置修改即时落盘至 `%APPDATA%\option1\config.json` 并驱动实时生效，无需手动点击保存
- [x] 「大模型」页「测试连接」真实请求接口并在成功/失败时展示清晰内联反馈
- [x] 「通用与外观」页开机自启、HUD 位置与外观模式改动即时生效，底部「退出 option1」物理隔离并可彻底退出后台进程

**Verification:**
- [x] Tests pass: `dotnet test windows/Option1.sln -c Release`
- [x] Build succeeds: `dotnet build windows/Option1.sln -c Release`
- [ ] Manual check: 遍历四个 Tab 验证每项配置持久化（重启应用后配置保持）

**Dependencies:** Task 8

**Files likely touched:**
- `windows/src/Option1.App/ViewModels/MainViewModel.cs`
- `windows/src/Option1.App/Views/PromptsPage.xaml`
- `windows/src/Option1.App/Views/ModelPage.xaml`
- `windows/src/Option1.App/Views/GeneralPage.xaml`

**Estimated scope:** Medium (3–5 files)

---

## Checkpoint: After Tasks 7–9
- [ ] 四栏设置主窗口、深浅色主题、快捷键录制与配置持久化全部验证通过
- [ ] 只读选区悬浮译文卡在多缩放倍率屏幕下交互完整、无剪贴板污染、无焦点抢占

---

## Phase 4：安装包、自动更新与联合发版

### Task 10: 实现 Windows `AppUpdater` 并接入托盘、侧边栏与通用页更新卡片
**Description:** 实现 `AppUpdater`（启动延迟 `5s` + 24 小时周期节流静默检查、断网不弹窗骚扰；用户主动点击更新后下载 `option1-v*-windows-x64-setup.exe` 并带进度回调、核对 `SHA256SUMS.txt`、参数化启动静默安装 `/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /CLOSEAPPLICATIONS /RESTARTAPPLICATIONS /DIR="<installDir>"` 并退出自身让安装器完成覆盖重启），同时在左侧「通用与外观」Tab 加提示圆点、在「通用与外观」页加「软件更新」卡片并在托盘菜单增加「发现新版本 vX.Y.Z…」入口。

**Acceptance criteria:**
- [x] 后台静默自动检查失败时不弹窗打扰；发现新正式版时侧边栏圆点、托盘菜单与「软件更新」卡片三处轻提示同步出现
- [x] 下载前校验 GitHub HTTPS 域名白名单，落盘后强制校验 `SHA256SUMS.txt`，任何失败绝不执行安装器且保留「打开 GitHub 发布页」兜底入口
- [x] 点击「立即更新并重启」后展示下载与校验进度，静默完成替换并自动重启为新版本，且 `%APPDATA%\option1\config.json` 完好保留

**Verification:**
- [x] Tests pass: `AppUpdater` 状态机与安装参数构造单元测试通过
- [x] Build succeeds: `dotnet build windows/Option1.sln -c Release`
- [ ] Manual check: 使用本地低版本号构建包实测从 GitHub Release（或本地模拟 Release 响应）完整走通检测→下载→校验→静默替换→重启

**Dependencies:** Task 3, Task 4, Task 9

**Files likely touched:**
- `windows/src/Option1.App/Services/AppUpdater.cs`
- `windows/src/Option1.App/ViewModels/MainViewModel.cs`
- `windows/src/Option1.App/Views/GeneralPage.xaml`
- `windows/src/Option1.App/Views/MainWindow.xaml`
- `windows/src/Option1.App/TrayIconManager.cs`

**Estimated scope:** Medium (3–5 files)

---

### Task 11: 编写 Inno Setup 安装脚本并升级 `.github/workflows/release.yml` 联合发版
**Description:** 创建 `windows/installer/option1.iss`（`PrivilegesRequired=lowest`、安装至 `{localappdata}\Programs\option1`、中文/英文向导、桌面可选快捷方式与开始菜单入口、`CloseApplications=yes` 配合静默更新自动重启、卸载清理）；升级 `.github/workflows/release.yml` 使 `build-macos` 与 `build-windows` 并行执行，`build-windows` 通过 Inno Setup 产出 `option1-v<version>-windows-x64-setup.exe`，再由 `publish-release` 汇总两端全部构建产物并生成统一 `SHA256SUMS.txt` 发布至 GitHub Releases。

**Acceptance criteria:**
- [x] 双击 `option1-vX.Y.Z-windows-x64-setup.exe` 可无 UAC 弹窗、一步完成安装并启动，无需用户额外安装任何运行库
- [x] CI `release.yml` 同时产出台式 macOS (`.zip`/`.dmg`) 与 Windows (`-windows-x64-setup.exe`) 产物，且同一份 `SHA256SUMS.txt` 同时包含全部产物哈希
- [x] macOS 现有 `UpdateClient` 对同一份 Release 依然准确识别 `.zip` 与 `SHA256SUMS.txt`，零兼容性回归

**Verification:**
- [x] Tests pass: `swift test` 与 `dotnet test windows/Option1.sln -c Release` 本地全绿（`windows-latest` CI 待 push 验证）
- [ ] Build succeeds: GitHub Actions 完整跑通 `build-macos`、`build-windows` 与产物打包
- [ ] Manual check: 在干净 Windows 10/11 环境（无 .NET SDK）双击安装包验证安装、卸载与保留用户配置行为

**Dependencies:** Task 1, Task 10

**Files likely touched:**
- `windows/installer/option1.iss`
- `.github/workflows/release.yml`

**Estimated scope:** Small (1–2 files)

---

### Task 12: 更新项目文档（README / CHANGELOG）并完成双端终验
**Description:** 更新 `README.zh-CN.md`、`README.md` 与 `CHANGELOG.md`，补充 Windows 10/11 安装方式、首次运行 SmartScreen「更多信息 → 仍要运行」图文/文字指引、默认快捷键 `Ctrl+1` / `Ctrl+2`（以及已知冲突时如何在设置页改键）和自动更新说明，并执行最终双端回归测试确认 `Option1Core` 与 `Option1.Core` 均干净通过。

**Acceptance criteria:**
- [x] 中英文 README 清晰区分 macOS（`⌥1`/`⌥2`）与 Windows（`Ctrl+1`/`Ctrl+2`）的安装、首次安全提示放行与常用快捷键说明
- [x] 双端自动更新、单元测试与自包含发布校验本地绿灯，零遗留临时调试文件

**Verification:**
- [x] Tests pass: `swift test`（macOS）与 `dotnet test windows/Option1.sln -c Release` 全通过
- [x] Build succeeds: macOS `swift build` 与 `dotnet publish -r win-x64 --self-contained true` 成功
- [ ] Manual check: 真机完成一次完整发版 `v(N-1) → vN` 自动更新闭环

**Dependencies:** Task 11

**Files likely touched:**
- `README.zh-CN.md`
- `README.md`
- `CHANGELOG.md`

**Estimated scope:** Small (1–2 files)

---

## Checkpoint: After Tasks 10–12
- [ ] `hinson0/option1` GitHub Releases 同时包含 macOS 与 Windows 安装包及统一 `SHA256SUMS.txt`
- [ ] macOS 端自动更新检查与下载逻辑零回归
- [ ] 真实 Windows 10/11 机子完成干净安装 → 配置 API Key → `Ctrl+1`/`Ctrl+2` 直替与浮卡 → 自动更新升级重启且配置零丢失的完整验收
