# 规格说明：smart1 — V1

## 目标（Objective）

做一个叫 `smart1` 的 macOS 轻量个人菜单栏工具：在任意文字输入框里打完字后无需切窗口、无需弹窗打断，按下全局快捷键即可把文字直接原地替换成英文。

- **使用对象**：个人在 macOS 上日常自用（Apple Silicon `arm64`，macOS 14+）。
- **核心流程**：
  1. **槽位 1 — 日常口语（默认 `Option+1`）**：在任意输入框打完中文（或中英混输）后**不选中文字**直接按快捷键，`smart1` 自动抓取输入框内容，翻译成自然地道、适合日常交流的口语英文并原地替换。
  2. **槽位 2 — Persona 模式（默认 `Option+2`）**：按下槽位 2 快捷键，按菜单栏面板里提前选好或手填的 **Persona** 原地替换成对应风格的英文。内置预设：`书面`、`技术`、`医疗`、`计算机`、`法律`、`广告`，同时支持自由手填自定义 Persona。
  3. **自定义快捷键（固定 2 个槽位）**：两个槽位均支持在菜单栏面板点击录制标准组合键（至少 1 个修饰键 `⌘/⌥/⌃/⇧` + 主键），改完立即热更新生效无需重启；支持 `Esc` 取消录制、重键/冲突提示，以及一键「恢复默认（`Option+1` / `Option+2`）」。
  4. **选中优先兜底（防误触）**：如果在长文档、代码编辑器或终端里**手动选中了局部文字**再按快捷键，只翻译并替换选中部分；未选中时才抓整个输入框。
  5. **无打扰反馈与安全保护**：
     - 调接口等待期间（约 1–2 秒）仅通过菜单栏图标变化 + 极轻的不抢焦浮窗 HUD 提示状态，绝不抢占输入焦点。
     - 无论成功、失败、空输入还是中途切窗，退出前都会完整还原原有剪贴板内容（含纯文本、富文本、图片、文件）。
     - 替换走系统原生粘贴，支持目标软件里直接 `Cmd+Z` 一键撤回原文。
     - 请求接口期间如果切换到了其他软件，自动取消粘贴，绝不往错窗口乱贴。
  6. **开机自启**：菜单栏面板提供「开机自启」开关，底层管理 macOS 用户级 LaunchAgent（`~/Library/LaunchAgents/com.smart1.app.plist`）。

## 技术栈（Tech Stack）

基于本机已核实的工具链（macOS 27.2.1、`arm64`、`/Library/Developer/CommandLineTools` 自带 Swift 6.4.2，未安装 Xcode.app）：

- **语言与构建**：Swift 6.4+ / Swift Package Manager（`swift-tools-version: 6.0`），无需 Xcode。
- **系统框架**（纯 Apple 原生框架，**零第三方依赖**，保持极简轻量与秒级编译）：
  - `AppKit` + `SwiftUI`：纯菜单栏常驻应用（`LSUIElement = true`，无 Dock 图标），`NSStatusItem` + `NSPopover` 承载设置面板，非激活态 `NSPanel` 实现浮窗状态 HUD。
  - `Carbon.HIToolbox`（`RegisterEventHotKey` / `UnregisterEventHotKey`）：动态注册与热更新 2 个槽位的全局快捷键，**不需要申请「输入监控」权限**。
  - `ApplicationServices` / `CoreGraphics`：`AXIsProcessTrusted` 辅助功能权限检测，以及基于 `CGEventSource(stateID: .privateState)` + 显式 `.maskCommand` 合成 `Cmd+A` / `Cmd+C` / `Cmd+V`（避免物理按住 `Option`/`Control` 串键）。
  - `Foundation`（`URLSession`）：OpenAI 兼容 HTTP 客户端，默认对接 DeepSeek（`https://api.deepseek.com/v1/chat/completions`，默认模型 `deepseek-chat`）。
- **测试框架**：CLT 原生内置的 Apple **Swift Testing**（`import Testing`、`@Test`、`#expect`）。

## 常用命令（Commands）

