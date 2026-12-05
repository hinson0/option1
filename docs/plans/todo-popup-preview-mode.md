# Tasks: 浮窗对照翻译模式（⌥3 / Ctrl+3）

配套实施计划：[plan-popup-preview-mode.md](./plan-popup-preview-mode.md)

## Task 1: macOS Core — `HotkeyBinding` 三槽位与 `HotkeyConfig` 老配置兼容解码

**Description:** 在 `Option1Core` 中为浮窗对照模式增加第 3 个快捷键槽位 `popup`（默认 `⌥3`，`kVK_ANSI_3 = 20`），为 `HotkeyBinding` 补充多槽位冲突校验重载并统一重复提示文案，同时显式实现 `HotkeyConfig.init(from:)` 以确保老 2-slot 配置文件缺 `popup` 字段时无损回退默认值，并补齐单元测试。

**Acceptance criteria:**
- [x] `HotkeyBinding.defaultPopup` 定义为 `keyCode: 20, modifiers: [.option]`，`displayString` 为 `"⌥3"`
- [x] `HotkeyConfig` 新增 `popup` 属性，读取缺少 `popup` 键的旧版 JSON 时保留原 `colloquial`/`persona` 并自动补全 `.defaultPopup`
- [x] `HotkeyBinding.validate` 支持集合校验并在任意两槽位重复时返回 `.duplicateSlot`（文案 `"快捷键与其他槽位重复"`）

**Verification:**
- [x] Tests pass: `swift test --filter HotkeyBindingTests` 和 `swift test --filter ConfigTests`
- [x] Build succeeds: `swift build`
- [x] Manual check: 无（纯 Core 逻辑由单测覆盖）

**Dependencies:** None

**Files likely touched:**
- `Sources/Option1Core/HotkeyBinding.swift`
- `Tests/Option1CoreTests/HotkeyBindingTests.swift`
- `Tests/Option1CoreTests/ConfigTests.swift`

**Estimated scope:** Small: 3 files

---

## Task 2: macOS Core — `TranslationPresentation` 与 `TranslationCoordinator` 强制浮窗调度

**Description:** 在 `Option1Core` 引入正交的 `TranslationPresentation` 枚举（`.auto` / `.resultCard`），扩展 `TranslationCardPayload` 与 `TranslationCoordinator.trigger` / `triggerAndWait` 以支持强制走浮窗分支。当 `presentation == .resultCard` 时，无论当前焦点是否在可编辑输入框、也无论 `showCardOnReadOnly` 是否关闭，均在译文返回后恢复原剪贴板并展示浮窗，绝不执行粘贴替换。

**Acceptance criteria:**
- [x] `TranslationPresentation` 默认值为 `.auto`，现有调用点与旧测试无需改签名即可编译通过
- [x] `presentation == .resultCard` 时，可编辑目标与只读目标均调用 `resultCard.showResult`、恢复原剪贴板、且永不调用 `clipboard.writeString` 或 `pasteAndSettle`
- [x] `TranslationCardPayload` 正确携带 `presentation` 与对应槽位的 `hotkeyDisplay`（如 `⌥3`）

**Verification:**
- [x] Tests pass: `swift test --filter TranslationCoordinatorTests`
- [x] Build succeeds: `swift build`
- [x] Manual check: 无（由 Coordinator mock 单测全覆盖）

**Dependencies:** Task 1

**Files likely touched:**
- `Sources/Option1Core/Option1Types.swift`
- `Sources/Option1Core/TranslationCoordinator.swift`
- `Tests/Option1CoreTests/TranslationCoordinatorTests.swift`

**Estimated scope:** Small: 3 files

---

## Task 3: macOS App — `⌥3` 热键注册、触发接线、菜单栏文案与浮窗标题区分

**Description:** 在 `Option1App` 侧接入第 3 个热键槽位 `HotkeySlot.popup`：完善 Carbon 热键注册与回滚、将 `⌥3` 触发路由至当前 Persona 风格 + `.resultCard` 呈现、在菜单栏快捷菜单中补充 `浮窗对照` 提示项，并在 `TranslationResultPanel` 头部根据 `payload.presentation` 区分展示「浮窗对照译文」与「只读选区译文」。

