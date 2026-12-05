# Spec Delta: option1 全仓改名、独立主窗口重设计与只读选区浮卡翻译

Status: implemented  
Base Spec: [docs/specs/SPEC.md](./SPEC.md)（V1）  
Interactive Prototype: `.impeccable/mocks/option1-design-v1.html`

## 目标（Objective）

将现有 `smart1` 全面演进为 `option1`（V2）：

1. **全仓彻底改名为 `option1`**：把默认快捷键 `⌥1` 作为统一品牌心智，覆盖产品展示、`.app` 产物、SwiftPM 模块与测试目标、Bundle ID、LaunchAgent、配置目录及打包/发布脚本，并无缝兼容迁移老用户的 `~/.smart1/config.json`。
2. **豆包输入法风格的 macOS 独立主窗口 UI 重构**：告别 340pt 窄长 `NSPopover`，改为清爽克制的原生独立设置主窗口（融合交通灯的左侧 4 栏导航 + 右侧分组卡片 + 顶部场景实时预览卡 + 宽胶囊录键复位控件 + 左下角状态锚点），支持深色/浅色/跟随系统外观。
3. **只读选区 `⌥1` / `⌥2` 浮卡翻译与自动中英互译**：保持交互极简——**不做自动弹出的鼠标划词条**，全部交互收口到原有 `⌥1` / `⌥2` 快捷键。在可编辑输入框保持原地直替；在网页、PDF、文档等只读区域选中文字按 `⌥1` / `⌥2` 时，自动识别只读上下文并弹出轻量悬浮译文卡片（查看、切风格重译、一键复制、`Esc` 关闭），同时支持「自动中英互译（默认）」与「固定译为英文」策略切换。

## 关键假设（Assumptions）

在进入规划与编码前，以下假设需确认或纠偏：

1. **旧版配置迁移只读复制，不破坏原文件**：首次启动若 `~/.option1/config.json` 不存在但 `~/.smart1/config.json` 存在，自动读取旧配置并写入 `~/.option1/config.json`（保留 `0700`/`0600` 权限），保留旧 `~/.smart1/` 目录以防回退。
2. **旧版开机自启迁移**：在面板切换或启用 `option1` 开机自启时写入 `~/Library/LaunchAgents/com.option1.app.plist`；若检测到旧 `com.smart1.app.plist` 存在，自动清理旧 plist 避免新旧双启。
3. **可编辑区 vs 只读区判定策略**：通过 macOS Accessibility（`AXUIElementCopySystemWide` → `kAXFocusedUIElementAttribute`）判断当前焦点元素是否可编辑（检查 `AXRole` ∈ `AXTextField`/`AXTextArea`/`AXComboBox`/`AXSearchField` 或 `AXValue` 属性可写 / `AXEditable` 为真）。
   - **明确兜底**：某些 Electron/WebView 应用（如微信、部分浏览器内编辑器）在 AX 树中可能不准确暴露 `AXEditable`。因此若用户**明确在「快捷翻译」页开启「只读区域自动弹出译文浮卡」（默认开）**，判定规则为：
     - 确认可编辑 → 走原地直替（选中优先，未选中抓整框）；
     - 确认只读且有手动选区（仅抓 `Cmd+C`，**不**触发 `Cmd+A` 避免全选整个网页！）→ 翻译并弹出悬浮译文卡片；
     - 无法确定是否可编辑（如部分 Electron 应用）且为未选中状态 → 按原有输入框原地直替路径执行；若有选区且 AX 明确报告为 `AXStaticText` / `AXWebArea` / `AXScrollArea` 等非输入角色 → 走只读译文浮卡（浮卡内也可在必要时提供手动「复制」）。
4. **翻译方向默认走「自动中英互译」**：在「快捷翻译」页提供 `翻译方向` 配置（默认 `自动中英互译`：输入主要为中文/中英混输时译为目标风格英文，输入主要为英文时译为自然中文；可切为 `固定译为英文` 保留 V1 行为）。
5. **菜单栏点击行为**：默认点击菜单栏图标弹出「轻量快捷菜单」（含快速切 Persona、打开主窗口、退出）；可在「通用与外观」切换为直接打开/激活 `option1` 独立主窗口，并保留 `LSUIElement = true`（无 Dock 图标）。
6. **零第三方依赖与 CLT 直编不变**：继续纯 Swift 6 + Apple 原生框架（`AppKit`/`SwiftUI`/`Carbon`/`ApplicationServices`/`CoreGraphics`），无需 Xcode.app。