```bash
# Debug 构建
swift build

# Release 构建
swift build -c release

# 运行全部单测（Swift Testing）
swift test

# 运行指定测试套件
swift test --filter TranslationCoordinatorTests

# 打包可运行的 .app（ad-hoc 签名，LSUIElement=true，固定 Bundle ID）
./scripts/bundle-app.sh

# 编译、打包并安装到 ~/Applications/smart1.app（配合开机自启推荐）
./scripts/bundle-app.sh --install && open ~/Applications/smart1.app

# 本地构建并从 .build/ 直接启动
./scripts/bundle-app.sh && open .build/smart1.app
```

## 项目结构（Project Structure）

严格拆分「纯业务核心 `Smart1Core`（零 AppKit/Carbon 依赖，100% 可单测）」与「macOS 系统/UI 适配层 `Smart1App`」。非代码过程文档按 `AGENTS.md` 统一收口在 `docs/`：

```text
smart1/
├── AGENTS.md                               # 项目级 docs/ 目录约定
├── Package.swift                           # SwiftPM 清单：Smart1Core 库 + Smart1App 可执行程序 + Smart1CoreTests
├── docs/
│   └── specs/
│       └── SPEC.md                         # V1 规格说明（本文档）
├── scripts/
│   └── bundle-app.sh                       # 打包 .build/smart1.app（含 Info.plist、ad-hoc 签名及 --install）
├── Sources/
│   ├── Smart1Core/                         # 纯逻辑层（仅依赖 Foundation）
│   │   ├── Smart1Types.swift               # 共享类型：TranslationMode、PersonaPreset、Smart1Error
│   │   ├── HotkeyBinding.swift             # 2 槽位快捷键模型、校验、展示文案与默认重置
│   │   ├── Config.swift                    # AppConfig 与 ~/.smart1/config.json（0700/0600）读写
│   │   ├── LaunchAtLogin.swift             # LaunchAgent plist 渲染与启停管理
│   │   ├── PromptBuilder.swift             # 口语与各 Persona 的 Prompt 构造
│   │   ├── TranslationClient.swift         # OpenAI 兼容客户端（默认 DeepSeek）、URL 规范化与错误映射
│   │   └── TranslationCoordinator.swift    # 基于协议注入的翻译状态机
│   └── Smart1App/                          # 薄 macOS 适配与 UI 层
│       ├── Smart1AppMain.swift             # 入口、NSApplication / AppDelegate 与状态栏生命周期
│       ├── HotkeyManager.swift             # Carbon RegisterEventHotKey 动态注册、录制挂起与冲突回滚
│       ├── ShortcutRecorderView.swift      # 点击录键控件（修饰键+主键捕获、Esc 取消）
│       ├── ClipboardSnapshot.swift         # NSPasteboard 全类型深度快照与还原
│       ├── TextInteractor.swift            # 辅助功能检查 + CGEvent privateState 抓字与粘贴
│       ├── StatusHUD.swift                 # 无边框不抢焦浮窗 HUD（NSPanel）
│       └── PopoverView.swift               # 菜单栏 SwiftUI 面板（快捷键录制、Persona、API 配置、自启、权限）
└── Tests/
    └── Smart1CoreTests/                    # Swift Testing 单元与状态机测试
        ├── ConfigTests.swift
        ├── HotkeyBindingTests.swift
        ├── LaunchAtLoginTests.swift
        ├── PromptBuilderTests.swift
        ├── TranslationClientTests.swift
        └── TranslationCoordinatorTests.swift
```

## 关键技术设计

### 抓字与原地替换时序
1. **前置检查**：检查辅助功能权限（`AXIsProcessTrusted`），未授权时 HUD 提示并在面板提供跳转系统设置按钮；检查 API Key（配置文件或 `DEEPSEEK_API_KEY` 环境变量兜底）。
2. **防重入控制**：记录当前进行中的翻译 `Task`；若请求未返回时再次触发快捷键，自动取消上一次请求，避免过期译文覆盖当前内容。
3. **焦点守护**：触发瞬间记录前台应用 `frontmostAppPID`。
4. **剪贴板快照**：操作剪贴板前，深拷贝 `NSPasteboard.general` 中所有 `NSPasteboardItem` 的全部数据类型与原始 `Data`。
5. **选中优先抓取**：
   - 记录当前 `pasteboard.changeCount`。
   - 用 `CGEventSource(stateID: .privateState)` + 显式 `.maskCommand` 发送 `Cmd+C`（剥离按住的触发修饰键），轮询 `changeCount` 最多 ~120ms。
   - 若 `changeCount` 变化且拿到的文本非空 → **选中模式**（仅替换选中文本）。
   - 否则 → 发送 `Cmd+A`，短暂等待（~30ms），再发 `Cmd+C` 并轮询 `changeCount` 最多 ~120ms → **整框模式**。
   - 若仍无变化或全是空白 → 还原剪贴板，轻提示「未检测到可翻译文本」，不发 API 请求。