**Acceptance criteria:**
- [x] `HotkeyManager` 完整支持 3 槽位注册、挂起/恢复与失败回滚
- [x] 按 `⌥3` 触发时使用 `latest.persona.resolvedMode` 与 `presentation: .resultCard`；若此前浮窗可见且应用激活，先隐藏并归还焦点再触发抓字
- [x] 浮窗由 `⌥3` 唤起时标题显示 `"浮窗对照译文"` 且 badge 为当前 `popup` 快捷键（默认 `⌥3`），由只读自动触发唤起时保持 `"只读选区译文"`

**Verification:**
- [x] Tests pass: `swift test`
- [x] Build succeeds: `swift build`
- [ ] Manual check: 在备忘录/浏览器输入框分别测试「选中局部」与「不选直接触发 `⌥3`」，确认原文未被替换、浮窗显示译文且支持切风格重译与「复制译文」；在网页只读选区测试 `⌥1`/`⌥2` 仍显示「只读选区译文」（待人工实机验真）

**Dependencies:** Task 1, Task 2

**Files likely touched:**
- `Sources/Option1App/HotkeyManager.swift`
- `Sources/Option1App/Option1AppMain.swift`
- `Sources/Option1App/TranslationResultPanel.swift`

**Estimated scope:** Small: 3 files

---

## Task 4: macOS App — 设置窗口新增「浮窗对照模式」录键槽位、三槽位冲突校验与文案同步

**Description:** 更新 `Option1ViewModel` 支持 `HotkeySlot.popup` 的录制、三槽位冲突校验与恢复默认，在「快捷翻译」设置页新增第 3 个快捷键录制行并补充浮窗对照场景文案与演示预览状态，同时同步「提示词」页底部说明文案。

**Acceptance criteria:**
- [x] 「快捷翻译」页展示「浮窗对照模式」录键胶囊（默认 `⌥3`），支持录键、`Esc` 取消、恢复默认与三槽位互检冲突提示
- [x] 修改第 3 个快捷键后立即热更新生效并持久化到 `~/.option1/config.json`
- [x] 「快捷翻译」与「提示词」页中关于 Persona 与三种触发方式的说明准确一致

**Verification:**
- [x] Tests pass: `swift test`
- [x] Build succeeds: `swift build`
- [ ] Manual check: 打开主窗口修改 `⌥3` 为新组合键、尝试录成与 `⌥1`/`⌥2` 相同键验证错误拦截、点击恢复默认后重启应用确认配置持久化（待人工实机验真）

**Dependencies:** Task 1, Task 3

**Files likely touched:**
- `Sources/Option1App/Option1ViewModel.swift`
- `Sources/Option1App/QuickTranslateTabView.swift`
- `Sources/Option1App/PromptsTabView.swift`

**Estimated scope:** Small: 3 files

---

## Checkpoint: After Tasks 1–4（macOS 端闭环验收）
- [x] `swift test` 全量通过
- [x] `swift build` 零报错、无新增并发警告
- [ ] macOS 端 `⌥1` / `⌥2` / `⌥3` 端到端手动验收全部通过（待人工实机验真）

---

## Task 5: Windows Core — `HotkeyBinding` 三槽位与 `ConfigStore` 老配置兼容解码

**Description:** 在 `Option1.Core` 中为浮窗对照模式增加第 3 个快捷键槽位 `Popup`（默认 `Ctrl+3`，`VK_3 = 0x33`），为 `HotkeyBinding.Validate` 增加多槽位冲突校验重载并更新重复提示文案，确保 `ConfigStore.DecodeResilient` 对缺少 `popup` 键的旧版配置文件无损回退默认值，并补齐单元测试。

**Acceptance criteria:**
- [x] `HotkeyBinding.DefaultPopup` 定义为 `VirtualKeyCode = 0x33, Modifiers = HotkeyModifiers.Control`，`CompactDisplayString` 为 `"Ctrl+3"`
- [x] `ConfigStore.Load()` 读取缺少 `popup` 键的旧版 JSON 时保留原 `Colloquial`/`Persona` 并回退 `DefaultPopup`
- [x] `HotkeyBinding.Validate` 支持集合参数并在三槽位任意重复时返回 `HotkeyValidationError.DuplicateSlot`

