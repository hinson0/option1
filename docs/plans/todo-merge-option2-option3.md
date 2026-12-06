# 任务清单：合并 Option+2 与 Option+3、双槽位独立风格与提示词去噪

对应计划：`docs/plans/plan-merge-option2-option3.md`

---

## Phase 1：macOS 端闭环

### [x] Task 1：macOS Core — `HotkeyConfig` 2 槽位迁移与 `PersonaConfig` 双槽位独立风格绑定 + 单测

**Description:** 将 `Option1Core` 的快捷键配置收敛为 `inPlace`（默认 `⌥1`）与 `popup`（默认 `⌥2`）两个槽位，并在 `PersonaConfig` 中拆出 `inPlaceSelection`（默认口语化）与 `popupSelection`（默认书面）两个独立风格字段；实现老 2 槽位/3 槽位 `config.json` 无损升级迁移与完整单元测试。

**Acceptance criteria:**
- [x] `HotkeyConfig` 仅保留 `inPlace`（默认 `⌥1`）与 `popup`（默认 `⌥2`）；解码不含 `"inPlace"` 的老配置时，`inPlace` 读旧 `colloquial`、`popup` 接管旧 `persona` 并丢弃旧 `popup`（`⌥3`）；解码含 `"inPlace"` 的新配置时直接读新字段。
- [x] `PersonaConfig` 拥有独立的 `inPlaceSelection`（默认 `.preset(.colloquial)`）与 `popupSelection`（默认 `.preset(.formal)`），以及 `resolvedMode(for:)` / `resolvedInPlaceMode` / `resolvedPopupMode`；解码旧配置（仅含 `selection`）时 `inPlaceSelection` 迁为口语化、`popupSelection` 继承旧 `selection`（缺省回落书面），`customText` 与 `presetPrompts` 完整保留。
- [x] 单元测试覆盖默认初始化、新配置往返编解码、旧 2 槽位与旧 3 槽位迁移（默认及自定义键位/风格）、损坏字段回退与 2 槽位重复校验。

**Verification:**
- [x] Tests pass: `swift test --filter "HotkeyBindingTests|ConfigTests"`
- [x] Build succeeds: `swift build`
- [x] 静态核对：`HotkeyBindingTests.migratesLegacyDefaults` 中显式断言老三槽位 `{colloquial: ⌥1, persona: ⌥2, popup: ⌥3}` 升级后变为 `{inPlace: ⌥1, popup: ⌥2}`。

**Dependencies:** None

**Files likely touched:**
- `Sources/Option1Core/HotkeyBinding.swift`
- `Sources/Option1Core/Config.swift`
- `Tests/Option1CoreTests/HotkeyBindingTests.swift`
- `Tests/Option1CoreTests/ConfigTests.swift`

**Estimated scope:** Medium (4 files)

---

### [x] Task 2：macOS Core — `PromptBuilder` 全局错字/口水词过滤规则与 `TranslationCoordinator` 2 槽位徽章 + 单测

**Description:** 在 `PromptBuilder` 的 `toEnglish` 与 `auto` 双模式 system prompt 中加入方案 A 全局规则（上下文容错错别字与语音转写笔误、过滤无实义口头填充词、保留真实情绪语气），并将 `TranslationCoordinator` 弹卡时的快捷键徽章判定统一为按 `presentation` 区分（`.resultCard` 用 `hotkeys.popup`，`.auto` 用 `hotkeys.inPlace`）。

**Acceptance criteria:**
- [x] `PromptBuilder.buildMessages` 在 `.toEnglish` 与 `.auto` 两种方向下均包含方案 A 规则（纠错别字/同音词/转写笔误、过滤无实义填充词、保留真实情绪语气），且 prompt 中去除 `Target style / persona:` 的 `persona` 字样改为 `Target style:`。
- [x] `TranslationCoordinator` 展示浮卡时，`.auto`（含槽位 1 绑定「书面」等非口语风格在只读区弹卡）显示 `config.hotkeys.inPlace.displayString`，`.resultCard` 显示 `config.hotkeys.popup.displayString`。
- [x] 对应单元测试覆盖双方向 Prompt 规则断言，以及「槽位 1 绑定非口语风格在只读区弹卡显示 `⌥1`」「槽位 2 强制浮窗对照显示 `⌥2`」场景。

**Verification:**
- [x] Tests pass: `swift test --filter "PromptBuilderTests|TranslationCoordinatorTests"`
- [x] Build succeeds: `swift build`
- [x] 静态核对：检查 `PromptBuilder.swift` 输出的系统提示词编号连续（1–4），无重复规则或语病。