## 现有行为（Current Behavior）

详见 [docs/specs/SPEC.md](./SPEC.md)：

- 模块名为 `Smart1Core` / `Smart1App` / `Smart1CoreTests`，产物为 `smart1.app`（`com.smart1.app`），配置路径为 `~/.smart1/config.json`，LaunchAgent 为 `com.smart1.app.plist`。
- UI 仅为单一 340pt 宽 `NSPopover`（`PopoverView.swift`）与底部极简胶囊 `StatusHUD.swift`。
- 触发 `⌥1` / `⌥2` 后无论焦点是否可编辑，均尝试抓字并在翻译完成后统一执行 `Cmd+V` 粘贴；在网页、PDF 等只读区域按下会导致译文无处粘贴而丢失。
- `PromptBuilder` 仅支持中译英（或英文轻润色）。

## 新行为与技术设计（New Behavior & Technical Design）

### 1. 全仓彻底改名为 `option1`

| 项目 | V1（smart1） | V2（option1） |
|---|---|---|
| Package / 可执行名 | `smart1` | `option1` |
| 核心库 / App / 测试 Target | `Smart1Core` / `Smart1App` / `Smart1CoreTests` | `Option1Core` / `Option1App` / `Option1CoreTests` |
| 源码与测试目录 | `Sources/Smart1Core`、`Sources/Smart1App`、`Tests/Smart1CoreTests` | `Sources/Option1Core`、`Sources/Option1App`、`Tests/Option1CoreTests` |
| 关键类型名 | `Smart1Error`、`Smart1ViewModel`、`Smart1AppDelegate` | `Option1Error`、`Option1ViewModel`、`Option1AppDelegate` |
| `.app` 与 Bundle ID | `smart1.app` / `com.smart1.app` | `option1.app` / `com.option1.app` |
| 配置文件路径 | `~/.smart1/config.json` | `~/.option1/config.json`（自动迁移旧 `~/.smart1/config.json`） |
| LaunchAgent | `com.smart1.app.plist` | `com.option1.app.plist`（启用时自动清理旧 plist） |
| 打包与 CI 发布产物 | `scripts/bundle-app.sh`、`.github/workflows/release.yml` 产出 `smart1-v*` | 产出 `option1-v*`（Universal `.dmg` / `.zip` / `SHA256SUMS.txt`） |

### 2. 只读选区 `⌥1` / `⌥2` 译文浮卡与自动中英互译

- **配置模型扩展（`Option1Core/Config.swift`）**：
  - `TranslationDirection`: `.auto`（默认，自动中英互译） / `.toEnglish`（固定译为英文）。
  - `AppAppearance`: `.dark`（默认，深炭黑） / `.light` / `.system`。
  - `MenuBarClickAction`: `.openMainWindow`（默认） / `.showQuickMenu`。
  - `HUDPosition`: `.bottomCenter`（默认） / `.nearCursor`。
  - `AppConfig` 新增 `translation: TranslationBehaviorConfig`（包含 `direction`、`showCardOnReadOnly` 默认 `true`）与 `ui: UIConfig`（包含 `appearance`、`menuBarClickAction`、`hudPosition`），保持对 V1 旧 JSON 的完全容错解码。
- **Prompt 构造升级（`Option1Core/PromptBuilder.swift`）**：
  - 保留既有 6 个 Persona 预设与自定义 Prompt 机制；
  - 当 `direction == .auto` 时，System Prompt 明确指示：若输入主要为中文（或中英混输），按目标 Persona 风格输出自然英文；若输入主要为英文，则输出自然流畅、贴合该 Persona 语域的简体中文；仅返回最终译文，不加解释/引号，保留代码标识符、URL 与换行。
  - 当 `direction == .toEnglish` 时，严格保持 V1 行为。
