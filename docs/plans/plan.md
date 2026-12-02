# 实施计划：smart1 — V1

对应规格：`docs/specs/SPEC.md`

## 总体概述

基于本机 Swift 6.4（SwiftPM、零第三方依赖、无需 Xcode.app）实现 macOS 菜单栏轻量工具 `smart1`：在任意输入框通过 2 个可自定义的全局快捷键实现无感原地英译（槽位 1 固定日常口语，默认 `Option+1`；槽位 2 走面板预设/自定义的 Persona，默认 `Option+2`）。整体按三阶段推进：先完成 100% 可单测的纯核心逻辑 `Smart1Core`，再优先在真机打通高风险的 macOS 系统抓字/粘贴/热键链路（早暴露、早验证），最后补齐菜单栏 Popover 界面、开机自启与正式安装验收。

## 关键架构决策

- **`Smart1Core` / `Smart1App` 严格分层**：`Smart1Core` 只依赖 `Foundation`，通过 `Sendable` 协议（`TextInteracting`、`ClipboardManaging`、`HUDPresenting`、`Translator`）隔离系统与网络，所有边界场景（选区/整框、空输入、切窗防误贴、快速连按取消、异常还原剪贴板）都由 CLT 自带的 `Testing.framework` 确定性单测覆盖。
- **高风险优先真机验证（Checkpoint 2 先于设置面板）**：先打通 `RegisterEventHotKey` + `CGEvent privateState` 抓字粘贴 + 不抢焦 HUD 并在真实输入框跑通，再投入做 SwiftUI 设置面板，避免系统层踩坑造成 UI 返工。
- **Carbon `RegisterEventHotKey` + `CGEventSource(.privateState)`**：支持标准组合键热更新而无需「输入监控」权限，同时隔离物理按住的触发修饰键（`Option`/`Control`），防止串键干扰 `Cmd+A`/`Cmd+C`/`Cmd+V`。
- **本地 `0600` 配置 + 用户级 LaunchAgent**：配置存在 `~/.smart1/config.json`（`0700`/`0600`），自启写入 `~/Library/LaunchAgents/com.smart1.app.plist`，彻底避开本地自签名重编译反复弹 Keychain 密码框和 Developer ID 限制。
- **文档路径规范（`AGENTS.md`）**：过程文档统一放在 `docs/plans/`（`plan.md`、`todo.md`）与 `docs/specs/SPEC.md`。

## 依赖关系图

```text
Task 1（SwiftPM 骨架、共享类型与 bundle-app.sh）
  ├── Task 2（配置落盘与 2 槽位快捷键模型）
  │     ├── Task 3（Prompt 构造与 DeepSeek 翻译客户端）
  │     │     └── Task 4（翻译协调状态机与边界单测）
  │     │           └── [Checkpoint 1：纯核心逻辑与全量单测全绿]
  │     │                 └── Task 5（剪贴板快照、CGEvent 抓字粘贴与 Carbon 热键管理）
  │     │                       └── Task 6（不抢焦 HUD 与菜单栏端到端接线）
  │     │                             └── [Checkpoint 2：真机热键翻译端到端跑通]
  │     └── Task 7（开机自启 LaunchAgent 管理器） <-- Task 1 后即可并行
  │                                               │
  └───────────────────────────────────────────────┴── Task 8（菜单栏 Popover 与点击录键控件）
                                                        └── Task 9（Release 安装与全量 V1 冒烟验收）
                                                              └── [Checkpoint 3：V1 验收交付]
```

## 任务总览

每个任务的详细验收标准、验证命令和涉及文件见 `docs/plans/todo.md`。

### Phase 1：基础骨架与纯核心（`Smart1Core`）
- [ ] Task 1：搭建 SwiftPM 骨架、共享核心类型与 `.app` 打包脚本
- [ ] Task 2：实现 `~/.smart1/config.json` 配置落盘与 2 槽位快捷键模型
- [ ] Task 3：实现 Prompt 生成器与 DeepSeek OpenAI 兼容翻译客户端
- [ ] Task 4：实现翻译协调状态机并补齐全部边界单测

