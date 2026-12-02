# 任务清单：smart1 — V1

对应计划：`docs/plans/plan.md` | 对应规格：`docs/specs/SPEC.md`

---

## Task 1：搭建 SwiftPM 骨架、共享核心类型与 `.app` 打包脚本

**任务说明：** 初始化 SwiftPM 工程结构（`Smart1Core` 库、`Smart1App` 可执行目标、`Smart1CoreTests` 测试目标），添加 `.gitignore`，定义核心共享类型（`TranslationMode`、`PersonaPreset`、`Smart1Error`），并编写 `scripts/bundle-app.sh`，第一时间跑通本机 CLT 编译与菜单栏 `.app` 打包。

**验收标准：**
- [x] `Package.swift` 正确配置 `Smart1Core`、`Smart1App`、`Smart1CoreTests`（macOS 14+，零第三方依赖）。
- [x] `Sources/Smart1Core/Smart1Types.swift` 定义 `Sendable` 的 `TranslationMode`、`PersonaPreset`（`书面`、`技术`、`医疗`、`计算机`、`法律`、`广告`）及带简洁中文 `hudMessage` 的 `Smart1Error`。
- [x] `scripts/bundle-app.sh` 可生成 ad-hoc 签名的 `.build/smart1.app`（`CFBundleIdentifier = com.smart1.app`、`LSUIElement = true`），并支持 `--install` 安装到 `~/Applications/smart1.app`。

**验证步骤：**
- [x] 测试通过：`swift test`
- [x] 构建成功：`swift build && ./scripts/bundle-app.sh`
- [ ] 手工核对：`open .build/smart1.app` 启动后菜单栏出现图标、无 Dock 图标，且可正常退出。

**前置依赖：** 无

**预计涉及文件：**
- `Package.swift`
- `.gitignore`
- `scripts/bundle-app.sh`
- `Sources/Smart1Core/Smart1Types.swift`
- `Sources/Smart1App/Smart1AppMain.swift`

**规模估算：** 中（5 个文件）

---

## Task 2：实现 `~/.smart1/config.json` 配置落盘与 2 槽位快捷键模型

**任务说明：** 实现可自定义改键的 2 槽位 `HotkeyBinding` 模型（键码、修饰键位掩码、合法性校验、展示文案、默认 `⌥1`/`⌥2`）以及 `AppConfig` + `ConfigStore`，支持在 `~/.smart1/config.json` 按 `0700`/`0600` 权限读写并兼容 `DEEPSEEK_API_KEY` 环境变量兜底。

**验收标准：**
- [x] `HotkeyBinding` 校验至少包含 1 个修饰键（`⌘/⌥/⌃/⇧`）+ 主键，生成可读标签（如 `⌥1`、`⌃⇧T`），拦截槽位 1/2 重复绑定，并支持恢复默认。
- [x] `ConfigStore` 在配置文件不存在时返回默认值，写入时确保目录权限 `0700`、文件权限 `0600`，且存储 `apiKey` 为空时回退读取 `DEEPSEEK_API_KEY`。
- [x] `AppConfig` 完整持久化 `apiConfig`（默认 `https://api.deepseek.com/v1`、`deepseek-chat`）、当前 Persona 预设/自定义文本及 2 个快捷键槽位。

**验证步骤：**
- [x] 测试通过：`swift test --filter "ConfigTests|HotkeyBindingTests"`
- [x] 构建成功：`swift build`
- [x] 手工核对：单测在临时目录中真实校验 POSIX 权限（`0700`/`0600`），不污染宿主 `~/.smart1/`。

**前置依赖：** Task 1

**预计涉及文件：**
- `Sources/Smart1Core/HotkeyBinding.swift`
- `Sources/Smart1Core/Config.swift`
- `Tests/Smart1CoreTests/HotkeyBindingTests.swift`
- `Tests/Smart1CoreTests/ConfigTests.swift`

**规模估算：** 中（4 个文件）

---

## Task 3：实现 Prompt 生成器与 DeepSeek OpenAI 兼容翻译客户端

