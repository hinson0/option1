# 任务清单：Cmd+Q / Cmd+W 与自动更新

- [x] Task 1: 补齐标准主菜单 `Cmd+Q` 退出与 `Cmd+W` 隐藏主窗口
  - Acceptance: 激活态（主窗口/浮卡）按 `⌘Q` 触发 `NSApplication.terminate(_:)`；主窗口按 `⌘W` 走 `performClose:` 隐藏；`Edit` 快捷键零回归
  - Verify: `swift build` + 人工核对菜单构造
  - Files: `Sources/Option1App/MainMenuBuilder.swift`, `Sources/Option1App/Option1AppMain.swift`

- [x] Task 2: `Option1Core` 扩展 `UpdateConfig` 与 `SemanticVersion`（TDD）
  - Acceptance: 旧 JSON 解码默认开启 `autoCheckEnabled = true`；`SemanticVersion` 严格数值比较与 prerelease 排序全通过
  - Verify: `swift test --filter ConfigTests` & `swift test --filter UpdateTests`
  - Files: `Sources/Option1Core/Config.swift`, `Sources/Option1Core/SemanticVersion.swift`, `Tests/Option1CoreTests/ConfigTests.swift`, `Tests/Option1CoreTests/UpdateTests.swift`

- [x] Task 3: `Option1Core` 实现 `GitHubReleaseClient`、`ChecksumVerifier` 与 `UpdateInstallerPlan`（TDD）
  - Acceptance: 正确解析 `hinson0/option1` latest release、过滤 draft/prerelease、校验 HTTPS GitHub 白名单与 SHA-256、验证替换脚本在临时目录中支持正常替换与失败自动回滚
  - Verify: `swift test --filter UpdateTests` & `Option1Core` 纯净度检查
  - Files: `Sources/Option1Core/UpdateClient.swift`, `Sources/Option1Core/UpdateInstallerPlan.swift`, `Tests/Option1CoreTests/UpdateTests.swift`

- [x] Task 4: `Option1App` 实现 `AppUpdater` 并接入 ViewModel / 菜单栏 / 主窗口 UI
  - Acceptance: 后台静默检查不弹窗、左侧 Tab 红/蓝点轻提示、通用页「软件更新」卡片支持检查/更新日志/进度/一键替换重启/错误兜底、快捷菜单直达更新页
  - Verify: `swift build` + `./scripts/bundle-app.sh --release`
  - Files: `Sources/Option1App/AppUpdater.swift`, `Sources/Option1App/Option1ViewModel.swift`, `Sources/Option1App/Option1AppMain.swift`, `Sources/Option1App/MainWindowView.swift`, `Sources/Option1App/GeneralTabView.swift`

- [x] Task 5: 全量单测、打包验证与规格状态收口
  - Acceptance: `swift test` 全绿、`swift build` 全绿、`Option1Core` 零 AppKit/Carbon/SwiftUI 导入、`.build/option1.app` 打包通过签名与 plist 校验
  - Verify: `swift test`, `swift build`, `./scripts/bundle-app.sh --release`
  - Files: `docs/specs/SPEC-cmd-q-quit.md`, `docs/specs/SPEC-auto-update.md`, `docs/plans/todo-cmd-q-and-auto-update.md`