**Verification:**
- [x] Tests pass: `dotnet test windows/tests/Option1.Core.Tests/Option1.Core.Tests.csproj --filter "FullyQualifiedName~HotkeyBindingTests|FullyQualifiedName~ConfigTests"`
- [x] Build succeeds: `dotnet build windows/tests/Option1.Core.Tests/Option1.Core.Tests.csproj`
- [x] Manual check: 无（纯 Core 逻辑由单测覆盖）

**Dependencies:** None

**Files likely touched:**
- `windows/src/Option1.Core/HotkeyBinding.cs`
- `windows/src/Option1.Core/Config.cs`
- `windows/tests/Option1.Core.Tests/HotkeyBindingTests.cs`
- `windows/tests/Option1.Core.Tests/ConfigTests.cs`

**Estimated scope:** Small: 4 files

---

## Task 6: Windows Core — `TranslationPresentation` 与 `TranslationCoordinator` 强制浮窗调度

**Description:** 在 `Option1.Core` 引入 `TranslationPresentation` 枚举（`Auto` / `ResultCard`），扩展 `TranslationCardPayload` 与 `TranslationCoordinator.TriggerAsync` 支持强制浮窗分支。当 `presentation == TranslationPresentation.ResultCard` 时，无论目标窗口是否可编辑、也无论 `ShowCardOnReadOnly` 开关状态，均恢复原剪贴板并展示浮窗，不写入译文到剪贴板也不粘贴替换。

**Acceptance criteria:**
- [x] `TranslationPresentation` 默认值为 `Auto`，既有调用点与现有单元测试保持兼容
- [x] `TranslationPresentation.ResultCard` 在可编辑与只读目标下均调用 `IResultCardPresenter.ShowResultAsync`、恢复原剪贴板、且不调用 `WriteStringAsync` 或 `PasteAndSettleAsync`
- [x] `TranslationCardPayload` 携带 `Presentation` 与对应槽位 `HotkeyDisplay`（默认 `"Ctrl+3"`）

**Verification:**
- [x] Tests pass: `dotnet test windows/tests/Option1.Core.Tests/Option1.Core.Tests.csproj --filter "FullyQualifiedName~TranslationCoordinatorTests"`
- [x] Build succeeds: `dotnet build windows/tests/Option1.Core.Tests/Option1.Core.Tests.csproj`
- [x] Manual check: 无（由 Coordinator mock 单测全覆盖）

**Dependencies:** Task 5

**Files likely touched:**
- `windows/src/Option1.Core/Option1Types.cs`
- `windows/src/Option1.Core/TranslationCoordinator.cs`
- `windows/tests/Option1.Core.Tests/TranslationCoordinatorTests.cs`

**Estimated scope:** Small: 3 files

---

## Task 7: Windows App — `Ctrl+3` 热键注册、触发焦点归还、托盘菜单与浮窗标题区分

**Description:** 在 `Option1.App` 接入第 3 组全局热键 `PopupSlotId`（默认 `Ctrl+3`）：支持 Win32 热键注册/注销与报错提示；在 `App.xaml.cs` 中统一处理触发前隐藏已开浮窗并归还焦点（`60ms` settle）后调用 Persona + `ResultCard`；更新托盘菜单与 Tooltip 展示第 3 组快捷键；在 `TranslationResultWindow` 根据 `Payload.Presentation` 动态切换标题为「浮窗对照译文」或「只读选区译文」。

**Acceptance criteria:**
- [x] `HotkeyManager` 完整注册、注销与报错展示 3 个槽位热键
- [x] `App.xaml.cs` 触发任意快捷键前若浮窗可见先隐藏归还焦点，按 `Ctrl+3` 时走当前 Persona + `TranslationPresentation.ResultCard`
- [x] 托盘菜单与 Tooltip 显示第 3 组快捷键；`TranslationResultWindow` 对 `ResultCard` 模式展示 `"浮窗对照译文"`