**任务说明：** 实现 `PromptBuilder`（覆盖口语、6 个内置 Persona 与自定义 Persona）和 `TranslationClient`（对接 OpenAI 兼容 `POST /chat/completions`，默认 DeepSeek），通过可注入 HTTP 传输协议实现无真实网络的确定性单测。

**验收标准：**
- [x] `PromptBuilder` 能为 `.colloquial`、全部 6 个内置 Persona 及自定义 Persona 生成对应 System Prompt（自定义为空时优雅回退），明确约束只输出英文译文并保留代码/URL/标识符。
- [x] `TranslationClient` 规范化 `baseURL` 各种写法（带/不带尾斜杠、`/v1` 或 `/chat/completions`），按 `temperature: 0.3`、`stream: false`、`15s` 超时发请求，并清理译文首尾空白与多余外层引号。
- [x] HTTP 401/429/500、畸形响应及网络超时均准确映射为对应的 `Smart1Error`。

**验证步骤：**
- [x] 测试通过：`swift test --filter "PromptBuilderTests|TranslationClientTests"`
- [x] 构建成功：`swift build`
- [x] 手工核对：确认 `swift test` 全程无任何真实网络请求。

**前置依赖：** Task 2

**预计涉及文件：**
- `Sources/Smart1Core/PromptBuilder.swift`
- `Sources/Smart1Core/TranslationClient.swift`
- `Tests/Smart1CoreTests/PromptBuilderTests.swift`
- `Tests/Smart1CoreTests/TranslationClientTests.swift`

**规模估算：** 中（4 个文件）

---

## Task 4：实现翻译协调状态机并补齐全部边界单测

**任务说明：** 实现 `TranslationCoordinator` 及其 `Sendable` 协议边界（`TextInteracting`、`ClipboardManaging`、`HUDPresenting`、`Translator`），串起前置校验、防重入取消、焦点 PID 守护、选中优先/整框回退抓字、安全粘贴与全路径剪贴板还原。

**验收标准：**
- [x] 有选中时仅替选中；无选中时回退抓整框；空输入直接终止且不调用 `Translator`。
- [x] 请求未返回前再次触发快捷键时取消前一次任务，确保过期译文绝不被粘贴。
- [x] 全部退出路径（成功、空输入、接口失败、取消、切窗）均还原原始剪贴板快照；切窗时中止粘贴并触发 `.focusChanged` HUD 提示。

**验证步骤：**
- [x] 测试通过：`swift test --filter TranslationCoordinatorTests`
- [x] 构建成功：`swift build`
- [x] 手工核对：确认 `Sources/Smart1Core/` 下零 `import AppKit` / `import Carbon`。

**前置依赖：** Task 3

**预计涉及文件：**
- `Sources/Smart1Core/TranslationCoordinator.swift`
- `Tests/Smart1CoreTests/TranslationCoordinatorTests.swift`

**规模估算：** 小（2 个文件）

---

## Checkpoint 1：Task 1–4 完成后（纯核心阶段）
- [x] `swift test` 全部核心与状态机单测通过
- [x] `swift build` 在 Swift 6 严格并发下零报错编译
- [x] `Smart1Core` 保持 100% 纯 `Foundation`

---

## Task 5：实现剪贴板全类型快照、CGEvent 抓字粘贴与 Carbon 动态热键管理

**任务说明：** 在 `Smart1App` 实现 macOS 系统层适配器：支持全类型数据的 `NSPasteboard` 快照/还原、基于 `CGEventSource(.privateState)` + `.maskCommand` 的防串键抓字粘贴与辅助功能检查，以及支持动态改键/挂起/冲突回滚的 Carbon `RegisterEventHotKey` 管理器。

