# 实施计划：Windows 并行客户端（`option1`）

参考文档：
- 意图基准：[docs/intent/windows-client.md](../intent/windows-client.md)
- 交互与功能基准：[docs/specs/SPEC-option1-redesign.md](../specs/SPEC-option1-redesign.md)
- 自动更新基准：[docs/specs/SPEC-auto-update.md](../specs/SPEC-auto-update.md)
- 视觉规范基准：[DESIGN.md](../../DESIGN.md)

## 概览（Overview）

在现有 `option1` 仓库内以完全隔离的 `windows/` 目录并行交付一套 Windows 10/11（`x64`）桌面客户端，功能完整对齐 macOS 原生版：系统托盘常驻、默认全局快捷键 `Ctrl+1`（口语）/ `Ctrl+2`（Persona）、可编辑区选区优先原地直替（附带焦点切窗取消与剪贴板全格式深度快照还原）、只读选区不抢焦悬浮译文卡片、四栏深/浅色设置主窗口、开机自启以及基于 `hinson0/option1` GitHub Releases 的无打扰自动更新。整个 Windows 端构建与打包在独立目录及 CI Job 中完成，**零改动**现有 `Sources/`、`Tests/`、`Package.swift` 与 `scripts/bundle-app.sh`。

## 架构决策（Architecture Decisions）

### 1. 并行目录结构（严格隔离 macOS 工程）
在仓库根目录新增 `windows/`，与 Swift 工程零耦合：
- `windows/Option1.sln`
- `windows/src/Option1.Core/`（`net10.0` 纯核心类库，零 UI/Win32 依赖，100% 可单元测试）
- `windows/src/Option1.App/`（`net10.0-windows` WPF 桌面主程序，单文件或单目录自包含发布）
- `windows/tests/Option1.Core.Tests/`（`net10.0` xUnit 单元测试项目）
- `windows/installer/option1.iss`（Inno Setup 用户级安装脚本）
- `windows/assets/AppIcon.ico`（由现有 `Resources/AppIcon.png` 转换生成多分辨率图标）

**理由**：macOS 维持纯 Swift 原生（~14 MB 内存、零第三方依赖），Windows 独立演化，两端共享产品规格与数据契约而非强行共用 UI 运行时，互不拖累。

### 2. 技术选型：C# / .NET 10 LTS WPF（`win-x64` self-contained）+ Inno Setup 用户级安装器
- **为什么选它**：
  - **对家人零门槛 & 足够轻**：.NET 10 LTS self-contained 配合单包打包 + Inno Setup LZMA2 压缩，最终安装器约 `28–35 MB`；无需提示家人安装 `.NET Runtime` 或 `WebView2`；单进程无多进程浏览器壳开销，常驻空闲内存约 `25–35 MB`。
  - **不抢焦浮窗与高 DPI 原生稳定**：通过 Win32 `WS_EX_NOACTIVATE | WS_EX_TOPMOST | WS_EX_TOOLWINDOW` 叠加 WPF `ShowActivated="False"`，HUD 胶囊与只读浮卡可做到 `<5ms` 弹出且绝不抢占宿主输入焦点，原生支持 Per-Monitor V2 DPI 缩放。
  - **系统能力一等公民**：P/Invoke 直接对接 `RegisterHotKey`、`SendInput`、`OpenClipboard`/`EnumClipboardFormats` 与 Windows UI Automation（`UIAutomationClient`），方便做密码框防护、只读态判断和窗口焦点守卫。
- **否决的备选方案**：
  - *Electron*：安装包与常驻内存动辄 150–250 MB，直接违背轻量约束。
  - *Tauri v2 / WebView2*：底层 Chromium 渲染/GPU 子进程预热即占 50–100 MB 内存；Windows 下透明 `WS_EX_NOACTIVATE` WebView2 悬浮窗容易出现抢焦、白屏闪烁或输入法穿透问题。
  - *纯 Win32 / Direct2D*：手搓四栏深浅色设置页、滚动列表、中文排版与高 DPI 适配的研发与维护成本过高，收益不成比例。

### 3. 双端统一的核心契约（Unified Core Contract）
`Option1.Core` 在逻辑与 JSON 契约上与 `Sources/Option1Core` 保持逐项对齐：
- **配置路径与结构**：`%APPDATA%\option1\config.json`（当前用户目录，重装/自动更新零丢失），JSON 字段完全对齐 `AppConfig`（`api`、`persona`、`hotkeys`、`translation`、`ui`、`update`）。
- **API 与提示词**：默认 `https://api.deepseek.com/v1` + `deepseek-chat`；仅在官方 DeepSeek 端点下支持回退读取 `DEEPSEEK_API_KEY` 环境变量；5 个内置 Persona（`口语化`、`书面`、`计算机`、`医疗`、`学术`）+ `自定义`；与 macOS 完全一致的 `PromptBuilder` 中英互译/固定译英系统提示词、`temperature`（`0.6` / `0.3`）、外层成对引号清理、`30_000` 字上限与 `15s` 请求超时。
- **Windows 默认快捷键**：槽位 1 口语模式默认 `Ctrl+1`，槽位 2 Persona 模式默认 `Ctrl+2`；底层存储 Win32 修饰键掩码（`MOD_*`）与虚拟键码（`VK_*`），注册时统一附加 `MOD_NOREPEAT` 防止长按连发，支持设置页胶囊控件热更新改键、冲突提示与恢复默认。

