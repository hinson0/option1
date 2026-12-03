# Product

<!-- impeccable:product-schema 1 -->

## Platform

ios

## Users

中英双语高频沟通的 macOS 开源用户（如开发者、跨境或外企办公人士、高频使用英文聊天工具与 AI 对话框的用户），同时兼顾作者本人的日常高频自用。典型场景是在微信、Slack、浏览器输入框、AI 对话框、代码编辑器、网页或只读文档中打字和阅读时，需要秒级中英转换且不想打断当前输入与阅读心流。

## Product Purpose

`option1`（原名 `smart1`）是一款极轻、无打扰的 macOS 原生菜单栏实时翻译工具。用户无需切换窗口、无需打开独立翻译软件：

1. **可编辑区原地直替**：在任意输入框打完文字后无需选中（或手动选中局部），直接按全局快捷键（默认 `⌥1` / `⌥2`）即可原地替换为译文。
2. **只读选区浮卡翻译**：在网页、PDF、聊天记录等只读区域选中文字后，同样直接按 `⌥1` / `⌥2`（无烦人的自动划词浮条），自动识别只读状态并弹出轻量悬浮译文卡片，支持查看、切换风格、一键复制与 `Esc` 关闭。

## Positioning

把默认快捷键 `⌥1` 直接做成产品名与心智锚点：零窗口切换、零剪贴板污染、零第三方依赖（空闲约 14 MB 物理内存、无 Dock 图标）、零冗余划词弹窗。同一组 `⌥1` / `⌥2` 肌肉记忆同时打通「输入框原地直替」与「只读区选中浮卡翻译」，并以豆包输入法 macOS 端为界面结构与交互顺手度标杆。

## Operating Context

- **运行环境**：macOS 14+ 原生桌面菜单栏应用（Apple Silicon `arm64` + Intel `x86_64`，`LSUIElement = true`，无 Dock 图标）。
- **核心界面触面（全部为 Operate 模式）**：
  1. **macOS 独立主窗口（左侧导航栏 + 右侧深/浅炭灰分组卡片）**：包含 4 个一级栏目——「快捷翻译」「提示词」「大模型」「通用与外观」，以及左下角辅助功能与模型就绪状态锚点。点击菜单栏图标可打开主窗口或快捷切换。
  2. **不抢焦状态浮窗 HUD（`NSPanel`）**：快捷键触发翻译时的极轻瞬态进度、错误或切窗取消提示。
  3. **只读选区悬浮译文卡片（`NSPanel`）**：在只读区选中文字按 `⌥1` / `⌥2` 时弹出，展示译文结果，支持切换风格、一键复制与 `Esc` 秒关，绝不破坏原剪贴板。
- **系统集成与工具链**：Swift 6 + SwiftPM（仅依赖 macOS Command Line Tools，无需 Xcode）、`AppKit`、`SwiftUI`、`Carbon`（全局热键）、`CoreGraphics`/`ApplicationServices`（辅助功能权限与私有事件源抓字/粘贴）、OpenAI 兼容 HTTP 接口（默认 DeepSeek）。

## Capabilities and Constraints

- **全仓彻底改名为 `option1`**：涵盖 UI 展示名、`.app` 产物名（`option1.app`）、Swift 模块名（`Option1Core` / `Option1App` / `Option1CoreTests`）、Bundle ID、LaunchAgent 标签及配置目录（`~/.option1/config.json`，并自动兼容迁移既有 `~/.smart1/config.json`）。
- **零第三方依赖与极轻架构**：仅使用 Apple 原生框架，不引入第三方依赖包，保持低内存占用与快速编译。
- **完整保留既有核心功能**：
  - 2 组可自定义、热更新生效的全局快捷键（槽位 1 口语模式默认 `⌥1`，槽位 2 Persona 模式默认 `⌥2`，支持 `Esc` 取消录制、冲突校验与一键恢复默认）；
  - 选中优先防误触（长文档/编辑器选中局部时仅替换选中文本）；
  - 6 个 Persona 标签（内置 `口语化`、`书面`、`计算机`、`医疗`、`学术` 与 `自定义`）及下方可拖拽调高的实时保存提示词编辑器，支持一键恢复默认/清空；
  - API Key（留空自动回退读取 `DEEPSEEK_API_KEY`）、Base URL、Model 配置与「测试连接」验证；
  - 剪贴板全类型深度快照与还原、原生 `⌘Z` 撤回、请求期间切窗自动取消防误贴、开机自启（LaunchAgent）。
- **新增只读选区 `⌥1` / `⌥2` 浮卡翻译**：在网页、PDF、文档等只读区选中文字后直接按 `⌥1` / `⌥2`，通过 macOS Accessibility 识别只读上下文并弹出轻量译文浮卡（不自动弹鼠标划词条，保持交互极简）；可编辑区选中局部则继续保持原地直替。
- **待确认的产品细节**：只读区选中英文按 `⌥1` / `⌥2` 时默认采用「自动中↔英互译」还是「固定中→英」（提供配置项，默认推荐自动互译）。

## Brand Commitments

- **产品名称**：`option1`（全小写，直接呼应默认快捷键 `⌥1`）。
- **界面架构与风格基准（用户贴图锁定）**：对标豆包输入法 macOS 端独立设置主窗口——融合交通灯的左侧导航侧边栏 + 右侧深炭灰（兼配浅色）圆角分组卡片 + 顶部场景实时预览卡 + 宽胶囊录键复位控件。

## Evidence on Hand

- 现有纯逻辑核心与 Swift Testing 单元测试：`Sources/Smart1Core/`、`Tests/Smart1CoreTests/`
- 现有旧版 macOS 菜单栏 UI 与适配层：`Sources/Smart1App/PopoverView.swift`、`Sources/Smart1App/StatusHUD.swift`、`Sources/Smart1App/ShortcutRecorderView.swift`、`Sources/Smart1App/Smart1AppMain.swift`
- 既有规格与双语文档：`docs/specs/SPEC.md`、`README.zh-CN.md`、`README.md`
- 缺失项（后续不可编造）：无第三方用户评价、无对外公开下载量数据、无虚构性能基准对比。

## Product Principles

1. **心流零打断**：无论快捷键直替还是划词译卡，绝不抢占宿主输入焦点、绝不污染剪贴板、绝不误贴到其他窗口。
2. **一触即达，常隐于无**：日常静默驻留菜单栏；唤出面板或划词浮条时，高频操作一眼可达，低频设置干净收纳。
3. **原生克制，细节见功力**：守住 macOS 原生控件直觉与极轻架构，同时在排版节奏、状态反馈与微交互上做到现代桌面工具的精致水准。
4. **状态诚实，可逆安心**：权限未授、Key 缺失、翻译进行中、切窗取消、网络失败都给出清晰克制且一步可恢复的反馈。

## Accessibility & Inclusion

- 完整适配 macOS 浅色模式（Light Mode）与深色模式（Dark Mode）及高对比度环境；
- 尊重系统「减少动态效果（Reduce Motion）」偏好；
- 关键操作支持完整键盘流（录键、`Esc` 取消录制或关闭浮窗、`⌘Z` 撤回译文）。
