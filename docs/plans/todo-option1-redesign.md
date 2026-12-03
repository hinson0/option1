# 任务清单：option1 全仓改名、独立主窗口重设计与只读选区浮卡翻译

对应计划：`docs/plans/plan-option1-redesign.md` | 对应规格：`docs/specs/SPEC-option1-redesign.md`

---

## Task 1：迁移 SwiftPM 工程与核心模块符号至 `Option1*`

**任务说明：** 将包名、Target、源码与测试目录由 `smart1` / `Smart1Core` / `Smart1App` / `Smart1CoreTests` 迁移为 `option1` / `Option1Core` / `Option1App` / `Option1CoreTests`，同步更名核心公开类型（`Smart1Error` → `Option1Error`、`Smart1ViewModel` → `Option1ViewModel`、`Smart1AppDelegate` → `Option1AppDelegate` 等），本任务不做新功能改动，确保基线零回归。

**验收标准：**
- [x] `Package.swift` 声明 `name: "option1"`，产物为库 `Option1Core` 与可执行文件 `option1`，测试目标为 `Option1CoreTests`。
- [x] 旧目录 `Sources/Smart1Core`、`Sources/Smart1App`、`Tests/Smart1CoreTests` 完整迁移为 `Sources/Option1Core`、`Sources/Option1App`、`Tests/Option1CoreTests`，无残留旧目录。
- [x] 所有单测与可执行程序在零行为变更下全部编译通过。

**验证步骤：**
- [x] 测试通过：`swift test`
- [x] 构建成功：`swift build`
- [x] 核对纯净度：`! grep -rnE "import (AppKit|Carbon|SwiftUI)" Sources/Option1Core/`

**前置依赖：** 无

**预计涉及文件：**
- `Package.swift`
- `Sources/Option1Core/*`（由 `Sources/Smart1Core/*` 迁移）
- `Sources/Option1App/*`（由 `Sources/Smart1App/*` 迁移）
- `Tests/Option1CoreTests/*`（由 `Tests/Smart1CoreTests/*` 迁移）

**规模估算：** 中（纯机械更名迁移，无逻辑新增）

---

## Task 2：扩展 `AppConfig`、实现 `~/.smart1` 自动复制迁移与 `LaunchAtLogin` 更名清理

**任务说明：** 扩展 `Option1Core` 配置模型以支撑 V2 新能力（翻译方向、只读浮卡开关、外观模式、菜单栏点击行为、HUD 位置），实现从旧 `~/.smart1/config.json` 到 `~/.option1/config.json` 的自动只读复制迁移与权限加固，并将 `LaunchAtLoginManager` 切换至 `com.option1.app.plist`（启用时自动清理旧 `com.smart1.app.plist`）。

**验收标准：**
- [x] `AppConfig` 新增 `translation`（`direction: .auto | .toEnglish`、`showCardOnReadOnly: Bool = true`）与 `ui`（`appearance: .dark | .light | .system`、`menuBarClickAction: .openMainWindow | .showQuickMenu`、`hudPosition: .bottomCenter | .nearCursor`），且能无缝解码不含这些字段的 V1 旧 JSON。
- [x] `ConfigStore.defaultFileURL` 指向 `~/.option1/config.json`；加载时若新文件不存在但旧 `~/.smart1/config.json` 存在，自动复制落盘至新路径（目录 `0700`、文件 `0600`）并保留旧文件不删；若新文件已存在则绝不覆盖。
- [x] `LaunchAtLoginManager` 默认 label 改为 `com.option1.app`，开启自启时自动删除同目录下遗留的 `com.smart1.app.plist`。

**验证步骤：**
- [x] 测试通过：`swift test --filter "ConfigTests|LaunchAtLoginTests"`
- [x] 构建成功：`swift build`
- [x] 手工核对：单测全部在临时目录运行，验证迁移前后原旧文件仍存在且新文件权限为 `0600`。

**前置依赖：** Task 1

**预计涉及文件：**
- `Sources/Option1Core/Config.swift`
- `Sources/Option1Core/LaunchAtLogin.swift`
- `Tests/Option1CoreTests/ConfigTests.swift`
- `Tests/Option1CoreTests/LaunchAtLoginTests.swift`

**规模估算：** 中（4 个文件）

---

## Task 3：升级 `PromptBuilder` 自动中英互译与 `TranslationCoordinator` 只读选区浮卡状态机

**任务说明：** 为 `PromptBuilder` 与 `TranslationClient` 增加 `TranslationDirection` 支持（`.auto` 自动中英互译 / `.toEnglish` 固定英译），并在 `TranslationCoordinator` 引入 `isEditableTarget` 与 `ResultCardPresenting` 协议，实现只读选区不粘贴、还原剪贴板、弹出浮卡的确定性状态机分支。