### 4. 单文件用户级安装包与静默自动更新闭环
- **免提权安装**：Inno Setup 配置 `PrivilegesRequired=lowest` 与 `DefaultDirName={localappdata}\Programs\option1`，安装和后续升级全程**无需 UAC 管理员弹窗**。
- **发布资产与 macOS 零冲突**：Windows 安装包命名为 `option1-v<version>-windows-x64-setup.exe`（**不使用 `.zip`**），确保现有 macOS `Sources/Option1Core/UpdateClient.swift` 的 `.zip` 匹配逻辑**零修改、零误匹配**。
- **联合发版流水线**：`.github/workflows/release.yml` 并行跑 `build-macos` 与 `build-windows`；`publish-release` 汇总两端构建产物并统一生成一份 `SHA256SUMS.txt` 发布到 `hinson0/option1` GitHub Releases。
- **应用内自动更新**：Windows `AppUpdater` 启动延迟 `5s` 静默检查 `releases/latest`（24 小时节流），仅放行 `https://github.com` / `*.githubusercontent.com` 资产并强校验 `SHA256SUMS.txt`；用户点击「立即更新并重启」后，带参数拉起校验通过的 setup 安装包（`/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /CLOSEAPPLICATIONS /RESTARTAPPLICATIONS /DIR="<installDir>"`）并主动退出当前进程，由 Inno Setup 完成文件替换并重新拉起新版 `option1.exe`。

## 依赖图（Dependency Graph）

```text
Task 1: windows/ 工程骨架 + CI build-windows
   │
   ├── Task 2: Option1.Core 配置 / Prompt / Hotkey / TranslationClient (+ xUnit)
   │      │
   │      └── Task 3: Option1.Core Coordinator / SemVer / ReleaseClient / Checksum (+ xUnit)
   │             │
   │       [Checkpoint 1: Core 单测全绿]
   │             │
   │             ├── Task 4: 单实例互斥 / 系统托盘 / 开机自启 / RegisterHotKey
   │             │      │
   │             │      └── Task 5: 深度剪贴板快照 + UIA 只读/密码识别 + SendInput 抓贴
   │             │             │
   │             │             └── Task 6: 不抢焦 StatusHUD + 端到端原地直替闭环
   │             │                    │
   │             │              [Checkpoint 2: 真机 Ctrl+1/2 原地直替验收]
   │             │                    │
   │             │                    ├── Task 7: 只读选区不抢焦浮卡 (TranslationResultWindow)
   │             │                    ├── Task 8: Option1Theme + 4 栏主窗壳 + 快捷翻译页
   │             │                    └── Task 9: 提示词 / 大模型 / 通用与外观页
   │             │                           │
   │             │                     [Checkpoint 3: 全 UI 与只读浮卡真机验收]
   │             │                           │
   │             └──────────────────────────┴── Task 10: AppUpdater 静默更新调度与 UI 联动
   │                                                 │
   └── Task 11: Inno Setup 安装包 + release.yml 双端合并发版
          │
          └── Task 12: README / CHANGELOG 同步与双端最终回归
                 │
           [Checkpoint 4: 双端发版 + Windows 跨版本自动更新实测]
```

## 分阶段任务清单（Task List）

详细验收标准、验证命令、依赖与预估范围见 [docs/plans/todo-windows-client.md](./todo-windows-client.md)。

### Phase 1：工程基座与纯核心层（Tasks 1–3）
- [x] Task 1：搭建 `windows/` .NET 10 LTS 解决方案骨架并在 `.github/workflows/release.yml` 接入 `build-windows` CI
- [x] Task 2：实现 `Option1.Core` 配置、预设、Prompt、Windows 快捷键模型与 HTTP 翻译客户端（含 xUnit 单测）
- [x] Task 3：实现 `Option1.Core` 翻译协调器、语义化版本、GitHub Releases 客户端、SHA-256 校验与安装计划（含 xUnit 单测）
- **Checkpoint 1**：本地 `dotnet@10` 31/31 全绿（`windows-latest` CI 待 push 后触发）；macOS 上 `swift test`（62/62）与 `swift build` 零回归。

### Phase 2：Win32 系统引擎与原地翻译闭环（Tasks 4–6）
- [x] Task 4：实现单实例互斥锁、系统托盘图标与快捷菜单、`HKCU` 开机自启与热更新 `RegisterHotKey` 管理器
- [x] Task 5：实现 Win32 全格式剪贴板快照还原与 `SystemTextInteractor`（松键等待、`SendInput`、HWND/PID 焦点守卫、UIA 密码与只读探测）
- [x] Task 6：实现不抢焦 `StatusHUD` 并打通端到端 `Ctrl+1` / `Ctrl+2` 原地直替流程
- **Checkpoint 2（早测高风险链路）**：代码与纯几何/UIA 分类单测已通过；待真实 Windows 10/11 机子上实测记事本/浏览器/微信中 `Ctrl+1` / `Ctrl+2` 原地直替、剪贴板还原、切窗取消与密码框跳过。