- **状态机升级（`Option1Core/TranslationCoordinator.swift`）**：
  - `CapturedText` 增加 `isEditableTarget: Bool`（默认 `true` 以兼容既有测试构造）。
  - 新增 `ResultCardPresenting` 协议（`showResult(_ result: TranslationCardPayload) async`、`hide() async`），让 `Option1Core` 保持纯 `Foundation` 零 AppKit 依赖、100% 可单测。
  - 执行分支：
    - 若目标为只读（`!captured.isEditableTarget`）且 `config.translation.showCardOnReadOnly == true`：
      - 抓字阶段**只做选区抓取（`Cmd+C`），绝不执行 `Cmd+A`**（防止把整张网页全选发给模型）；
      - 拿到译文后**立即还原原剪贴板**，不执行 `Cmd+V`，隐藏进度 HUD，并调用 `resultCard.showResult(...)` 弹出悬浮译文卡片。
      - 若无选中文字，直接还原剪贴板并提示「未检测到选中文本」。
    - 若目标为可编辑（或只读浮卡开关关闭）：严格沿用 V1 选中优先 → 整框兜底 → 切窗校验 → 原地粘贴 → 剪贴板还原流程。
- **只读悬浮译文卡片（`Option1App/TranslationResultPanel.swift`）**：
  - 无边框浮动 `NSPanel`，出现位置在当前鼠标光标附近（自动避让屏幕边界不裁切）。
  - 展示：顶部 `⌥1`/`⌥2` 标识 + 当前风格下拉切换（切换后直接原地重译） + `Esc` 关闭按钮；主体清晰呈现译文与折叠/弱化原文对照；底部显示耗时/模型名与「复制译文」主按钮（点击写入剪贴板并短暂显示「已复制」，点击外部或按 `Esc` 立即收起）。
  - 仅在用户主动点击「复制译文」时才写入系统剪贴板；纯查看关闭绝不污染原剪贴板。

### 3. macOS 独立主窗口与视觉体系（对标已批准交互原型）

- **窗口形态（`Option1App/MainWindowController.swift` + `MainWindowView.swift`）**：
  - 原生 macOS 独立窗口（默认 `840 × 590`，支持最小尺寸约束与记忆位置），隐藏标准标题文字、采用 `fullSizeContentView` 融合三色交通灯至左侧栏顶部。
  - 保持 `LSUIElement = true`（无 Dock 图标）；点击菜单栏图标激活并置前主窗口，关闭窗口仅隐藏不退出常驻进程。
- **视觉层级（深炭黑为默认基准，兼配浅色与跟随系统）**：
  - 左侧导航栏（`214pt`，深色 `#1B1B1E` / 浅色 `#F3F4F6`）：品牌徽标 `⌥1` + `option1`、4 个线性 SF Symbols 导航项（选中态柔灰圆角胶囊背板）、左下角固定状态锚点（辅助功能权限 + 当前模型，未授权变琥珀色点击直达授权）。
  - 右侧滚动主画布（深色 `#131315` / 浅色 `#FAFAFC`）+ 圆角 `13pt` 分组卡片（深色 `#222225` / 浅色 `#FFFFFF`，`1px` 细腻边界与内部分割线）。
- **左侧 4 栏信息架构**：
  1. **快捷翻译**：
     - 顶部场景预览卡（左文右内嵌迷你演示屏 + 底部黑色律动药丸，支持手动点按切换试演「`⌥1` 原地替换」与「只读区按 `⌥1` 弹浮卡」）；
     - 「全局快捷键」双行卡片：口语模式 & Persona 模式，右侧宽胶囊录键框（`210pt`）+ 内置一键复位 `↺` 按钮，支持 `Esc` 取消、冲突校验与热更新；
     - 「翻译策略」卡片：Persona 模式当前语域速切（与「提示词」页双向同步）、翻译方向（自动中英互译 / 固定译为英文）、只读区域自动弹出译文浮卡开关；
     - 「剪贴板与防误贴守护」状态说明卡。
  2. **提示词**：
     - 「Persona 角色预设」3×2 网格卡（`口语化`、`书面`、`计算机`、`医疗`、`学术`、`自定义`，带 `⌥2 生效` 标识）；
     - 「提示词内容」宽敞多行自动保存编辑卡片（实时字数统计、已自动保存状态、恢复默认/清空按钮）。
  3. **大模型**：
     - 「服务商与接口」卡片：分段预设（`DeepSeek` / `OpenAI` / `自定义兼容`）、API Key（支持显隐切换 + `DEEPSEEK_API_KEY` 环境变量识别提示）、Base URL、Model；
     - 「连接验证与本地存储」卡片：一键「测试连接」按钮（含真实耗时与译文回显）+ `~/.option1/config.json`（`0600`）说明。
  4. **通用与外观**：
     - 「系统与权限」卡片：辅助功能权限状态与一键前往系统设置、开机自动启动开关、菜单栏图标点击行为；
     - 「外观与浮窗」卡片：界面外观分段（深色 / 浅色 / 跟随系统）、状态 HUD 位置（屏幕底部居中 / 跟随当前光标）；
     - 「关于与退出」独立隔离卡片：`option1` 信息与克制描边「退出 option1」按钮。