**Dependencies:** Task 1

**Files likely touched:**
- `Sources/Option1Core/PromptBuilder.swift`
- `Sources/Option1Core/TranslationCoordinator.swift`
- `Tests/Option1CoreTests/PromptBuilderTests.swift`
- `Tests/Option1CoreTests/TranslationCoordinatorTests.swift`

**Estimated scope:** Medium (4 files)

---

### [x] Task 3：macOS App — `HotkeyManager` 2 槽位注册、`Option1AppMain` 双槽位触发/菜单栏双风格与 `Option1ViewModel` 重构

**Description:** 将 macOS 应用层热键注册、触发分派、菜单栏快捷菜单和 ViewModel 状态全面迁移到 2 槽位独立风格架构，拆分出「提示词编辑器当前选中风格（`editingSelection`）」与两个快捷键的绑定风格（`inPlaceSelection` / `popupSelection`）。

**Acceptance criteria:**
- [x] `HotkeySlot` 收敛为 `.inPlace = 1` 与 `.popup = 2`，`HotkeyManager` 仅注册和校验这 2 个槽位，保留启动容错与运行时冲突回滚语义。
- [x] `Option1AppMain` 按 `.inPlace` 触发 `(latest.persona.resolvedInPlaceMode, .auto)`、按 `.popup` 触发 `(latest.persona.resolvedPopupMode, .resultCard)`；菜单栏快捷菜单提供「原地翻译风格（`⌥1`）」与「浮窗对照风格（`⌥2`）」两组清晰子菜单，无 `Persona` 字样。
- [x] `Option1ViewModel` 提供独立的 `selectInPlaceStyle` / `selectPopupStyle` 与编辑器专用 `editingSelection` / `editingPromptText` / `canResetEditingPrompt` / `resetEditingPrompt`，互不干扰。

**Verification:**
- [x] Tests pass: `swift test`
- [x] Build succeeds: `swift build`
- [x] 静态核对：`Option1AppMain.swift` 与 `Option1ViewModel.swift` 不再引用 `.colloquial` / `.persona` 槽位。

**Dependencies:** Task 1, Task 2

**Files likely touched:**
- `Sources/Option1App/HotkeyManager.swift`
- `Sources/Option1App/Option1AppMain.swift`
- `Sources/Option1App/Option1ViewModel.swift`

**Estimated scope:** Medium (3 files)

---

### [x] Task 4：macOS App — 设置页、提示词页与浮窗 UI 去 `Persona/语域` 化与双槽位独立风格选择

**Description:** 更新 macOS 设置主窗口的「快捷翻译」「提示词」两页及浮窗卡片，去掉全部 `Persona` / `语域` 文案，收敛为 2 组快捷键录键行 + 2 组独立翻译风格选择器，并在「提示词」页 6 张风格卡片上展示当前绑定的快捷键徽章。

**Acceptance criteria:**
- [x] `QuickTranslateTabView` 仅显示 2 组快捷键（「原地翻译」默认 `⌥1`、「浮窗对照」默认 `⌥2`），策略卡提供「原地翻译风格」与「浮窗对照风格」两个独立下拉框，顶部预览卡与只读浮卡开关文案同步更新且无 `Persona` / `语域` / `⌥3` 字样。
- [x] `PromptsTabView` 标题改用「翻译风格预设」，点击 6 张卡片仅切换下方编辑器的提示词（不改动 `⌥1`/`⌥2` 绑定），并在对应卡片上标注当前绑定徽章（如 `⌥1`、`⌥2`、`⌥1 · ⌥2`）。
- [x] `TranslationResultPanel` 浮窗标题与风格切换行为保持完整（`浮窗对照译文` / `只读选区译文`、6 套风格重译、复制、`Esc` 关闭），无残留 `Persona` / `语域` 文案。

**Verification:**
- [x] Tests pass: `swift test`
- [x] Build succeeds: `swift build`
- [x] 静态核对：搜索 `Sources/Option1App` 确认面向用户中文文案零 `Persona` / `语域` / `⌥3` 残留。

**Dependencies:** Task 3

**Files likely touched:**
- `Sources/Option1App/QuickTranslateTabView.swift`
- `Sources/Option1App/PromptsTabView.swift`
- `Sources/Option1App/TranslationResultPanel.swift`

**Estimated scope:** Medium (3 files)

---