### Phase 3：只读悬浮译文卡与四栏设置界面（Tasks 7–9）
- [x] Task 7：实现不抢焦只读选区悬浮译文卡（DPI 自适应与屏幕边界约束、Persona 切换重译、一键复制反馈、`Esc` 关闭）
- [x] Task 8：实现 `Option1Theme`（深/浅/跟随系统 + DWM 暗色标题栏）、四栏 `MainWindow` 壳体与「快捷翻译」页（含胶囊录键器）
- [x] Task 9：实现「提示词」「大模型」（含测试连接）与「通用与外观」页面
- **Checkpoint 3**：编译通过；待真实 Windows 10/11 多 DPI 缩放下验收 4 个设置页、深浅色切换、快捷键录制与只读浮卡交互。

### Phase 4：安装包、自动更新与联合发版（Tasks 10–12）
- [x] Task 10：实现 `AppUpdater`（启动延迟 5s + 24 小时节流 + SHA-256 校验 + Inno Setup 静默安装接力）并接入托盘、侧边栏圆点与通用页更新卡片
- [x] Task 11：编写 `windows/installer/option1.iss` 并改造 `.github/workflows/release.yml` 合并 macOS + Windows 产物及统一 `SHA256SUMS.txt`
- [x] Task 12：更新 `README.md`、`README.zh-CN.md` 与 `CHANGELOG.md`（补充 Windows 安装、SmartScreen 首次放行与 `Ctrl+1`/`Ctrl+2` 说明），并完成双端本地编译/单测/发布包校验
- **Checkpoint 4**：本地 `dotnet build/test/publish -r win-x64` 与 `swift test/build` 全绿；待推送触发 GitHub Actions 联合 Release 并于真实 Windows 10/11 完成跨版本自动更新实测。

## 风险与应对（Risks and Mitigations）

| 风险点 | 影响程度 | 应对策略 |
|---|---|---|
| 用户物理按住 `Ctrl` 未松开导致与合成 `Ctrl+C`/`Ctrl+A`/`Ctrl+V` 串键 | 高 | 复制/粘贴前通过 `GetAsyncKeyState` 轮询等待 `Ctrl`/`Alt`/`Shift`/`Win` 修饰键释放（设合理上限如 250ms），并在记事本、Chrome、微信中实测验证 |
| 微信、剪贴板历史工具、Office 占用 `OpenClipboard` 导致失败 | 高 | 剪贴板读写与快照均采用有界重试退避（如 10 次 × 15ms），并基于 `EnumClipboardFormats` 备份并还原全格式内容（失败时清晰报错，绝不悄悄吞掉） |
| Electron / Chromium / 微信 / WPS 中 UIA 只读态误判 | 高 | 综合 `IsPassword`、`ValuePattern.IsReadOnly`、`TextPattern`、`ControlType` 等多信号判定；凡确认只读的场景绝不触发 `Ctrl+A` |
| Windows UIPI 安全隔离导致无法向管理员权限窗口发送按键 | 中 | 标准用户权限不强行提权；当目标窗口拒绝 `SendInput` 或抓字超时时，通过 HUD 给出明确克制提示并立刻还原原剪贴板 |
| 无付费代码签名证书触发 SmartScreen 与 Defender 误报 | 中 | 避免加壳混淆，能用 `RegisterHotKey` 就不用低级键盘钩子 `WH_KEYBOARD_LL`；在 README 与 Release Notes 明确写出首次点击「更多信息 → 仍要运行」的一步引导 |
| 双端共同写入 `SHA256SUMS.txt` 引发 macOS 更新器异常 | 高 | CI 由 `publish-release` 统一汇总两份产物后一次生成 `SHA256SUMS.txt`；Windows 安装包使用 `.exe` 后缀，完全避开 macOS 更新器的 `.zip` 匹配规则 |
| 本地 Mac 无法直接执行 Windows WPF 运行时 UI 测试 | 中 | 本机已通过 Homebrew `dotnet@10` + `EnableWindowsTargeting` 验证全量编译与 `Option1.Core` xUnit 单测；UI 交互与真机热键由 GitHub Actions `windows-latest` 与真实 Windows 10/11 机子实测验收 |

## 编码前待拍板项（Open Questions）

1. **技术栈与节奏确认**：采用 `C# / .NET 10 LTS WPF + Inno Setup` 并按上述 4 个阶段增量推进。
2. **工作区既有未提交改动处理**：当前 `git status` 显示工作区已有 12 个关于 macOS `menubar-default-and-accessibility-sync` 的未提交修改，动手前你是先提交/处理掉这批 macOS 改动，还是直接保持它们不动、仅在 `windows/` 与 `.github/workflows/release.yml` 内隔离推进？