- **新版不抢焦状态 HUD（`Option1App/StatusHUD.swift`）**：
  - 升级为与主窗口同源的深曜石圆角药丸（适配 Reduce Motion，默认支持屏幕底部居中或跟随光标），带精致蓝点/波形翻译态与琥珀错误态，仍严格保持 `canBecomeKey = false` 与 `ignoresMouseEvents = true`。

## 命令与目录变更（Commands & Structure Delta）

```bash
# 运行全部核心单元与状态机测试
swift test

# Debug / Release 构建
swift build
swift build -c release

# 打包、安装并启动 option1.app
./scripts/bundle-app.sh --install && open ~/Applications/option1.app

# 生成 Universal 发布包（DMG + ZIP + SHA256SUMS）
./scripts/bundle-app.sh --universal --dist --version 2.0.0
```

核心目录演进：
- `Sources/Option1Core/`：纯 `Foundation` 核心库（含新增配置项、旧配置迁移、双向 Prompt、只读浮卡协调分支）。
- `Sources/Option1App/`：macOS 原生适配与新 UI（`MainWindowController`、`MainWindowView`、4 个分栏子视图、`ShortcutRecorderCapsule`、`TranslationResultPanel`、新版 `StatusHUD`、`TextInteractor` 可编辑性探测）。
- `Tests/Option1CoreTests/`：完整迁移并扩充单测。
- 文档同步更新：`README.md`、`README.zh-CN.md`、`AGENTS.md`、`.github/workflows/release.yml`；发版落地后将结果合入 `docs/specs/SPEC.md` 并将本增量标记为 `Status: implemented`。

## 测试策略（Testing Strategy）

- **框架**：Swift Testing（`swift test`），纯 `Option1Core` 零 AppKit 依赖，毫秒级运行。
- **新增 / 必须覆盖的核心用例**：
  1. `ConfigTests`：新字段默认值（`auto` 方向、`showCardOnReadOnly = true`、`dark` 外观）、V1 旧 JSON 无新字段时的向后兼容解码、`~/.smart1/config.json` 自动迁移到 `~/.option1/config.json` 且保证 `0700`/`0600` 权限、已存在新配置时不覆盖。
  2. `LaunchAtLoginTests`：`com.option1.app.plist` 渲染与启停、启用时自动清理旧 `com.smart1.app.plist`。
  3. `PromptBuilderTests`：`auto` 模式下中英互译规则构造、`toEnglish` 模式下保持纯英译规则、6 预设与自定义 Prompt 覆盖。
  4. `TranslationCoordinatorTests`：保留 V1 全部 6 条原地直替路径，新增：
     - 只读目标 + 有选中文本 + 浮卡开关开启 → 不发 `Cmd+A`、不执行 `Cmd+V`、还原原剪贴板、调用 `ResultCardPresenting.showResult`；
     - 只读目标 + 无选中文本 → 还原剪贴板、提示空输入、不弹空浮卡；
     - 只读目标 + 等待期间连按取消 → 取消旧请求、不弹过期浮卡、还原剪贴板；
     - 只读目标 + `showCardOnReadOnly == false` → 按非浮卡兼容路径处理。
- **macOS 真机验收清单**：
  - 独立主窗口 4 栏切换流畅、深色/浅色/跟随系统即时切换、菜单栏点击与关闭窗口隐藏行为正常；
  - 快捷键宽胶囊录键、Esc 取消、重键拦截、单槽 `↺` 复位、热更新生效；
  - 微信/浏览器输入框 `⌥1`/`⌥2` 无选中整框直替 & 选中局部直替 + `⌘Z` 撤回 + 剪贴板图片/文本完好；
  - 网页/PDF 只读区选中英文按 `⌥1` 弹出译文浮卡（自动译中文），支持切风格重译、点复制写入剪贴板、按 `Esc` 立即关闭且纯查看不污染剪贴板。