**验收标准：**
- [x] `PromptBuilder.buildMessages(for:mode:direction:)` 在 `.auto` 下明确约束中文/中英混输译为目标风格英文、英文译为自然简体中文；在 `.toEnglish` 下保持 V1 纯英译规则。
- [x] `CapturedText` 增加 `isEditableTarget: Bool`（默认 `true`）；`TranslationCoordinator` 在 `!captured.isEditableTarget && config.translation.showCardOnReadOnly` 分支下不调用 `pasteAndSettle()`，立即还原原剪贴板、隐藏 HUD，并向 `ResultCardPresenting` 派发包含原文、译文、模式、模型与耗时的 `TranslationCardPayload`。
- [x] 补齐只读有选区弹浮卡、只读无选区报空输入、只读连按取消不弹过期浮卡、浮卡开关关闭时走兼容路径 4 组新单测，并确保 V1 原地直替全部 6 组单测持续全绿。

**验证步骤：**
- [x] 测试通过：`swift test --filter "PromptBuilderTests|TranslationClientTests|TranslationCoordinatorTests"`
- [x] 构建成功：`swift build`
- [x] 核对纯净度：`! grep -rnE "import (AppKit|Carbon|SwiftUI)" Sources/Option1Core/`

**前置依赖：** Task 2

**预计涉及文件：**
- `Sources/Option1Core/Option1Types.swift`
- `Sources/Option1Core/PromptBuilder.swift`
- `Sources/Option1Core/TranslationClient.swift`
- `Sources/Option1Core/TranslationCoordinator.swift`
- `Tests/Option1CoreTests/PromptBuilderTests.swift`
- `Tests/Option1CoreTests/TranslationCoordinatorTests.swift`

**规模估算：** 中（6 个文件，可按 Prompt/Client 与 Coordinator 分两小步提交）

---

## Checkpoint 1：Task 1–3 完成后（纯核心阶段）
- [x] `swift test` 全部 `Option1CoreTests` 通过且零错误
- [x] `swift build` 零警告/零报错编译
- [x] `Sources/Option1Core/` 保持 100% 纯 `Foundation` 零系统 UI 依赖

---

## Task 4：在 `TextInteractor` 中实现 Accessibility 可编辑性探测与只读选区保护

**任务说明：** 在 `Option1App/TextInteractor.swift` 增加基于 `AXUIElementCopySystemWide` 的当前焦点元素可编辑性判定：识别明确只读角色（网页正文、静态文本、PDF 等不可写元素）时，仅执行 `Cmd+C` 抓取选区并返回 `isEditableTarget = false`，绝不执行 `Cmd+A` 防止误全选页面；可编辑或未知输入场景保持选中优先 + 整框兜底。

**验收标准：**
- [x] 新增 `isFocusedElementReadOnly()` 检查逻辑：优先读取 `kAXFocusedUIElementAttribute` 的 `AXRole` 与 `kAXValueAttribute` 可写性（`AXUIElementIsAttributeSettable`），清晰区分可编辑输入控件、明确只读控件与无法判定场景。
- [x] 判定为只读时仅调用 `copyAndReadChange`，严禁发送 `Cmd+A`；无选中文本时直接返回 `nil`。
- [x] 判定为可编辑或未知时保持现有选中优先 + `Cmd+A` 整框回退逻辑不变。

**验证步骤：**
- [x] 测试通过：`swift test`
- [x] 构建成功：`swift build`
- [x] 代码走查：确认所有合成按键继续使用 `CGEventSource(.privateState)` + `.maskCommand`，只读路径绝不触达 `keyCodeA`。

**前置依赖：** Task 3

**预计涉及文件：**
- `Sources/Option1App/TextInteractor.swift`

**规模估算：** 小（1 个文件）

---

## Task 5：实现只读悬浮译文卡片 `TranslationResultPanel` 与升级版药丸 `StatusHUD`

**任务说明：** 新建只读选区悬浮译文卡片 `TranslationResultPanel`（光标附近无边框浮动 `NSPanel`，自动防出屏，支持展示译文/原文、下拉切风格原地重译、一键复制写入剪贴板、按 `Esc` 或失焦即关且纯查看不污染剪贴板），并把 `StatusHUD` 升级为与主窗口同源的深曜石圆角药丸（支持底部居中/跟随光标与 Reduce Motion）。

**验收标准：**
- [x] `TranslationResultPanel` 实现 `ResultCardPresenting`，弹出位置贴近当前鼠标坐标并自动钳位在当前屏幕 `visibleFrame` 内，不裁切。
- [x] 浮卡支持切换 Persona 风格即时重新请求 `TranslationClient` 更新译文（切风格自动取消上次未完重译），点击「复制译文」写入剪贴板并展示「已复制」状态，按 `Esc` 或点击外部窗口立即收起。
- [x] `StatusHUD` 升级为深曜石药丸视觉，读取 `HUDPosition`（`.bottomCenter` / `.nearCursor`），遵循 `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion`，严格保持 `canBecomeKey = false` 与 `ignoresMouseEvents = true`。

