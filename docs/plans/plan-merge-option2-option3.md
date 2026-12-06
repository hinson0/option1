# Implementation Plan: 合并 Option+2 与 Option+3、双槽位独立风格与提示词去噪

## Overview

将 macOS 与 Windows 双端从 3 组全局快捷键收敛为 2 组按交互方式分工、且各自独立绑定翻译风格的快捷键：
- **槽位 1 — 原地翻译**（默认 macOS `⌥1` / Windows `Ctrl+1`，默认风格「口语化」）：可编辑输入框内原地替换原文（支持撤回）；在网页/PDF 等只读选区继续按「只读区域自动弹出译文浮卡」开关弹出只读译文卡片。
- **槽位 2 — 浮窗对照**（默认 macOS `⌥2` / Windows `Ctrl+2`，默认风格「书面」）：完全承接原 `⌥3` / `Ctrl+3` 的浮窗对照能力，有选区翻选区、无选区翻整框，始终弹出「浮窗对照译文」卡片并保留原文不替换。
- **取消原 `⌥2`（独立 Persona 原地替换）与原 `⌥3` / `Ctrl+3` 槽位**。
- **全端 UI 文案去 `Persona / 语域` 化**：面向用户的设置页、提示词页、菜单栏/托盘菜单、错误提示与文档统一改用自然直白的中文表达「翻译风格 / 风格预设」。
- **底层 Prompt 全局容错去噪**：在双端 `PromptBuilder` 的全局 Rules 中新增温和规则，自动结合上下文纠正明显错别字/同音字/语音转写笔误，并过滤无实义口头填充词，同时保留原文真实情绪与语气。

### 范围边界（已确认）
- **In scope**：双端 2 槽位快捷键与独立风格配置模型、老三槽位 `config.json` 无损迁移、双端 `PromptBuilder` 全局错字与无实义口水词过滤规则、双端设置页/提示词页/菜单栏与托盘/浮窗 UI 调整及去 `Persona/语域` 文案、双端单测与 `PRODUCT.md` / 双语 `README` 同步。
- **Out of scope**：不保留第 3 个快捷键；不支持新增多套自定义风格（复用现有 6 套风格池）；不改动浮窗卡片操作边界（保留卡片内切风格重译、复制、`Esc` 与点击外部关闭，不加「替换原文」按钮）；不激进删除表达情绪的有效语气词；不改动大模型配置、自动更新、辅助功能权限监控等无关模块。

## Dependency Graph

```text
Phase 1 (macOS 端闭环)
  Task 1: Option1Core HotkeyConfig(2槽位迁移) + PersonaConfig(双槽位风格绑定) + 单测
      │
      ├── Task 2: Option1Core PromptBuilder(全局错字/口水词规则) + TranslationCoordinator(2槽位徽章) + 单测
      │       │
      │       └── Task 3: Option1App HotkeyManager + Option1AppMain(双槽位触发/菜单栏双风格) + Option1ViewModel
      │               │
      │               └── Task 4: Option1App QuickTranslateTabView + PromptsTabView + TranslationResultPanel(UI去Persona)

Phase 2 (Windows 端闭环，架构与 Phase 1 严格对齐)
  Task 5: Option1.Core HotkeyConfig(2槽位迁移) + PersonaConfig/ConfigStore(双槽位风格绑定) + 单测
      │
      ├── Task 6: Option1.Core PromptBuilder(全局错字/口水词规则) + TranslationCoordinator(2槽位徽章) + 单测
      │       │
      │       └── Task 7: Option1.App HotkeyManager + App.xaml.cs + TrayIconManager + MainViewModel
      │               │
      │               └── Task 8: Option1.App QuickTranslatePage + PromptsPage + TranslationResultWindow(UI去Persona)

Phase 3 (文档与全量回归)
  Task 9: PRODUCT.md / README.zh-CN.md / README.md 同步 + 全量测试与 UI 残留文案扫雷（依赖 Phase 1 & Phase 2）
```

## Architecture Decisions

- **2 槽位 `HotkeyConfig` 新旧 Schema 零歧义迁移**：
  - 新版 `HotkeyConfig` 仅保留 2 个属性：`inPlace` / `InPlace`（默认 `⌥1` / `Ctrl+1`）与 `popup` / `Popup`（默认 `⌥2` / `Ctrl+2`）。
  - JSON 序列化键名为 `"inPlace"` 与 `"popup"`。
  - **解码兼容规则（防旧 `⌥3` 残留）**：
    - 当 JSON 存在 `"inPlace"` 键时，按新 Schema 解码 `"inPlace"`（缺省回退 `⌥1`/`Ctrl+1`）和 `"popup"`（缺省回退 `⌥2`/`Ctrl+2`）。
    - 当 JSON **不存在** `"inPlace"` 键（旧 2 槽位或旧 3 槽位配置）时，按旧 Schema 迁移：`inPlace` 取旧 `"colloquial"`（回退默认 `⌥1`/`Ctrl+1`），`popup` 直接接管旧 `"persona"`（回退默认 `⌥2`/`Ctrl+2`），**显式丢弃旧 `"popup"`（`⌥3`/`Ctrl+3`）**。这样既保住老用户的 `⌥1`/`⌥2` 自定义键位，又确保默认三槽位用户升级后立即从 `⌥3` 迁移到 `⌥2`。
  - 保留代码内兼容校验：`HotkeyBinding.validate` / `Validate` 在 2 槽位下继续拦截彼此重复（提示 `"快捷键与其他槽位重复"`）。