## Checkpoint 1：macOS 端闭环验收

- [x] `swift test` 全量通过（77 项）
- [x] `swift build` 零报错、零新增告警
- [x] 静态检查 `Sources/Option1App` 用户可见文案无 `Persona` / `语域` / `⌥3`
- [ ] 待人工实机核对（macOS）：打包运行，核对老配置迁移、`⌥1` 原地直替/只读浮卡、`⌥2` 浮窗对照及各自风格独立生效

---

## Phase 2：Windows 端闭环

### [x] Task 5：Windows Core — `HotkeyConfig` 2 槽位迁移与 `PersonaConfig`/`ConfigStore` 双槽位独立风格绑定 + 单测

**Description:** 与 macOS `Option1Core` 严格对齐，将 Windows `Option1.Core` 的 `HotkeyConfig` 收敛为 `InPlace`（默认 `Ctrl+1`）与 `Popup`（默认 `Ctrl+2`），`PersonaConfig` 拆分 `InPlaceSelection`（默认口语化）与 `PopupSelection`（默认书面），并在 `ConfigStore.DecodeResilient` 中实现老 2 槽位/3 槽位 JSON 无损迁移。

**Acceptance criteria:**
- [x] `HotkeyConfig` 仅保留 `InPlace`（默认 `Ctrl+1`）与 `Popup`（默认 `Ctrl+2`）；`ConfigStore.DecodeResilient` 在旧 JSON 无 `"inPlace"` 时将旧 `colloquial` 迁到 `InPlace`、旧 `persona` 迁到 `Popup`、丢弃旧 `popup`（`Ctrl+3`）。
- [x] `PersonaConfig` 拆出 `InPlaceSelection`（默认 `Colloquial`）与 `PopupSelection`（默认 `Formal`），提供 `ResolveMode(selection)` / `ResolvedInPlaceMode` / `ResolvedPopupMode`；老 JSON 无新字段时 `InPlaceSelection` 迁为 `Colloquial`、`PopupSelection` 继承旧 `selection`（缺省回落 `Formal`）。
- [x] `HotkeyBindingTests` 与 `ConfigTests` 完整覆盖新旧 Schema 编解码、老三槽位升级迁移及 2 槽位重复校验。

**Verification:**
- [x] Windows Core 的 `HotkeyBindingTests` 和 `ConfigTests` 随全量 xUnit 测试通过。
- [x] Build succeeds: `dotnet build windows/src/Option1.Core/Option1.Core.csproj`
- [x] 静态核对：Windows 与 macOS `config.json` 字段名（`"inPlace"`, `"popup"`, `"inPlaceSelection"`, `"popupSelection"`）完全一致。

**Dependencies:** None（可与 Phase 1 并行，建议在 Task 1 定稿字段后对齐）

**Files likely touched:**
- `windows/src/Option1.Core/HotkeyBinding.cs`
- `windows/src/Option1.Core/Config.cs`
- `windows/tests/Option1.Core.Tests/HotkeyBindingTests.cs`
- `windows/tests/Option1.Core.Tests/ConfigTests.cs`

**Estimated scope:** Medium (4 files)

---

### [x] Task 6：Windows Core — `PromptBuilder` 全局错字/口水词过滤规则与 `TranslationCoordinator` 2 槽位徽章 + 单测

**Description:** 在 Windows `PromptBuilder` 同步加入与 macOS 完全一致的方案 A 错字容错与无实义口水词过滤规则，并将 `TranslationCoordinator` 浮卡快捷键徽章判定简化为按 `Presentation` 区分（`ResultCard` → `Hotkeys.Popup`，`Auto` → `Hotkeys.InPlace`）。

**Acceptance criteria:**
- [x] `PromptBuilder.BuildMessages` 在 `ToEnglish` 与 `Auto` 双方向均包含与 macOS 逐字一致的 Rule 4 与 `Target style:` 头部。
- [x] `TranslationCoordinator` 在 `Auto` 下始终使用 `config.Hotkeys.InPlace.CompactDisplayString`，在 `ResultCard` 下始终使用 `config.Hotkeys.Popup.CompactDisplayString`。
- [x] `PromptBuilderTests` 与 `TranslationCoordinatorTests` 补充对应单测并全部通过。

**Verification:**
- [x] Windows Core 的 `PromptBuilderTests` 和 `TranslationCoordinatorTests` 随全量 xUnit 测试通过。
- [x] Build succeeds: `dotnet build windows/src/Option1.Core/Option1.Core.csproj`
- [x] 静态核对：对比 `Sources/Option1Core/PromptBuilder.swift` 与 `windows/src/Option1.Core/PromptBuilder.cs`，确认英文 Rules 完全一致。