6. **调用翻译接口**：
   - 请求 `POST {baseURL}/chat/completions`（默认模型 `deepseek-chat`，`temperature: 0.3`，`stream: false`，超时 `15s`）。
   - System Prompt 严格要求：**只输出英文译文**（不加解释、不加引号、不套多余 Markdown），保留代码标识符/URL/数字，严格贴合口语或指定 Persona 语气。
7. **安全粘贴与剪贴板还原**：
   - 粘贴前复核 `frontmostAppPID == triggerPID`。若等待期间切走了窗口，**绝不粘贴**，直接还原剪贴板并提示「已切换窗口，已取消替换」。
   - 将英文译文写入剪贴板，发送 `Cmd+V`（`.privateState` + `.maskCommand`），等待 ~150ms 确保目标软件读完剪贴板后，完整还原先前保存的剪贴板快照。
   - 因为替换走原生 `Cmd+V`，目标软件里按 `Cmd+Z` 可直接撤回原文。

### 全局快捷键与自定义录制
- 固定 2 个槽位，持久化在 `~/.smart1/config.json`：
  - `colloquialHotkey`：默认 `Option+1`（`⌥1`）。
  - `personaHotkey`：默认 `Option+2`（`⌥2`）。
- **校验规则**：
  - 必须包含至少一个修饰键（`⌘`/`⌥`/`⌃`/`⇧`）+ 一个非修饰主键。
  - 禁止槽位 1 与槽位 2 设为同一组合键，面板内给出明确提示。
  - 录制中按 `Esc` 取消，保持原绑定不变。
- **热更新**：
  - 进入录键态时暂时挂起全局热键，防止按下当前已绑定的快捷键误触发翻译。
  - 捕获有效组合键后，`HotkeyManager` 立即反注册旧热键并注册新热键（无需重启）；若 `RegisterEventHotKey` 返回非零状态码（与系统或其他软件冲突），自动回滚到旧键并展示内联冲突提示。
- **恢复默认**：面板提供一键「恢复默认」，直接恢复 `Option+1` / `Option+2`。

### 配置与密钥存储
- 落盘至 `~/.smart1/config.json`（目录 `~/.smart1/` 权限 `0700`，文件权限 `0600`，仅当前用户可读写），绝不进入 Git 仓库。
- 若配置里 `apiKey` 为空，自动回退读取环境变量 `DEEPSEEK_API_KEY`。
- V1 不走 macOS Keychain，避免本地 ad-hoc 重编译导致签名变化、每次编译完都弹系统 Keychain 密码框。

### 开机自启
- 管理标准用户级 LaunchAgent：`~/Library/LaunchAgents/com.smart1.app.plist`（`Label: com.smart1.app`、`ProgramArguments: [<executablePath>]`、`RunAtLoad: true`、`KeepAlive: false`）。
- 菜单栏面板直接开关（写入/删除 plist），兼容本地 ad-hoc 签名构建，不依赖付费 Developer ID。
- `./scripts/bundle-app.sh --install` 将应用安装到 `~/Applications/smart1.app`，确保自启路径长期稳定。

## 代码风格（Code Style）

- 遵循 Swift 6 严格并发模型（值类型优先 `Sendable`，UI/系统适配层明确 Actor 隔离）。
- `Smart1Core` 通过协议解耦 OS 和网络依赖，确保核心状态机不靠真实 UI 和网络即可确定性单测。
- 统一使用强类型 `Error` 枚举并自带简洁中文 HUD 提示语。