### Checkpoint 1：纯核心逻辑与自动化测试
- [ ] `swift test` 全部 `Smart1CoreTests` 通过且零错误
- [ ] `swift build` 在本机 Swift 6.4.2 CLT 下编译通过
- [ ] `Smart1Core` 不含任何 `AppKit` / `Carbon` 引入

### Phase 2：macOS 系统适配层与真机端到端打通（风险优先）
- [ ] Task 5：实现剪贴板全类型快照、CGEvent 抓字粘贴与 Carbon 动态热键管理
- [ ] Task 6：实现不抢焦浮窗 HUD 并完成菜单栏端到端接线

### Checkpoint 2：macOS 真机热键端到端验证
- [ ] 全部单测与 `swift build` 保持通过
- [ ] `.build/smart1.app` 在真实输入框里按 `Option+1`/`Option+2` 可无选中原地替换，不抢焦点、保留剪贴板、支持 `Cmd+Z` 撤回
- [ ] 真机试手感，确认稳妥后再推进面板 UI

### Phase 3：菜单栏面板、开机自启与正式发布
- [ ] Task 7：实现开机自启用户级 LaunchAgent 管理器（`Smart1Core`）
- [ ] Task 8：实现菜单栏 Popover（点击录键控件、Persona 预设/手填、API 配置、权限引导与自启开关）
- [ ] Task 9：验证 Release `--install` 安装到 `~/Applications/smart1.app` 并过完 V1 全量冒烟

### Checkpoint 3：V1 完成
- [ ] `docs/specs/SPEC.md` 全部 10 条验收标准通过
- [ ] 具备日常长期挂后台使用条件

## 可并行项说明

- **可安全并行**：`Task 7`（`LaunchAtLogin.swift` + 单测）只依赖 `Task 1`，可在 Phase 1–2 期间随时并行完成。
- **必须串行**：`Task 1 → Task 2 → Task 3 → Task 4`（配置/错误/客户端逐层喂给协调器），以及 `Task 4 → Task 5 → Task 6 → Task 8 → Task 9`（协议锁死后再做系统适配与 UI 接线）。

## 风险与应对

| 风险 | 影响 | 应对策略 |
|---|---|---|
| 按热键时物理按住的 `Option`/`Control` 串进合成的 `Cmd+C`/`Cmd+A`/`Cmd+V` | 高 | 统一用 `CGEventSource(stateID: .privateState)` + 显式 `.maskCommand` 发键，触发后加短暂缓冲（~30ms），在 Checkpoint 2 真机实测验证。 |
| 目标软件响应 `Cmd+C` 写剪贴板或响应 `Cmd+V` 读剪贴板偏慢 | 高 | 复制时轮询 `changeCount` 最多 ~120ms（10ms 步进），粘贴后等待 ~150ms 再还原原剪贴板快照。 |
| 本地重新编译导致辅助功能权限失效 | 中 | 始终通过 `scripts/bundle-app.sh` 封装为固定 `CFBundleIdentifier`（`com.smart1.app`）的 `.app`，并提供 `--install` 安装到 `~/Applications/smart1.app`；面板实时展示权限状态与一键跳转按钮。 |
| Swift 6 严格并发下 Carbon C 回调（`InstallEventHandler`）编译报错 | 中 | 将 C 回调桥接隔离在 `HotkeyManager.swift` 内部，通过 `Unmanaged` 指针切回 `@MainActor`，保持 `Smart1Core` 纯净无警告。 |
| 在终端或长文档忘了选中误触发 `Cmd+A` | 中 | 选中优先抓取兜底；Spec 已明确终端需先选中再触发；标准编辑器里按 `Cmd+Z` 可一键还原。 |

## 待决问题

无——V1 全部问题已在 `docs/specs/SPEC.md` 中确认闭环。