## 边界约束（Boundaries）

继承 [SPEC.md](./SPEC.md) 全部约束，增量补充：

- **始终遵守（Always）**：
  - 严禁引入自动弹出的鼠标划词工具条；所有翻译触发统一收敛在 2 组全局快捷键内。
  - 只读区域触发时严禁发送 `Cmd+A`（防止误全选整个网页/文档）。
  - 仅在用户主动点击译文浮卡「复制」按钮时才修改剪贴板；纯查看或关闭浮卡必须保证原始剪贴板完整还原。
  - `Option1Core` 保持零 `AppKit`/`Carbon` 依赖；每次阶段收尾必须跑通 `swift test` 与 `swift build`。
- **先问再改（Ask first）**：
  - 引入任何第三方 SwiftPM 依赖；
  - 新增第 3 组全局快捷键或引入需要「输入监控」权限的事件钩子；
  - 修改仓库 Git remote / 发布标签操作。
- **严禁做（Never）**：
  - 删除用户的 `~/.smart1/config.json` 原文件（迁移仅复制）；
  - 将 API Key 或私有配置提交到 Git；
  - 在可编辑输入框场景下擅自弹出遮挡输入流的模态窗口。

## 验收标准（Success Criteria）

1. `swift test` 与 `swift build` 在本机 CLT（Swift 6.4+）下零报错、全部测试通过。
2. `./scripts/bundle-app.sh` 成功生成 `.build/option1.app`（`CFBundleIdentifier = com.option1.app`、`LSUIElement = true`），启动后无 Dock 图标、常驻菜单栏。
3. 首次运行在存在旧 `~/.smart1/config.json` 时自动迁移配置到 `~/.option1/config.json`（权限 `0600`），原有 API Key、自定义快捷键与 Prompt 零丢失。
4. 点击菜单栏图标弹出全新的 `option1` 独立主窗口（4 栏左侧导航 + 右侧分组卡片 + 左下角状态锚点），完整覆盖快捷键录制与单槽复位、6 Persona 与宽敞提示词编辑、大模型预设与测试连接、深浅色外观切换、辅助功能授权引导、开机自启与退出。
5. 可编辑输入框内按 `⌥1`/`⌥2` 保持原有极速原地直替、选中优先、`⌘Z` 撤回、切窗防误贴与剪贴板全类型还原。
6. 在浏览器网页、PDF 等只读区选中文本后按 `⌥1`/`⌥2`，自动弹出轻量悬浮译文卡片（默认自动中英互译），支持切风格重译、一键复制、`Esc` 或点外部即关，且纯查看不污染剪贴板。
7. 完成后通过 `impeccable` 独立评审与 `DESIGN.md` / `.impeccable/design.json` 设计系统落盘，仓库无残留旧 `smart1` 构建引用。

## 暂不纳入（Out of Scope / Deferred）

- **鼠标划词自动弹出悬浮胶囊**：用户明确偏好简单克制交互，统一由选中 + `⌥1`/`⌥2` 触发，暂不做全局鼠标选区监听。
- **翻译历史记录数据库与云端同步**：保持极轻无数据库架构，后续如有明确需求再单开增量 Spec。
- **多于 2 组的自定义快捷键槽位 / 应用级黑名单**：V2 继续守住 2 槽位极简心智模型。
- **独立 App Store 沙盒版或公证签名流水线改动**：沿用现有 ad-hoc 签名与 GitHub Release 工作流（仅同步产物名称为 `option1`）。

## 待确认问题（Open Questions）

无阻塞性未知项；以下 2 处细节请在审阅本规格时顺便确认（确认即直接进入 Plan & Tasks 阶段）：

1. **旧版 `~/.smart1` 兼容**：默认「自动复制迁移到 `~/.option1/config.json` 且保留旧目录不删」，是否符合预期？
2. **只读区判定兜底**：在部分不标准暴露 AX 属性的 Electron/网页应用里，如果遇到「确实选了字但无法确认是否可编辑」的边缘场景，是否优先按「有明确只读角色（网页正文/静态文本/PDF）弹浮卡，其余保守走原地直替」执行？