```swift
import Foundation

public enum TranslationMode: Equatable, Sendable {
    case colloquial
    case persona(String)
}

public protocol Translator: Sendable {
    func translate(_ text: String, mode: TranslationMode, config: APIConfig) async throws -> String
}

public enum Smart1Error: Error, Equatable, Sendable {
    case missingAPIKey
    case missingAccessibilityPermission
    case emptyInput
    case focusChanged
    case apiError(statusCode: Int, message: String)
    case networkFailure(String)

    public var hudMessage: String {
        switch self {
        case .missingAPIKey: "请先在菜单栏配置 API Key"
        case .missingAccessibilityPermission: "请先授予辅助功能权限"
        case .emptyInput: "未检测到可翻译文本"
        case .focusChanged: "已切换窗口，已取消替换"
        case .apiError(let code, _): "翻译接口错误 (\(code))"
        case .networkFailure: "网络请求失败或超时"
        }
    }
}
```

## 测试策略（Testing Strategy）

- **测试框架**：Swift Testing（`import Testing`、`@Test`、`#expect`），通过 `swift test` 执行。
- **单元与协调层测试（`Tests/Smart1CoreTests/`）**：
  - `ConfigTests`：DeepSeek 默认地址/模型、6 个 Persona 预设、自定义 Persona 与快捷键持久化、`~/.smart1/config.json` 的 `0700`/`0600` 权限校验、`DEEPSEEK_API_KEY` 回退。
  - `HotkeyBindingTests`：默认 `⌥1`/`⌥2`、按键展示文案（`⌃⇧T`、`⌘⌥E`）、缺修饰键/两槽重键校验、恢复默认、JSON 编解码。
  - `LaunchAtLoginTests`：LaunchAgent XML 生成、启停幂等性、磁盘状态读取（均在临时目录执行，不动真实 `~/Library/LaunchAgents/`）。
  - `PromptBuilderTests`：口语、6 个内置 Persona 与自定义 Persona Prompt 构造、空自定义回退、代码/标识符保留指令。
  - `TranslationClientTests`：Mock HTTP 传输验证请求头与请求体、Base URL 各种写法规范化、译文去空白/去多余引号、401/429/500/超时错误映射。
  - `TranslationCoordinatorTests`：协议 Mock 状态机，覆盖 6 条关键路径：
    1. 有选中文本 → 仅翻译并替换选区 → 还原剪贴板；
    2. 无选中文本 → 回退整框抓取 → 翻译并替换 → 还原剪贴板；
    3. 空输入框 → 不发 API 请求 → 还原剪贴板 → 提示空输入；
    4. 等待期间切换窗口 PID → 取消粘贴 → 还原剪贴板 → 提示已切窗；
    5. API 报错 → 保留原文不动 → 还原剪贴板 → 提示错误；
    6. 快速连按 → 取消前一次请求 → 仅应用最新结果。
- **macOS 真机冒烟清单**（运行 `./scripts/bundle-app.sh` 后执行）：
  - 在浏览器、聊天软件（微信/Slack）、AI 对话框验证默认 `Option+1` 与 `Option+2`（预设 + 自定义 Persona）。
  - 在面板重新录制快捷键，验证不重启即生效、重启后持久保留、一键「恢复默认」正常。
  - 验证替换后按 `Cmd+Z` 能一键撤回原文。
  - 验证替换前后原有剪贴板的文本和图片均完好无损。
  - 验证长文档/编辑器中手动选中局部文本时仅替换选中部分。
  - 验证请求期间切换到其他软件不会误粘贴到新窗口。

## 边界约束（Boundaries）

- **始终遵守（Always）**：
  - 每个实现任务收尾前必须跑通 `swift test` 和 `swift build`。
  - 任意退出路径（成功、空输入、API 失败、取消、切窗）都必须还原原始剪贴板快照。
  - 浮窗 HUD 严格保持不抢焦（`canBecomeKey = false`，`ignoresMouseEvents = true`）。
  - `Smart1Core` 严禁引入 `AppKit`/`Carbon`，保证纯逻辑快速单测。
  - 非代码过程文档按 `AGENTS.md` 放在 `docs/` 下对应子目录。