**验证步骤：**
- [x] 测试通过：`swift test`
- [x] 构建成功：`swift build`
- [x] 手工核对：检查 `TranslationResultPanel` 在仅查看后按 `Esc` 关闭不会改写系统剪贴板。

**前置依赖：** Task 4

**预计涉及文件：**
- `Sources/Option1App/TranslationResultPanel.swift`
- `Sources/Option1App/StatusHUD.swift`
- `Sources/Option1App/Option1AppMain.swift`

**规模估算：** 中（3 个文件）

---

## Checkpoint 2：Task 4–5 完成后（系统核心链路）
- [x] `swift test` 与 `swift build` 全绿
- [x] `TranslationCoordinator`、`TextInteractor`、`TranslationResultPanel`、`StatusHUD` 完整接线
- [x] 确认只读路径不发 `Cmd+A` / `Cmd+V`，可编辑路径保留全部原有防误贴与剪贴板保护

---

## Task 6：搭建 `Option1Theme`、独立主窗口壳体与菜单栏双模式入口

**任务说明：** 按已确认原型与方向契约搭建双主题 Token（`Option1Theme.swift`）、扩展 `Option1ViewModel` 支撑全部新配置与实时外观切换、实现 `MainWindowController`（`840×590` 融合交通灯的独立 `NSWindow`，关闭仅隐藏不退出）和 `MainWindowView` 左侧 4 栏导航壳体 + 左下角权限/模型状态锚点，并更新 `Option1AppMain` 支持点击菜单栏图标打开主窗口或弹出轻量快捷菜单。

**验收标准：**
- [x] `Option1Theme` 完整定义深炭黑（`#1B1B1E` / `#131315` / `#222225`）与浅色清雾（`#F3F4F6` / `#FAFAFC` / `#FFFFFF`）两套语义 Token 及 WCAG AA 对比度主蓝/语义色。
- [x] `MainWindowController` 呈现 `840×590` 独立窗口，融合系统三色交通灯至左侧栏顶部，关闭窗口仅执行 `orderOut(nil)` 不退出常驻进程；`applyAppearance(_:)` 可即时在深色/浅色/跟随系统间切换。
- [x] 左侧栏提供 `快捷翻译`、`提示词`、`大模型`、`通用与外观` 4 项线性 SF Symbols 导航与左下角实时状态锚点（辅助功能权限 + 当前模型），菜单栏支持按配置直接开窗或弹轻量快捷菜单。

**验证步骤：**
- [x] 测试通过：`swift test`
- [x] 构建成功：`swift build`
- [x] 手工核对：确认无 Dock 图标（`LSUIElement = true`），点击菜单栏能正常置前窗口并获取键盘焦点。

**前置依赖：** Task 3（可与 Task 4–5 并行）

**预计涉及文件：**
- `Sources/Option1App/Option1Theme.swift`
- `Sources/Option1App/Option1ViewModel.swift`
- `Sources/Option1App/MainWindowController.swift`
- `Sources/Option1App/MainWindowView.swift`
- `Sources/Option1App/Option1AppMain.swift`

**规模估算：** 中（5 个文件）

---

## Task 7：实现「快捷翻译」页与「提示词」页 UI 及宽胶囊录键复位控件

**任务说明：** 实现左侧第 1、2 栏的完整 SwiftUI 视图：重做 `ShortcutRecorderCapsule`（210pt 宽圆角胶囊 + 内置一键 `↺` 复位按钮 + 录键高亮态），实现「快捷翻译」页（顶部双场景预览卡、双槽全局快捷键卡、翻译策略卡、剪贴板守护说明卡）与「提示词」页（3×2 Persona 角色格 + 宽敞多行自动保存编辑区与恢复默认/清空）。

**验收标准：**
- [x] `ShortcutRecorderCapsule` 支持点击进入录键态、`Esc` 取消、热更新与内联冲突报错提示，以及右侧单槽 `↺` 按钮一键恢复默认（`⌥1` / `⌥2`）。
- [x] 「快捷翻译」页顶部提供「原地替换 / 只读浮卡」可点按试演的迷你预览卡，下方提供 Persona 速切（与提示词页双向同步）、翻译方向（自动中英互译 / 固定译为英文）与只读浮卡开关。
- [x] 「提示词」页提供 6 格 Persona 切换与宽敞多行编辑框，修改自动落盘 `~/.option1/config.json`，实时显示字数并支持一键恢复默认/清空。

**验证步骤：**
- [x] 测试通过：`swift test`
- [x] 构建成功：`swift build`
- [x] 手工核对：核对两页所有文案、字阶、对比度与间距对齐原型 `.impeccable/mocks/option1-design-v1.html`。

