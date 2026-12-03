# 实施计划：option1 全仓改名、独立主窗口重设计与只读选区浮卡翻译

对应规格：`docs/specs/SPEC-option1-redesign.md`（基于 V1 `docs/specs/SPEC.md`）  
详细任务清单：`docs/plans/todo-option1-redesign.md`  
视觉方向契约：`.impeccable/surfaces/sources-option1app-mainwindowview-swift.md`

## 总体概述

基于已确认的增量规格，分三阶段把 `smart1` 升级为 `option1`（V2）：
1. **先做纯粹改名与纯核心层（`Option1Core`）扩展**：确保配置迁移、自动中英互译与只读选区状态机 100% 由 `swift test` 确定性验证，不引入任何 `AppKit` 依赖。
2. **优先打通高风险的 macOS 系统交互层**：通过 Accessibility 实现可编辑性判定（只读区绝不发 `Cmd+A`）、构建光标旁只读悬浮译文卡片与升级版不抢焦药丸 HUD，提前验证无串键、不污染剪贴板的核心手感。
3. **落地豆包输入法风格的 macOS 独立主窗口 UI、打包脚本与收尾评审**：以 4 栏左侧导航 + 右侧深/浅炭灰分组卡片替换旧 340pt `NSPopover`，同步更新发布流水线与文档，并完成 `impeccable` 独立评审及 `DESIGN.md` / `.impeccable/design.json` 落盘。

## 关键架构决策

- **改名与功能解耦（Task 1 独立先行）**：先把目录、Target、核心类型符号改名为 `Option1*` 并保证现有单测 100% 绿灯，再在其上叠加新功能，避免「大改名 + 逻辑大改」缠在一起难以定位回归。
- **只读译文浮卡协议化隔离（`ResultCardPresenting`）**：在 `Option1Core` 中通过轻量 `Sendable` 协议向 UI 吐出 `TranslationCardPayload`（原文、译文、模式、模型、耗时），使只读选区状态机全部可单元测试，不依赖真窗口。
- **旧配置只读复制迁移 + 旧自启防双启清理**：`ConfigStore.load()` 发现 `~/.option1/config.json` 缺失且 `~/.smart1/config.json` 存在时自动复制迁移并强制 `0700`/`0600` 权限，绝不删除旧目录；`LaunchAtLoginManager` 启用 `com.option1.app.plist` 时自动移除遗留的 `com.smart1.app.plist`。
- **独立主窗口 + 常驻无 Dock（`LSUIElement = true`）**：使用 `NSWindow`（`.fullSizeContentView` + 隐藏标题文字融合三色交通灯）承载 SwiftUI 4 栏主界面，关闭按钮仅执行隐藏不终止进程；菜单栏图标支持「打开主窗口（默认）」与「轻量快捷菜单」两种点击模式。
- **双主题 Token 收敛（`Option1Theme`）**：把深炭黑（`#1B1B1E` / `#131315` / `#222225`）与浅色清雾（`#F3F4F6` / `#FAFAFC` / `#FFFFFF`）以及通过 WCAG AA 校验的主蓝与语义色收口为统一 Token，所有 4 个子页面、译文浮卡与 HUD 共享同一视觉系统。

## 依赖关系图

```text
Task 1（全仓改名骨架：Package.swift + Option1Core/App/Tests 零行为变更迁移）
  ├── Task 2（Config 扩展、~/.smart1 自动迁移 & LaunchAtLogin 切 com.option1.app）
  │     └── Task 3（PromptBuilder 自动中英互译 & TranslationCoordinator 只读浮卡分支）
  │           └── [Checkpoint 1：Option1Core 纯核心逻辑与全量单测全绿]
  │                 ├── Task 4（TextInteractor Accessibility 只读判定，只读禁用 Cmd+A）
  │                 │     └── Task 5（只读悬浮译文卡 TranslationResultPanel & 升级版 StatusHUD）
  │                 │           └── [Checkpoint 2：只读浮卡 + 原地直替系统链路验证]
  │                 └── Task 6（Option1Theme、ViewModel、独立主窗口壳体与菜单栏双模式入口）
  │                       ├── Task 7（「快捷翻译」页与「提示词」页 UI + 宽胶囊录键控件）
  │                       ├── Task 8（「大模型」页与「通用与外观」页 UI + 移除旧 PopoverView）
  │                       └── Task 9（打包/CI/文档更新、impeccable 评审与 DESIGN.md 落盘）
  │                             └── [Checkpoint 3：V2 全量验收交付]
```

## 任务总览

