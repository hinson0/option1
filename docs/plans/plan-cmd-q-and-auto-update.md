# 实施计划：标准应用主菜单（Cmd+Q / Cmd+W）与无打扰自动更新

对应规格：
- [docs/specs/SPEC-cmd-q-quit.md](../specs/SPEC-cmd-q-quit.md)
- [docs/specs/SPEC-auto-update.md](../specs/SPEC-auto-update.md)

## 分阶段执行顺序

### 阶段 1：标准应用主菜单（`Cmd+Q` / `Cmd+W`）
- 新增 `Sources/Option1App/MainMenuBuilder.swift`，统一装配 `NSApp.mainMenu`：
  - App 菜单（第 0 项）：`退出 option1 (⌘Q)` → `NSApplication.terminate(_:)`；
  - File 菜单：`关闭窗口 (⌘W)` → `NSWindow.performClose(_:)`；
  - Edit 菜单：完整保留 `⌘Z` / `⇧⌘Z` / `⌘X` / `⌘C` / `⌘V` / `⌘A`。
- `Option1AppMain.swift` 切换为调用 `MainMenuBuilder.installMainMenu()`。
- 验证：`swift build`。

### 阶段 2：`Option1Core` 纯核心更新能力（TDD 先测后写）
- 扩展 `Config.swift` 增加 `UpdateConfig`（`autoCheckEnabled = true`、`lastCheckDate: Date?`），保持旧 JSON 向后兼容。
- 新增 `SemanticVersion.swift`（严格语义化版本解析与比较）。
- 新增 `UpdateClient.swift`（GitHub Releases API 解析、仅正式版、资产与白名单域名校验、`CryptoKit` `SHA256SUMS.txt` 解析与本地文件校验）。
- 新增 `UpdateInstallerPlan.swift`（`.app` 原地替换资格校验 + 参数化脱离进程原子替换/回滚脚本模板）。
- 先写 `Tests/Option1CoreTests/UpdateTests.swift` 及增补 `ConfigTests.swift`，红绿验证全通过且确认 `Option1Core` 零 AppKit/Carbon/SwiftUI 导入。

### 阶段 3：`Option1App` 更新调度与无打扰 UI 集成
- 新增 `Sources/Option1App/AppUpdater.swift`：
  - 后台静默启动延迟检查 + 24 小时节流 + 周期调度；
  - 带进度 `.zip` 下载、`SHA256SUMS.txt` 校验、`ditto -xk` 解压、校验 `CFBundleIdentifier == "com.option1.app"`、`xattr -cr` 清理隔离属性、脱离进程安全替换并重启；
  - 异常/只读/裸跑兜底不触碰原 `.app`。
- `Option1ViewModel.swift` 桥接当前版本、`updateStatus`、自动检查开关、手动检查、立即更新、打开 GitHub 发布页动作。
- `Option1AppMain.swift` 启动更新调度器，并在菜单栏快捷菜单有新版时加入「发现新版本 vX.Y.Z…」直达「通用与外观」页。
- `MainWindowView.swift` 在左侧「通用与外观」Tab 右侧增加克制蓝色新版本圆点。
- `GeneralTabView.swift` 增加「软件更新」卡片（版本号、自动检查开关、检查更新按钮、更新日志预览、下载校验进度、立即更新与打开 GitHub 发布页兜底）。

### 阶段 4：全量验证与文档同步
- 运行 `swift test`、`swift build`、`Option1Core` 纯净度检查、`./scripts/bundle-app.sh --release`。
- 将两份 Delta Spec 状态更新为 `implemented` 并同步 `todo` 清单。