**Verification:**
- [x] Tests pass: `dotnet test windows/tests/Option1.Core.Tests/Option1.Core.Tests.csproj`
- [x] Build succeeds: `dotnet build windows/src/Option1.App/Option1.App.csproj -p:EnableWindowsTargeting=true`（已在本机通过交叉编译验证）
- [ ] Manual check: 在 Windows 记事本/浏览器输入框测试 `Ctrl+3` 选区与整框浮窗对照，验证不替换原文、支持切风格重译与复制、连续按快捷键不会误抓浮窗自身（待人工实机验真）

**Dependencies:** Task 5, Task 6

**Files likely touched:**
- `windows/src/Option1.App/Services/HotkeyManager.cs`
- `windows/src/Option1.App/App.xaml.cs`
- `windows/src/Option1.App/Services/TrayIconManager.cs`
- `windows/src/Option1.App/Views/TranslationResultWindow.xaml`
- `windows/src/Option1.App/Views/TranslationResultWindow.xaml.cs`

**Estimated scope:** Medium: 5 files

---

## Task 8: Windows App — 设置窗口新增「浮窗对照模式」录键槽位、三槽位冲突校验与文案同步

**Description:** 扩展 `MainViewModel` 提供 `PopupBinding`、`CommitPopupHotkey` 与 `ResetPopupHotkey`（含三槽位互斥校验），在 `QuickTranslatePage` 增加「浮窗对照快捷键」录制行并更新顶部心流说明卡片，同时同步 `PromptsPage` 提示文案。

**Acceptance criteria:**
- [x] 「快捷翻译」页新增第 3 行「浮窗对照快捷键」（默认 `Ctrl+3`），支持录键、三槽位冲突校验与一键恢复默认
- [x] 修改快捷键后热更新生效并落盘到 `%AppData%\option1\config.json`
- [x] 「快捷翻译」顶部说明与「提示词」页说明准确体现 3 个快捷键模式

**Verification:**
- [x] Tests pass: `dotnet test windows/tests/Option1.Core.Tests/Option1.Core.Tests.csproj`
- [x] Build succeeds: `dotnet build windows/src/Option1.App/Option1.App.csproj -p:EnableWindowsTargeting=true`（已在本机通过交叉编译验证）
- [ ] Manual check: 在 Windows 设置页测试录制新键、录入冲突键报错及恢复默认（待人工实机验真）

**Dependencies:** Task 5, Task 7

**Files likely touched:**
- `windows/src/Option1.App/ViewModels/MainViewModel.cs`
- `windows/src/Option1.App/Views/QuickTranslatePage.xaml`
- `windows/src/Option1.App/Views/QuickTranslatePage.xaml.cs`
- `windows/src/Option1.App/Views/PromptsPage.xaml.cs`

**Estimated scope:** Small: 4 files

---

## Checkpoint: After Tasks 5–8（Windows 端闭环验收）
- [x] `dotnet test windows/tests/Option1.Core.Tests/Option1.Core.Tests.csproj` 全量通过
- [x] Windows 端 WPF 构建通过（交叉编译）；`Ctrl+3` 真机手动验真待人工实机确认

---

## Task 9: 双语文档同步与全量回归核对

**Description:** 同步更新产品定位文档与中英文 README，补充第 3 个快捷键「浮窗对照模式」（macOS `⌥3` / Windows `Ctrl+3`）的功能说明、交互规则与设置指南，并在最终交付前复跑双端可执行的全部构建与单元测试。

**Acceptance criteria:**
- [ ] `PRODUCT.md`、`README.zh-CN.md`、`README.md` 均准确覆盖 `⌥3` / `Ctrl+3` 浮窗对照模式
- [ ] 所有文档中的快捷键名称、默认风格与交互描述与双端实现完全一致

**Verification:**
- [ ] Tests pass: `swift test` 与 `dotnet test windows/tests/Option1.Core.Tests/Option1.Core.Tests.csproj`
- [ ] Build succeeds: `swift build`
- [ ] Manual check: 通读三份文档确认无遗漏旧描述

**Dependencies:** Task 4, Task 8

**Files likely touched:**
- `PRODUCT.md`
- `README.zh-CN.md`
- `README.md`

**Estimated scope:** Small: 3 files

---

## Checkpoint: Complete
- [ ] 全部 9 个 Task 验收通过
- [ ] 双端核心测试与构建全绿，准备代码评审