**验收标准：**
- [x] `ClipboardSnapshot` 深拷贝并还原 `NSPasteboardItem` 的所有类型与原始 `Data`（纯文本、富文本、图片、文件 URL）。
- [x] `TextInteractor` 检查 `AXIsProcessTrusted`，以 `.privateState` + 显式 `.maskCommand` 发 `Cmd+C` 轮询 `changeCount`（~120ms）判断选区，无选区再发 `Cmd+A`+`Cmd+C`，并在 `Cmd+V` 后等待 ~150ms 再交回剪贴板还原。
- [x] `HotkeyManager` 支持两槽位动态注册/反注册、录键期间挂起全局热键，注册冲突时自动回滚旧绑定。

**验证步骤：**
- [x] 测试通过：`swift test`
- [x] 构建成功：`swift build`
- [x] 手工核对：代码走查确认已使用 `.privateState`、`.maskCommand`，且未引入任何需要「输入监控」权限的 API。

**前置依赖：** Task 4

**预计涉及文件：**
- `Sources/Smart1App/ClipboardSnapshot.swift`
- `Sources/Smart1App/TextInteractor.swift`
- `Sources/Smart1App/HotkeyManager.swift`

**规模估算：** 中（3 个文件）

---

## Task 6：实现不抢焦浮窗 HUD 并完成菜单栏端到端接线

**任务说明：** 实现无边框不抢焦浮窗 `StatusHUD`（`NSPanel`），并在 `Smart1AppMain` 接通 `NSStatusItem`、`HotkeyManager`、`TranslationCoordinator` 与 `ConfigStore`，使 `Option+1` / `Option+2` 在真实 macOS 输入框里端到端跑通。

**验收标准：**
- [x] `StatusHUD` 使用非激活态 `NSPanel`（`canBecomeKey = false`、`ignoresMouseEvents = true`、`level = .floating`），展示翻译中状态（如 `翻译中 · 口语` / `翻译中 · 技术`）及 ~2 秒自动消失的错误提示，全程不抢输入焦点。
- [x] 菜单栏图标在空闲与翻译中状态间清晰切换。
- [x] 按下 `Option+1` / `Option+2` 可在真实输入框走完抓字 → DeepSeek 翻译 → 原地替换 → 还原剪贴板全链路。

**验证步骤：**
- [x] 测试通过：`swift test`
- [x] 构建成功：`./scripts/bundle-app.sh`
- [ ] 手工核对：给 `.build/smart1.app` 授予辅助功能权限并配置 `DEEPSEEK_API_KEY`，在浏览器/聊天输入框实测 `Option+1`（核对无选中替换、HUD 不抢焦、`Cmd+Z` 撤回、剪贴板文字/图片保留）。

**前置依赖：** Task 5

**预计涉及文件：**
- `Sources/Smart1App/StatusHUD.swift`
- `Sources/Smart1App/Smart1AppMain.swift`

**规模估算：** 小（2 个文件）

---

## Checkpoint 2：Task 5–6 完成后（真机端到端跑通）
- [x] `swift test` 与 `./scripts/bundle-app.sh` 均通过
- [ ] 真实 macOS 输入框实测 `Option+1` 原地翻译无串键、不抢焦、不丢剪贴板
- [ ] 真机过一遍手感后再继续做设置面板 UI

---

## Task 7：实现开机自启用户级 LaunchAgent 管理器（`Smart1Core`）

**任务说明：** 在 `Smart1Core` 实现 `LaunchAtLoginManager`，负责生成、写入、检测与移除 `~/Library/LaunchAgents/com.smart1.app.plist`，并补齐 Swift Testing 单测。

**验收标准：**
- [x] 生成合法的 macOS LaunchAgent XML plist（`Label: com.smart1.app`、`ProgramArguments: [<executablePath>]`、`RunAtLoad: true`、`KeepAlive: false`）。
- [x] `setEnabled(true/false)` 幂等，缺失目录时自动创建 `LaunchAgents/`，`isEnabled` 准确反映磁盘现状。
- [x] 单测全程在临时目录运行，不触碰宿主真实 `~/Library/LaunchAgents/`。

**验证步骤：**
- [x] 测试通过：`swift test --filter LaunchAtLoginTests`
- [x] 构建成功：`swift build`
- [x] 手工核对：生成的 plist 样本可通过 `plutil -lint` 校验。