**Dependencies:** Task 5

**Files likely touched:**
- `windows/src/Option1.Core/PromptBuilder.cs`
- `windows/src/Option1.Core/TranslationCoordinator.cs`
- `windows/tests/Option1.Core.Tests/PromptBuilderTests.cs`
- `windows/tests/Option1.Core.Tests/TranslationCoordinatorTests.cs`

**Estimated scope:** Medium (4 files)

---

### [x] Task 7：Windows App — `HotkeyManager` 2 槽位注册、`App.xaml.cs` 双槽位触发、`TrayIconManager` 与 `MainViewModel` 重构

**Description:** 将 Windows 应用层热键管理、触发入口、托盘菜单/Tooltip 及 `MainViewModel` 收敛为 2 槽位独立风格模型，保留 Windows 浮窗防自抓焦点归还逻辑（`60ms`）。

**Acceptance criteria:**
- [x] `HotkeyManager` 仅注册 `InPlaceSlotId = 1` 与 `PopupSlotId = 2`，冲突与注册失败提示使用「原地翻译快捷键」「浮窗对照快捷键」，无第 3 槽位。
- [x] `App.xaml.cs` 将 `InPlaceTriggered` 接到 `(Config.Persona.ResolvedInPlaceMode, TranslationPresentation.Auto)`、`PopupTriggered` 接到 `(Config.Persona.ResolvedPopupMode, TranslationPresentation.ResultCard)`，保留 `RestoreHostFocusAsync` 保护；浮窗内重译通过 `ResolveMode(selection)` 走对应风格。
- [x] `TrayIconManager` 与 `MainViewModel` 更新为 2 槽位展示（`原地翻译（风格） Ctrl+1` / `浮窗对照（风格） Ctrl+2`），`MainViewModel` 拆分 `InPlaceSelection`、`PopupSelection` 与提示词页编辑器专用 `EditingSelection`。

**Verification:**
- [x] Windows Core 全量 xUnit 测试通过。
- [x] Build succeeds: `dotnet build windows/src/Option1.App/Option1.App.csproj -p:EnableWindowsTargeting=true`
- [x] 静态核对：`TrayIconManager.cs` 与 `HotkeyManager.cs` 中无 `Ctrl+3`、`口语模式` 或 `Persona` 文案。

**Dependencies:** Task 5, Task 6

**Files likely touched:**
- `windows/src/Option1.App/Services/HotkeyManager.cs`
- `windows/src/Option1.App/App.xaml.cs`
- `windows/src/Option1.App/Services/TrayIconManager.cs`
- `windows/src/Option1.App/ViewModels/MainViewModel.cs`

**Estimated scope:** Medium (4 files)

---

### [x] Task 8：Windows App — `QuickTranslatePage`、`PromptsPage` 与 `TranslationResultWindow` 去 `Persona/语域` 化与双槽位独立风格选择

**Description:** 更新 Windows WPF 设置页面与浮窗卡片：快捷翻译页收敛为 2 组快捷键录键 + 2 组独立翻译风格下拉框，提示词页去 `Persona` 改用「翻译风格预设」并在 6 张磁贴上标示当前绑定快捷键，浮窗核对无残留旧文案。

**Acceptance criteria:**
- [x] `QuickTranslatePage.xaml(.cs)` 仅展示 2 组快捷键（「原地翻译」默认 `Ctrl+1`、「浮窗对照」默认 `Ctrl+2`），策略卡增加「原地翻译风格」与「浮窗对照风格」下拉框，顶部说明与只读浮卡副标题同步更新且无 `Ctrl+3` / `Persona` / `语域`。
- [x] `PromptsPage.xaml(.cs)` 标题改为「翻译风格预设」，点击 6 张风格磁贴仅切换编辑器当前编辑对象（`EditingSelection`），并在磁贴或右上角清晰标示 `Ctrl+1` / `Ctrl+2` 当前绑定关系。
- [x] `TranslationResultWindow.xaml(.cs)` 保持浮窗对照与只读浮卡完整交互，核对并清理所有面向用户的 `Persona` / `语域` 文案。

