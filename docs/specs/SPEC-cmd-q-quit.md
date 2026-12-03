# Spec Delta: 支持 `Cmd+Q` 退出应用与 `Cmd+W` 隐藏主窗口

Status: implemented  
Base Spec: [docs/specs/SPEC.md](./SPEC.md)（V1） / [docs/specs/SPEC-option1-redesign.md](./SPEC-option1-redesign.md)（V2）

## 目标（Objective）

补齐 `option1` 的标准 macOS 应用主菜单，解决当前前台激活态按 `⌘Q` 无法退出的问题，并顺手支持 `⌘W` 隐藏主窗口：让用户在激活 `option1` 时可以按 macOS 原生肌肉记忆直接 `⌘Q` 干净退出或 `⌘W` 隐藏窗口，退出过程完整走 `applicationWillTerminate` 反注册全局热键。

## 已确认决策（Confirmed Decisions）

1. **全激活态 `⌘Q` 直接退出**：只要 `option1` 处于前台激活态（无论焦点在设置主窗口还是只读译文浮卡），按 `⌘Q` 一律调用 `NSApplication.terminate(_:)` 直接退出，不弹二次确认框。
2. **一并补齐 `⌘W` 隐藏主窗口**：主窗口聚焦时按 `⌘W` 触发 `NSWindow.performClose(_:)`，走既有 `MainWindowController.windowShouldClose(_:)` 逻辑隐藏到后台常驻（退出录键态、隐藏明文 API Key、不退出进程）。
3. **非全局抢占**：`option1` 保持 `LSUIElement = true`（`.accessory`，无 Dock 图标）。当焦点在其他软件时，`⌘Q` / `⌘W` 归对应软件处理，绝不误操作 `option1`。

## 现有行为（Current Behavior）

- `Sources/Option1App/Option1AppMain.swift`（第 44 行、第 197–215 行）：`applicationDidFinishLaunching` 仅调用 `installStandardEditMenu()`，给 `NSApp.mainMenu` 塞了唯一一个 `Edit` 子菜单（`⌘Z` / `⇧⌘Z` / `⌘X` / `⌘C` / `⌘V` / `⌘A`），**缺失应用主菜单（第 0 项）及 `⌘Q`、`⌘W` 菜单项**。
- `Sources/Option1App/Option1AppMain.swift`（第 149–155 行）：`showQuickStatusMenu()` 虽然声明了 `keyEquivalent: "q"` 的「退出 option1」项，但菜单弹完即置 `nil`，不参与主窗口或浮卡的键盘事件分发。

## 新行为（New Behavior）

将 `Option1AppMain.swift` 中的 `installStandardEditMenu()` 升级为完整的标准主菜单装配（如 `MainMenuBuilder.installMainMenu()`）：

1. **应用菜单（App Menu，`NSApp.mainMenu` 第 0 项）**：
   - `退出 option1`：`keyEquivalent: "q"`（`.command`），action 为 `#selector(NSApplication.terminate(_:))`。
2. **文件/窗口关闭支持**：
   - `关闭窗口`：`keyEquivalent: "w"`（`.command`），action 为 `#selector(NSWindow.performClose(_:))`（对设置主窗口直接触发 `windowShouldClose` 隐藏不退出）。
3. **编辑菜单（Edit Menu，完整保留既有行为）**：
   - 保持 `Undo (⌘Z)`、`Redo (⇧⌘Z)`、`Cut (⌘X)`、`Copy (⌘C)`、`Paste (⌘V)`、`Select All (⌘A)` 零回归。
4. **快捷键录制态保护**：
   - 录键期间由 `Option1ViewModel.beginRecording` 的本地 `.keyDown` 监听器优先截获并返回 `nil`，确保录键时按 `⌘Q` / `⌘W` 不会被误退出或关闭窗口。

## 验收标准（Success Criteria）

1. `swift test` 与 `swift build` 零报错全绿，`./scripts/bundle-app.sh` 正常打包。
2. 设置主窗口或只读译文浮卡处于激活态时，按 `⌘Q` 立即退出 `option1` 进程，菜单栏图标消失，`applicationWillTerminate` 被触发且全局热键干净反注册。
3. 设置主窗口聚焦时，按 `⌘W` 隐藏主窗口且保持后台常驻，同时结束录键态并收起明文 API Key。
4. 焦点在其他应用时按 `⌘Q` / `⌘W`，不会误操作后台常驻的 `option1`。
5. **回归保护**：
   - 仍保持 `LSUIElement = true`（无 Dock 图标，点主窗口红灯仅隐藏不退出）。
   - 主窗口内输入框的 `⌘Z` / `⇧⌘Z` / `⌘X` / `⌘C` / `⌘V` / `⌘A` 全部正常。
   - 菜单栏快捷菜单与「通用与外观」页的「退出 option1」入口仍正常工作。
   - 快捷键录制态按 `⌘Q` / `⌘W` 不会触发退出或隐藏窗口。

## 边界约束（Boundaries）

继承 [SPEC.md](./SPEC.md) 与 [SPEC-option1-redesign.md](./SPEC-option1-redesign.md) 全部约束，增量补充：

- **始终遵守（Always）**：
  - 退出必须走标准 `NSApplication.terminate(_:)`（禁止 `exit(0)` 硬杀），确保 `applicationWillTerminate` 清理全局热键。
  - `Option1Core` 保持零 `AppKit` 依赖。
- **严禁做（Never）**：
  - 将 `activationPolicy` 改为 `.regular`；
  - 注册全局 `⌘Q` / `⌘W` 热键。

## 暂不纳入（Out of Scope / Deferred）

- **退出前二次确认弹窗**：无未保存文档，直接退出即可。
- **重构为 SwiftUI `App` / `MenuBarExtra` 生命周期**：沿用稳定的 `NSApplicationDelegate` + `NSApp.mainMenu`。

## 待确认问题（Open Questions）

全部已闭环（用户已确认：激活态一律 `⌘Q` 退出 + 顺手补齐 `⌘W` 隐藏主窗口）。