**前置依赖：** Task 6

**预计涉及文件：**
- `Sources/Option1App/ShortcutRecorderView.swift`
- `Sources/Option1App/QuickTranslateTabView.swift`
- `Sources/Option1App/PromptsTabView.swift`
- `Sources/Option1App/MainWindowView.swift`

**规模估算：** 中（4 个文件）

---

## Task 8：实现「大模型」页与「通用与外观」页并移除旧版 `PopoverView`

**任务说明：** 实现左侧第 3、4 栏的完整 SwiftUI 视图：「大模型」页（DeepSeek/OpenAI/自定义兼容分段预设、API Key 显隐切换与环境变量提示、Base URL、Model、一键测试连接耗时/译文回显、本地配置说明）与「通用与外观」页（辅助功能状态与一键授权跳转、开机自启、菜单栏点击行为、深/浅/跟随系统外观分段切换、HUD 位置、独立隔离的退出卡片），清理淘汰旧版 `PopoverView.swift`。

**验收标准：**
- [x] 「大模型」页支持一键套用服务商预设、API Key 掩码/明文切换、留空识别 `DEEPSEEK_API_KEY` 提示、真实端到端「测试连接」并展示延迟与译文回显。
- [x] 「通用与外观」页完整接通辅助功能授权检查与跳转、LaunchAgent 开机自启、菜单栏点击行为、实时深浅外观切换、HUD 位置与独立隔离的「退出 option1」按钮。
- [x] 移除废弃的 `PopoverView.swift`，全仓不再存在旧 `NSPopover` 面板死代码。

**验证步骤：**
- [x] 测试通过：`swift test`
- [x] 构建成功：`swift build`
- [x] 手工核对：深/浅模式切换时 4 个页面与左下角锚点均无硬编码错色或对比度塌陷。

**前置依赖：** Task 6（可与 Task 7 并行）

**预计涉及文件：**
- `Sources/Option1App/ModelTabView.swift`
- `Sources/Option1App/GeneralTabView.swift`
- `Sources/Option1App/MainWindowView.swift`
- 删除 `Sources/Option1App/PopoverView.swift`

**规模估算：** 中（4 个文件）

---

## Task 9：打包脚本/CI/文档全面更名、`impeccable` 独立评审与 `DESIGN.md` 落盘

**任务说明：** 将 `scripts/bundle-app.sh`、`.github/workflows/release.yml`、`README.md`、`README.zh-CN.md`、`AGENTS.md` 同步升级至 `option1`，实跑 Release 构建与 `.app` 打包；按 `impeccable` 规范完成独立收尾评审与 `DESIGN.md` + `.impeccable/design.json` 落盘，最后将增量规格标记为 `Status: implemented` 并合入主 `docs/specs/SPEC.md`。

**验收标准：**
- [x] `./scripts/bundle-app.sh` 产出有效 ad-hoc 签名的 `.build/option1.app`（`CFBundleIdentifier = com.option1.app`、`LSUIElement = true`），`plutil -lint` 与 `codesign --verify` 全通过。
- [x] 全仓检索确认无残留旧 `smart1` 构建/CI/代码引用（仅保留历史归档文档与 `~/.smart1` 迁移兼容逻辑）。
- [x] 完成 `impeccable` 独立 finish review（含实机界面截图或构建证据），生成带完整 Token 的 `DESIGN.md` 与 `.impeccable/design.json`，并更新 `docs/specs/SPEC-option1-redesign.md` 状态为 `implemented`。

**验证步骤：**
- [x] 测试通过：`swift test`
- [x] 构建与打包成功：`swift build -c release && ./scripts/bundle-app.sh`
- [x] 核对残留：`grep -rn "smart1" Package.swift scripts/ .github/ Sources/ Tests/`（仅允许迁移兼容路径出现）

**前置依赖：** Task 5、Task 7、Task 8

**预计涉及文件：**
- `scripts/bundle-app.sh`
- `.github/workflows/release.yml`
- `README.md`、`README.zh-CN.md`、`AGENTS.md`
- `DESIGN.md`、`.impeccable/design.json`
- `docs/specs/SPEC-option1-redesign.md`、`docs/specs/SPEC.md`

**规模估算：** 中（收尾打包与文档/评审阶段）

---

## Checkpoint 3：Task 6–9 完成后（V2 验收交付）
- [x] `swift test`、`swift build -c release` 与 `./scripts/bundle-app.sh` 全部通过
- [x] `docs/specs/SPEC-option1-redesign.md` 全部 7 条验收标准与真机冒烟清单通过
- [x] `DESIGN.md` 与 `.impeccable/design.json` 已落盘且通过独立评审
- [x] 准备好供杨子实机安装运行（`./scripts/bundle-app.sh --install && open ~/Applications/option1.app`）