- **`PersonaConfig` 双槽位独立风格绑定与老配置迁移**：
  - 保留顶层 JSON 键 `"persona"`、内部类型 `PersonaPreset` / `ActivePersonaSelection`、`customText` 与 `presetPrompts`（现有 6 套风格：口语化、书面、计算机、医疗、学术、自定义，零数据丢失）。
  - 用两个独立字段替代原单一 `selection`：
    - `inPlaceSelection` / `InPlaceSelection`：默认 `.preset(.colloquial)` / `PersonaPreset.Colloquial`（口语化）。
    - `popupSelection` / `PopupSelection`：默认 `.preset(.formal)` / `PersonaPreset.Formal`（书面）。
  - **解码兼容规则**：
    - 当 JSON 存在 `"inPlaceSelection"` 或 `"popupSelection"` 时按新字段解码（缺省分别回退口语化 / 书面）。
    - 当两者均缺失（老配置，含旧 `"selection"`）时：`inPlaceSelection` 固定迁为「口语化」（老用户按 `⌥1`/`Ctrl+1` 行为零突变）；`popupSelection` 继承旧 `"selection"`（缺省或损坏则回退「书面」）。
  - 提供 `resolvedMode(for:)` / `ResolveMode(selection)`，以及便捷属性 `resolvedInPlaceMode` / `resolvedPopupMode`。

- **「提示词」页职责与「快捷翻译」页风格选择解耦**：
  - 「提示词」页变为纯**翻译风格提示词库与编辑器**：点选 6 张风格卡片仅切换当前正在编辑的提示词（ViewModel 局部状态 `editingSelection`，不再覆盖快捷键绑定）；每张卡片右上角动态标注当前被哪些快捷键使用（如 `⌥1`、`⌥2` 或 `⌥1 · ⌥2`，Windows 对应 `Ctrl+1` / `Ctrl+2`）。
  - 「快捷翻译」页「翻译策略」卡片提供两行独立的风格下拉选择器：**「原地翻译风格」**（绑定给槽位 1）与**「浮窗对照风格」**（绑定给槽位 2），实时保存生效。
  - macOS 菜单栏轻量快捷菜单拆分为两组清晰子菜单（「原地翻译风格（⌥1）」与「浮窗对照风格（⌥2）」）；Windows 托盘悬停提示与右键状态项同步展示 2 个槽位及其当前绑定风格。

- **协调器浮卡快捷键徽章简化**：
  - `TranslationCoordinator` 不再根据 `TranslationMode` 猜测触发快捷键（因为槽位 1 现在也可以绑定「书面」「计算机」等非口语风格），统一按 `presentation` 判定：
    `presentation == .resultCard` → `config.hotkeys.popup`，否则 → `config.hotkeys.inPlace`。

- **底层 `PromptBuilder` 全局错字与无实义口水词过滤规则（方案 A）**：
  - 双端 `PromptBuilder` 在 `ToEnglish` 与 `Auto` 两条 system prompt 的 Rules 中统一追加第 4 条：
    `4. Silently infer and correct obvious typos, homophone mistakes, or speech-to-text errors from context. Omit meaningless filler words and verbal disfluencies (e.g. "嗯", "呃", "那个", "就是说", "uh", "um"), while preserving genuine tone and emotional nuance.`
  - 同步将 system prompt 中的 `Target style / persona:` 精简为 `Target style:`，前后一致。

- **全端面向用户文案去 `Persona / 语域` 化**：
  - 统一术语表：
    - 槽位 1：`原地翻译`（副标题说明可编辑区直替、只读区按开关弹浮卡）
    - 槽位 2：`浮窗对照`（副标题说明有选区翻选区、无选区翻整框，保留原文不替换）
    - 风格体系：`翻译风格` / `风格预设`（不再出现 `Persona` 或 `语域`）

## Task List

