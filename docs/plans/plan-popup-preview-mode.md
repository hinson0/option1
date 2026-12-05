# Implementation Plan: 浮窗对照翻译模式（⌥3 / Ctrl+3）

## Overview

在 macOS 与 Windows 双端同步新增第 3 个全局快捷键翻译模式（macOS 默认 `⌥3`，Windows 默认 `Ctrl+3`）。用户在任意可编辑输入框或只读区域触发该快捷键时，延续既有抓字策略（有选区抓选区，无选区抓取当前输入框全部内容），默认复用当前选中的 Persona 风格（同 `⌥2` / `Ctrl+2`），但**绝不原地替换原文**，而是直接弹出轻量译文浮窗，方便对照原文检查译文、临时切换其他风格重译及一键复制。

### 范围边界（已确认）
- **In scope**：双端三槽位全局快捷键（`colloquial` / `persona` / `popup`）、强制浮窗呈现分支、浮窗标题动态区分、三槽位录键与冲突校验、老 2-slot 配置文件向后兼容、双端核心单元测试及产品/双语 README 同步。
- **Out of scope**：不新增第三套独立提示词或风格体系；浮窗不加「一键替换原文」按钮；不做浮窗钉住常驻或交互大改版（沿用现有只读译文浮窗，仅根据触发模式切换标题文案）。

## Dependency Graph

```text
Phase 1 (macOS 端闭环)
  Task 1: Option1Core HotkeyBinding 三槽位 + 老配置兼容 + 单测
      │
      ├── Task 2: Option1Core TranslationPresentation + Coordinator 强制浮窗分支 + 单测
      │       │
      │       └── Task 3: Option1App HotkeyManager / Option1AppMain / TranslationResultPanel
      │
      └── Task 4: Option1App ViewModel + QuickTranslateTabView + PromptsTabView

Phase 2 (Windows 端闭环，可与 Phase 1 并行)
  Task 5: Option1.Core HotkeyBinding 三槽位 + ConfigStore 兼容 + 单测
      │
      ├── Task 6: Option1.Core TranslationPresentation + Coordinator 强制浮窗分支 + 单测
      │       │
      │       └── Task 7: Option1.App HotkeyManager / App / TrayIconManager / TranslationResultWindow
      │
      └── Task 8: Option1.App MainViewModel + QuickTranslatePage + PromptsPage

Phase 3 (文档与全量回归)
  Task 9: 双语 README / PRODUCT.md 同步与双端回归核对（依赖 Phase 1 & Phase 2）
```

## Architecture Decisions

- **正交引入 `TranslationPresentation` 枚举，不污染 `TranslationMode`**：
  - `TranslationMode` 仅表达提示词/语域（`colloquial` vs `persona`），继续由 `PromptBuilder` 与 `TranslationClient` 消费，无需改动提示词构建链路。
  - 新增 `TranslationPresentation`（macOS：`TranslationPresentation.auto` / `.resultCard`；Windows：`TranslationPresentation.Auto` / `ResultCard`），作为 `TranslationCoordinator.trigger(..., presentation: .auto)` / `TriggerAsync(..., presentation: TranslationPresentation.Auto)` 与 `TranslationCardPayload` 的可选/默认字段，保持老调用点与既有单元测试零破坏。
  - 输出分支统一由以下规则判定：
    `shouldShowResultCard = (presentation == .resultCard) || (!captured.isEditableTarget && config.translation.showCardOnReadOnly)`
    因此按 `⌥3` / `Ctrl+3` 触发时，无论目标是否可编辑、也无论用户是否关闭了「只读区自动弹出译文浮卡」开关，都强制弹出译文浮窗、永不粘贴替换，并在弹窗前立刻恢复原剪贴板。

- **配置结构与老配置向后兼容（`hotkeys.popup`）**：
  - macOS：`HotkeyBinding.defaultPopup = HotkeyBinding(keyCode: 20, modifiers: [.option])`（`kVK_ANSI_3 = 20`，展示为 `⌥3`）；`HotkeyConfig` 新增 `public var popup: HotkeyBinding = .defaultPopup`，并**显式实现 `init(from decoder: Decoder)`**，对缺失的 `popup` 字段回退 `.defaultPopup`，避免老 2-slot `~/.option1/config.json` 解码失败丢失用户自定义的 `⌥1` / `⌥2`。
  - Windows：`HotkeyBinding.DefaultPopup = new(0x33, HotkeyModifiers.Control)`（`VK_3 = 0x33`，展示为 `Ctrl+3`）；`HotkeyConfig` 新增 `Popup` 属性，并在 `ConfigStore.DecodeResilient` 中通过 `rawHotkeys.Popup ?? HotkeyBinding.DefaultPopup` 保证老 2-slot `%AppData%\option1\config.json` 无损升级。

- **三槽位冲突校验**：
  - 双端 `HotkeyBinding.validate` / `Validate` 新增接收集合的重载（保留既有单参数重载兼容现有单测），错误提示统一更新为 `"快捷键与其他槽位重复"`；任一槽位录键或恢复默认时，均校验其余两个槽位。