**前置依赖：** Task 1（可与 Task 2–6 并行）

**预计涉及文件：**
- `Sources/Smart1Core/LaunchAtLogin.swift`
- `Tests/Smart1CoreTests/LaunchAtLoginTests.swift`

**规模估算：** 小（2 个文件）

---

## Task 8：实现菜单栏 Popover（点击录键控件、Persona 编辑、API 配置与权限引导）

**任务说明：** 构建 `ShortcutRecorderView`（点击录制标准组合键、`Esc` 取消）与 `PopoverView`（SwiftUI 菜单栏面板），并与 `AppDelegate`、`ConfigStore`、`HotkeyManager`、`LaunchAtLoginManager` 接通。

**验收标准：**
- [x] 面板展示辅助功能权限状态（未授权时带一键打开系统设置按钮）、「开机自启」开关及退出按钮。
- [x] 两个快捷键槽位支持点击录键（录制时自动挂起全局热键）、`Esc` 取消、重键/缺修饰键/冲突内联提示、热更新生效及一键「恢复默认」。
- [x] Persona 区域提供 `书面/技术/医疗/计算机/法律/广告` 预设标签 + 可编辑自定义 Persona 输入框；API 区域提供 `API Key`（`SecureField`）、`Base URL`、`Model` 及「测试连接」按钮，变更实时写入 `~/.smart1/config.json`。

**验证步骤：**
- [x] 测试通过：`swift test`
- [x] 构建成功：`swift build && ./scripts/bundle-app.sh`
- [ ] 手工核对：打开面板改绑槽位 2 快捷键，验证不重启即生效、重启仍保留及「恢复默认」；切换不同 Persona 验证 `Option+2` 译文风格匹配。

**前置依赖：** Task 6、Task 7

**预计涉及文件：**
- `Sources/Smart1App/ShortcutRecorderView.swift`
- `Sources/Smart1App/PopoverView.swift`
- `Sources/Smart1App/Smart1AppMain.swift`

**规模估算：** 中（3 个文件）

---

## Task 9：验证 Release `--install` 安装（`~/Applications/smart1.app`）与全量 V1 冒烟验收

**任务说明：** 验证 Release 优化构建（`swift build -c release`）和 `./scripts/bundle-app.sh --install` 安装到 `~/Applications/smart1.app`，逐条完成 `docs/specs/SPEC.md` 全部 10 条验收标准的真机冒烟。

**验收标准：**
- [x] `./scripts/bundle-app.sh --install` 完成 Release 编译、打包与 ad-hoc 签名并安装至 `~/Applications/smart1.app`，启动后无 Dock 图标且正常运行。
- [ ] 面板开启「开机自启」生成指向 `~/Applications/smart1.app` 的合法 `~/Library/LaunchAgents/com.smart1.app.plist`（通过 `plutil -lint`），关闭后干净移除。
- [ ] `docs/specs/SPEC.md` 的 10 条验收标准逐条验证通过（含多行文档选区替换、切窗防误贴、文本与图片剪贴板还原、`Cmd+Z` 撤回）。

**验证步骤：**
- [x] 测试通过：`swift test`
- [x] 构建成功：`swift build -c release && ./scripts/bundle-app.sh --install`
- [ ] 手工核对：对 `~/Applications/smart1.app` 执行全部 10 项冒烟测试并勾选结果。

**前置依赖：** Task 8

**预计涉及文件：**
- `scripts/bundle-app.sh`（仅按需微调 Release/安装细节）
- `docs/plans/todo.md`

**规模估算：** 小（2 个文件）

---

## Checkpoint 3：Task 7–9 完成后（V1 验收交付）
- [x] 全部 Swift Testing 单测通过（`swift test`）
- [x] Release 版本已安装到 `~/Applications/smart1.app`
- [ ] `docs/specs/SPEC.md` 全部 10 条验收标准勾完（填 Key 实机冒烟）
- [ ] 交付日常使用