### Phase 1: macOS 端闭环
- [x] Task 1: macOS Core — `HotkeyConfig` 2 槽位迁移与 `PersonaConfig` 双槽位独立风格绑定 + 单测
- [x] Task 2: macOS Core — `PromptBuilder` 全局错字/口水词过滤规则与 `TranslationCoordinator` 2 槽位徽章 + 单测
- [x] Task 3: macOS App — `HotkeyManager` 2 槽位注册、`Option1AppMain` 双槽位触发/菜单栏双风格与 `Option1ViewModel` 重构
- [x] Task 4: macOS App — 设置页、提示词页与浮窗 UI 去 `Persona/语域` 化与双槽位独立风格选择

### Checkpoint 1: macOS 端闭环验收
- [x] `swift test` 通过全部 77 项测试，`swift build` 零报错
- [x] macOS 端静态扫雷确认 `Sources/Option1App` 用户可见文案无 `Persona` / `语域` / `⌥3` 残留

### Phase 2: Windows 端闭环
- [x] Task 5: Windows Core — `HotkeyConfig` 2 槽位迁移与 `PersonaConfig`/`ConfigStore` 双槽位独立风格绑定 + 单测
- [x] Task 6: Windows Core — `PromptBuilder` 全局错字/口水词过滤规则与 `TranslationCoordinator` 2 槽位徽章 + 单测
- [x] Task 7: Windows App — `HotkeyManager` 2 槽位注册、`App.xaml.cs` 双槽位触发、`TrayIconManager` 与 `MainViewModel` 重构
- [x] Task 8: Windows App — `QuickTranslatePage`、`PromptsPage` 与 `TranslationResultWindow` 去 `Persona/语域` 化与双槽位独立风格选择

### Checkpoint 2: Windows 端闭环验收
- [x] Windows Core 全量 67 项测试通过。沙箱禁止 VSTest 监听本地端口，改用进程内 xUnit 运行同一测试程序集。
- [x] `dotnet build windows/src/Option1.App/Option1.App.csproj -p:EnableWindowsTargeting=true` 零报错

### Phase 3: 文档同步与全量回归
- [x] Task 9: `PRODUCT.md` / `README.zh-CN.md` / `README.md` 同步与双端全量回归核对

### Checkpoint 3: Complete
- [x] 全部 9 个 Task 完成，双端构建与测试全绿
- [ ] 待人工实机核对：在 macOS 和 Windows 上验证旧配置升级、两套快捷键与独立风格、只读浮卡开关、卡片交互及实际译文的纠错和语气。详见 [任务清单](./todo-merge-option2-option3.md)。

## Risks and Mitigations

| Risk | Impact | Mitigation |
|------|--------|------------|
| 老三槽位 `config.json` 中同时存在 `"persona": ⌥2` 与 `"popup": ⌥3`，若直接按 `"popup"` 解码会导致老用户升级后依然停留在 `⌥3` | High | 新 Schema 写入 `"inPlace"` + `"popup"`；解码时仅在存在 `"inPlace"` 时读新 `"popup"`，无 `"inPlace"` 时强制从旧 `"persona"` 迁入新 `popup` 并丢弃旧 `"popup"`；双端单测覆盖旧 2 槽位、旧 3 槽位默认/自定义、新 2 槽位四种样本 |
| 槽位 1（`⌥1`/`Ctrl+1`）改选「书面」等非口语风格后，在只读区弹浮卡时左上角徽章若继续按 `TranslationMode` 判断会误显示 `⌥2` | Med | `TranslationCoordinator` 统一改为按 `presentation` 判定徽章（`.resultCard` → `popup`，`.auto` → `inPlace`），并补单测验证「`⌥1` 绑书面风格在只读区弹卡仍显示 `⌥1`」 |
| 「提示词」页点击卡片若仍绑定到某个快捷键槽位，会导致用户只想查看/编辑「学术」提示词时不小心改掉了 `⌥1` 或 `⌥2` 的生效风格 | Med | ViewModel 拆分出仅用于编辑器的 `editingSelection` 状态，点击提示词卡片只切换编辑器内容；切换槽位风格统一通过「快捷翻译」页下拉框或菜单栏子菜单完成 |
| 底层 Prompt 去口水词规则写得过猛可能削弱情绪语气或误删代码/引号内容 | Med | 规则明确限定「obvious typos / meaningless filler words」且显式要求「preserving genuine tone and emotional nuance」，与现有“保留代码标识符与 URL”规则并列，单测锁定关键约束语句 |
| macOS 本机无法运行 Windows WPF 界面手工交互 | Low | 本机通过 `dotnet test` + `dotnet build ... -p:EnableWindowsTargeting=true` 确保编译和核心逻辑全绿，并提供清晰的 Windows 真机核对清单 |

## Open Questions

无（所有交互边界、默认风格、老配置迁移策略、UI 去 `Persona` 文案与方案 A 底层去噪规则均已与杨子确认）。