- **浮窗标题动态区分与界面复用**：
  - `TranslationCardPayload` 携带 `presentation`（默认 `.auto`）。UI 层（macOS `TranslationResultPanel` / Windows `TranslationResultWindow`）在 `presentation == .resultCard` 时标题显示 `"浮窗对照译文"`，`.auto` 时保持 `"只读选区译文"`；左上角快捷键 badge 自动展示 `payload.hotkeyDisplay`（`⌥3` / `Ctrl+3`）。

- **Windows 连续触发浮窗防自抓**：
  - Windows `App.xaml.cs` 统一封装异步触发入口：若 `_resultWindow?.IsVisible == true`，先 `await _resultWindow.HideAsync()` 归还前台焦点并等待 `60ms`，再调用 `_coordinator.TriggerAsync(...)`，与 macOS `Option1AppMain.swift` 的焦点归还保护对齐。

- **抓字行为保持零侵入**：
  - `TextInteractor.captureSelectionOrWholeBox()` / `SystemTextInteractor.CaptureSelectionOrWholeBoxAsync()` 保持不变（有选区抓选区，无选区全选整框复制），不额外合成方向键取消全选，避免破坏宿主光标或误触第三方编辑器快捷键。

## Task List

### Phase 1: macOS 端闭环
- [x] Task 1: macOS Core — `HotkeyBinding` 三槽位与 `HotkeyConfig` 老配置兼容解码
- [x] Task 2: macOS Core — `TranslationPresentation` 与 `TranslationCoordinator` 强制浮窗调度
- [x] Task 3: macOS App — `⌥3` 热键注册、触发接线、菜单栏文案与浮窗标题区分
- [x] Task 4: macOS App — 设置窗口新增「浮窗对照模式」录键槽位、三槽位冲突校验与文案同步

### Checkpoint: macOS 端闭环验收
- [x] `swift test` 全部通过，`swift build` 零报错
- [ ] `⌥1` / `⌥2` / `⌥3` 在输入框（选区/整框）与只读区端到端手动验收通过（待人工实机验真）

### Phase 2: Windows 端闭环
- [x] Task 5: Windows Core — `HotkeyBinding` 三槽位与 `ConfigStore` 老配置兼容解码
- [x] Task 6: Windows Core — `TranslationPresentation` 与 `TranslationCoordinator` 强制浮窗调度
- [x] Task 7: Windows App — `Ctrl+3` 热键注册、触发焦点归还、托盘菜单与浮窗标题区分
- [x] Task 8: Windows App — 设置窗口新增「浮窗对照模式」录键槽位、三槽位冲突校验与文案同步

### Checkpoint: Windows 端闭环验收
- [x] `dotnet test windows/tests/Option1.Core.Tests/Option1.Core.Tests.csproj` 全部通过
- [x] Windows WPF 编译验证通过（`dotnet build windows/src/Option1.App/Option1.App.csproj -p:EnableWindowsTargeting=true`）；Windows 真机 `Ctrl+3` 手动交互待人工实机验真

### Phase 3: 文档与全量回归
- [ ] Task 9: 双语文档同步与全量回归核对

### Checkpoint: Complete
- [ ] 全部 9 个 Task 完成，双端核心单测与构建全部通过
- [ ] 准备代码评审与打包发布

## Risks and Mitigations

| Risk | Impact | Mitigation |
|------|--------|------------|
| 老 2-slot `config.json` 升级缺 `popup` 字段导致解码失败重置用户快捷键 | High | macOS `HotkeyConfig` 显式实现 `init(from:)` 缺省回退；Windows `ConfigStore.DecodeResilient` 对 `Popup` 做 null 回退；双端补充老 JSON 解码单测 |
| 老用户已将 `⌥1` / `⌥2`（或 `Ctrl+1` / `Ctrl+2`）自定义为 `⌥3` / `Ctrl+3`，升级后注册冲突 | Med | 注册失败时通过既有 `hotkeyError` 提示具体冲突槽位并引导改键；设置页录键与复位均校验三槽位唯一性 |
| 无选区触发 `⌥3` / `Ctrl+3` 时会执行全选复制抓字，关闭浮窗回输入框后全文保持选中状态 | Low | 刻意不私自合成方向键以免破坏光标位置或触发目标应用热键；属预期行为，在手动验收中核对无副作用 |
| Windows 上浮窗已打开时再次按快捷键，可能误抓浮窗自身文本 | Med | 在 `App.xaml.cs` 统一封装触发逻辑：若 `_resultWindow.IsVisible`，先 `await _resultWindow.HideAsync()` 归还焦点并等待 `60ms` 再启动翻译 |
| macOS 本机无 Windows WPF 编译环境，无法直接运行 `Option1.App.csproj` 编译 | Med | 本机运行 `dotnet test windows/tests/Option1.Core.Tests/Option1.Core.Tests.csproj` 验证 `Option1.Core`；Windows App 端严格对齐 XAML/C# 并在 Windows 环境或 CI 验证构建与交互 |

## Open Questions

无（需求细节、默认风格复用、浮窗交互边界与双端同步范围均已确认）。