- **先问再改（Ask first）**：
  - 引入任何第三方 SwiftPM 依赖。
  - 突破 2 槽位快捷键模型，或引入需要「输入监控」权限的 `CGEventTap`。
  - 将密钥存储从 `0600` 的 `~/.smart1/config.json` 改为 macOS Keychain。
- **严禁做（Never）**：
  - 将 API Key、`.env` 或用户配置文件提交到 Git。
  - 在前台应用已切换的情况下继续向新窗口执行粘贴。
  - 触发翻译时弹出任何会抢占键盘焦点的弹窗或对话框。
  - 引入 Electron、Node、Python 运行时，或搭建 macOS IMKit 系统级输入法脚手架。

## 验收标准（Success Criteria）

1. 本机 CLT（Swift 6.4.2）下 `swift build` 与 `swift test` 零报错全绿。
2. `./scripts/bundle-app.sh && open .build/smart1.app` 启动后仅常驻菜单栏（无 Dock 图标，空闲内存 < 60MB）。
3. 在聊天框/网页输入框/AI 对话框打完中文且**不选中**，按槽位 1 快捷键（默认 `Option+1`）可在 1–2 秒内（取决于 DeepSeek 接口延迟）原地替换为自然口语英文，且全程不抢焦点。
4. 在菜单栏面板切换任意内置 Persona（`书面/技术/医疗/计算机/法律/广告`）或手填自定义 Persona 后，按槽位 2 快捷键（默认 `Option+2`）直接按对应风格原地替换，无弹窗打断。
5. 在面板点击任一槽位录制新的标准组合键后立即生效无需重启，写入 `~/.smart1/config.json` 重启保留，支持 `Esc` 取消、重键/冲突提示及一键「恢复默认」。
6. 在多行文档/代码编辑器里手动选中一段文字再触发快捷键，仅替换选中部分。
7. 每次触发结束后（无论成功、失败、空输入或切窗），原有剪贴板里的文本或图片都完好还原。
8. 替换完成后紧接着按 `Cmd+Z`，标准 macOS 应用内可直接撤回翻译前的原文。
9. 接口请求未返回前切换到其他软件时，自动取消粘贴并给出短暂的不抢焦 HUD 提示。
10. 面板里开关「开机自启」能准确创建/删除 `~/Library/LaunchAgents/com.smart1.app.plist`，且重启应用后状态显示与磁盘一致。

## 暂不纳入（Out of Scope / V2 待办）

- **macOS IMKit 系统级输入法**：复杂度和签名/沙盒成本过高，V1 用全局热键原地替换已完全满足核心目标。
- **触发时弹出候选词/风格选择浮窗**：打断输入流，违背一键直替体验。
- **超过 2 个槽位的「快捷键 ↔ Persona」动态规则列表**：V1 固定 2 槽位（口语 + 当前 Persona，均支持改键），后续确有需要再出增量 Spec。
- **双击修饰键 / 纯单键触发（如双击 `Option`）**：需引入 `CGEventTap` 与「输入监控」权限且易误触，V1 仅支持标准组合键。
- **流式逐字敲键上屏**：逐字模拟输入容易和用户按键或当前输入法冲突，V1 采用整段原子粘贴。
- **对外分发打包（Developer ID 签名 / Notarization / DMG / App Store）、账号同步、跨平台**：V1 纯个人自用。
- **本地离线大模型（Ollama / MLX）**：DeepSeek API 质量与 1–2 秒延迟已满足 V1 需求。
- **终端（Terminal / iTerm / Warp）专用单行抓取**：终端中 `Cmd+A` 会选中整个滚屏缓冲，V1 仅支持在终端内手动选中文本后触发，不做终端协议适配。

## 待确认问题（Open Questions）

V1 全部问题已闭环：
1. **API Key 存储方式**：已确认存 `~/.smart1/config.json`（目录 `0700`、文件 `0600`，不进 Git）。
2. **开机自启**：已纳入 V1，面板提供开关，底层管理 `~/Library/LaunchAgents/com.smart1.app.plist`（配合 `./scripts/bundle-app.sh --install` 安装到 `~/Applications/smart1.app`）。
3. **快捷键冲突与自定义**：两槽位默认 `Option+1` / `Option+2`，面板支持点击录制标准组合键热更新 + 一键恢复默认。