### Phase 1：全仓更名与核心逻辑升级（`Option1Core`）
- [ ] Task 1：迁移 SwiftPM 工程与核心模块符号至 `Option1*`（保持既有测试全绿）
- [ ] Task 2：扩展 `AppConfig`、实现 `~/.smart1` 自动复制迁移与 `LaunchAtLogin` 更名清理
- [ ] Task 3：升级 `PromptBuilder` 自动中英互译与 `TranslationCoordinator` 只读选区浮卡状态机

### Checkpoint 1：纯核心逻辑与自动化测试
- [ ] `swift test` 全部 `Option1CoreTests` 通过且零错误
- [ ] `swift build` 在 Swift 6 严格并发下编译通过
- [ ] `Sources/Option1Core/` 零 `AppKit` / `Carbon` / `SwiftUI` 引入

### Phase 2：macOS 系统层探测、只读译文浮卡与新版 HUD
- [ ] Task 4：在 `TextInteractor` 中实现 Accessibility 可编辑性探测与只读选区保护
- [ ] Task 5：实现只读悬浮译文卡片 `TranslationResultPanel` 与升级版不抢焦药丸 `StatusHUD`

### Checkpoint 2：系统核心链路验证
- [ ] `swift test` 与 `swift build` 保持全绿
- [ ] 可编辑框原地直替与只读区选字弹浮卡均不污染原剪贴板、不发错误 `Cmd+A`/`Cmd+V`

### Phase 3：豆包风格独立主窗口、打包发布与收尾验收
- [ ] Task 6：搭建 `Option1Theme`、扩展 `Option1ViewModel`、实现融合交通灯的独立主窗口壳体与菜单栏入口
- [ ] Task 7：实现「快捷翻译」页（场景预览卡 + 宽胶囊录键复位控件 + 翻译策略）与「提示词」页
- [ ] Task 8：实现「大模型」页与「通用与外观」页，彻底移除旧版 `PopoverView.swift`
- [ ] Task 9：更新 `bundle-app.sh` / CI / 双语文档，完成 `impeccable` 独立评审、落盘 `DESIGN.md` 与 Spec 合入

### Checkpoint 3：V2 完整交付
- [ ] `docs/specs/SPEC-option1-redesign.md` 全部 7 条验收标准通过
- [ ] `.build/option1.app` 与 Release 构建打包验证通过，仓库无遗留旧构建引用

## 可并行项说明

- **可安全并行**：Checkpoint 1 通过后，`Task 4/5`（系统抓字判定 + 译文浮卡 + HUD）与 `Task 6`（主窗口壳体与主题 Token）接口解耦，可并行推进；`Task 7` 与 `Task 8`（左侧不同 Tab 子视图）在 `Task 6` 落地后也可并行编写。
- **必须串行**：`Task 1 → Task 2 → Task 3`（改名 → 数据模型 → 状态机）；`Task 5 + Task 7 + Task 8 → Task 9`（全部 UI 完成后统一打包、评审与文档化）。

## 风险与应对

| 风险 | 影响 | 应对策略 |
|---|---|---|
| Electron / 浏览器部分区域未按标准暴露 `AXEditable` 导致误判只读或可编辑 | 高 | 明确区分「确认只读角色（`AXStaticText`/`AXWebArea`/`AXScrollArea` 等无写权限）」与「未知/可编辑」：确认只读仅抓选区弹浮卡，未知时保守走原地直替；后续可基于真机反馈微调角色白/黑名单。 |
| 只读浮卡切换风格原地重译时与全局快捷键连按冲突 | 中 | 浮卡内重译直接复用 `TranslationClient` 并维护浮卡内独立的 `retranslateTask`（切风格自动取消上次重译），不触碰剪贴板，与 `TranslationCoordinator` 互不干扰。 |
| `LSUIElement = true` 下独立 `NSWindow` 首次唤出拿不到键盘焦点（导致录键/输入框无法输入） | 中 | 唤出主窗口时统一执行 `NSApp.activate(ignoringOtherApps: true)` + `window.makeKeyAndOrderFront(nil)`；关闭窗口拦截 `windowShouldClose` 仅 `orderOut(nil)` 不销毁进程。 |
| 全仓改名漏改 CI、LaunchAgent 或打包脚本导致 Release 流水线或旧用户升级断档 | 中 | Task 9 跑全局 `grep` 清查 `smart1` 残留（仅允许出现在历史归档文档与 `~/.smart1` 迁移兼容代码中），并实跑 `./scripts/bundle-app.sh` 验证 `.app` 签名与 `Info.plist`。 |

## 待决问题

无阻塞项；增量规格中的 2 条确认点（旧 `~/.smart1` 只读复制保留原目录、只读 AX 兜底规则）已按规格默认值纳入计划。