**Verification:**
- [x] Windows Core 全量 xUnit 测试通过。
- [x] Build succeeds: `dotnet build windows/src/Option1.App/Option1.App.csproj -p:EnableWindowsTargeting=true`
- [x] 静态核对：搜索 `windows/src/Option1.App` 确认面向用户 UI 文案零 `Persona` / `语域` / `Ctrl+3` 残留。

**Dependencies:** Task 7

**Files likely touched:**
- `windows/src/Option1.App/Views/QuickTranslatePage.xaml`
- `windows/src/Option1.App/Views/QuickTranslatePage.xaml.cs`
- `windows/src/Option1.App/Views/PromptsPage.xaml`
- `windows/src/Option1.App/Views/PromptsPage.xaml.cs`
- `windows/src/Option1.App/Views/TranslationResultWindow.xaml.cs`

**Estimated scope:** Medium (5 files)

---

## Checkpoint 2：Windows 端闭环验收

- [x] Windows Core 测试程序集由进程内 xUnit 执行，67 项通过，0 项失败或跳过。常规命令 `dotnet test windows/tests/Option1.Core.Tests/Option1.Core.Tests.csproj` 在本次沙箱中因 VSTest 无法监听本地端口而中止。
- [x] `dotnet build windows/src/Option1.App/Option1.App.csproj -p:EnableWindowsTargeting=true` 零报错
- [x] 静态检查 `windows/src/Option1.App` 用户可见文案无 `Persona` / `语域` / `Ctrl+3`

---

## Phase 3：文档同步与全量回归

### [x] Task 9：`PRODUCT.md` / `README.zh-CN.md` / `README.md` 同步与双端全量回归核对

**Description:** 将 `PRODUCT.md`、中文与英文 README 更新为新的 2 槽位独立风格模型（macOS `⌥1`/`⌥2`、Windows `Ctrl+1`/`Ctrl+2`）、去 `Persona/语域` 中文表述以及底层错字/口水词自动容错说明，并执行双端全量单测与构建回归。

**Acceptance criteria:**
- [x] `PRODUCT.md`、`README.zh-CN.md`、`README.md` 准确描述 2 槽位快捷键（`⌥1`/`Ctrl+1` 原地翻译默认口语化、`⌥2`/`Ctrl+2` 浮窗对照默认书面、各自独立选择翻译风格）、老三槽位配置升级说明及错字/无实义口水词容错特性，不再出现过时的 `⌥3` / `Ctrl+3` 介绍。
- [x] 中文面向用户文档（`PRODUCT.md`、`README.zh-CN.md`）统一改用「翻译风格 / 风格预设」，去掉生硬的 `Persona / 语域` 措辞。
- [x] 双端核心测试与构建命令全部回归通过，且双端 UI 源码扫描无残留旧文案。

**Verification:**
- [x] 全量测试通过：macOS 使用 `swift test`，Windows Core 使用进程内 xUnit（见 Checkpoint 2）。
- [x] Build succeeds: `swift build && dotnet build windows/src/Option1.App/Option1.App.csproj -p:EnableWindowsTargeting=true`
- [x] 静态核对：全仓 grep 核对 `Sources/Option1App`、`windows/src/Option1.App`、`PRODUCT.md`、`README.zh-CN.md`、`README.md` 仅在文档升级说明中提及旧第三键，当前功能文案无 `语域` 或 `Persona`。

**Dependencies:** Task 4, Task 8

**Files likely touched:**
- `PRODUCT.md`
- `README.zh-CN.md`
- `README.md`

**Estimated scope:** Small (3 files)

---

## Checkpoint 3：最终完成核对

- [x] 全部 9 个 Task 验收标准全部勾选完成
- [x] macOS 与 Windows 核心单测、应用构建全绿
- [ ] 待人工实机核对（macOS、Windows）：用旧三槽位配置升级，核对前两个自定义键位、原选定风格、API Key 和全部提示词。分别改键、尝试重复键位，再单独恢复默认。
- [ ] 待人工实机核对（macOS、Windows）：为两个快捷键选择不同风格。用原地翻译替换选区和整框并撤回，再在网页或 PDF 选区开关只读浮卡，核对弹卡行为及快捷键徽章。
- [ ] 待人工实机核对（macOS、Windows）：关闭只读浮卡后，用浮窗对照翻译只读选区及未选中文字的输入框，核对原文保留、卡内换风格重译、复制、`Esc` 和点击外部关闭。
- [ ] 待人工实机核对（macOS、Windows）：翻译一段含明显错字、语音转写笔误和口头填充词的文本，核对译文纠错、去噪和保留原文情绪的效果。
