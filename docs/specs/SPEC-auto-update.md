# Spec Delta: 基于 GitHub Releases 的无打扰自动更新

Status: implemented  
Base Spec: [docs/specs/SPEC.md](./SPEC.md)（V1） / [docs/specs/SPEC-option1-redesign.md](./SPEC-option1-redesign.md)（V2）

## 目标（Objective）

为 `option1` 增加面向公开外部用户与自用的**无打扰应用内自动更新**能力：后台静默检测 `hinson0/option1` GitHub Releases 正式版，在主窗口和菜单栏以极轻提示告知有新版本；用户点进去查看更新说明并点击「立即更新并重启」后，自动下载 Universal `.zip`、核对 `SHA256SUMS.txt`、原子替换当前 `.app` 并拉起新版本。

## 已确认意图与假设（Confirmed Intent & Assumptions）

1. **分发源固定复用现有 GitHub Releases**：查询 `https://api.github.com/repos/hinson0/option1/releases/latest`（仅正式版，忽略 `draft` 与 `prerelease`），直接消费 `.github/workflows/release.yml` 已生成的 `option1-v<version>-macos-universal.zip` 与 `SHA256SUMS.txt`，**无需改造 CI 流水线**。
2. **零第三方依赖，纯 Swift/Apple 原生框架**：不引入 Sparkle、不维护 `appcast.xml` 或 EdDSA 密钥；继续保持本机无 Xcode CLT 直编和 `Option1Core` 零 AppKit 依赖（SHA-256 校验使用 macOS 14+ 原生 `CryptoKit`）。
3. **绝不弹窗打断输入流**：后台检测出新版本时不弹更新窗口、不发系统通知、不静默后台偷偷重启；仅在主窗口左侧「通用与外观」Tab、通用页「软件更新」卡片和菜单栏快捷菜单中轻提示。
4. **安全替换与失败兜底**：所有下载、校验、解压均在独立临时目录完成；任何校验失败、网络异常、只读卷（如直接从 DMG 运行）、非 `.app` 裸二进制开发态或目标目录无写权限时，**绝不触碰原 `.app`**，清晰提示原因并提供「打开 GitHub 发布页」兜底按钮。
5. **接受 ad-hoc 签名重启后的权限现实**：当前版本为 ad-hoc 签名，替换 `.app` 重启后 macOS 可能会要求重开一次辅助功能权限；既有启动逻辑在检测到未授权时会自动弹出主窗口引导，无需额外造轮子。
6. **默认自动检查频率**：开启「自动检查更新」（默认 `true`）时，启动后延迟数秒静默查一次，之后每隔 24 小时检查一次；随时支持在「通用与外观」页点击「检查更新」立即手动查询。

## 现有行为（Current Behavior）

- `.github/workflows/release.yml` 已在打 `v*` tag 时构建并发布 `option1-vX.Y.Z-macos-universal.zip`、`option1-vX.Y.Z-macos-universal.dmg` 和 `SHA256SUMS.txt` 至 `hinson0/option1` GitHub Releases。
- `scripts/bundle-app.sh` 已将 `CFBundleShortVersionString`（如 `2.0.0`）和 `CFBundleVersion` 写入 `option1.app/Contents/Info.plist`。
- 应用端完全没有版本显示、更新检查、下载校验或自替换逻辑；用户只能手动打开 GitHub Releases 网页下载并拖入 `/Applications`。

## 新行为与技术设计（New Behavior & Technical Design）

### 1. 纯核心层 `Option1Core`（零 AppKit/Carbon/SwiftUI 依赖，100% 可单测）

1. **语义化版本模型（`Option1Core/SemanticVersion.swift`）**：
   - 解析 `2.0.0`、`v2.1.0`、`2.1` 等常见版本字符串（剥离前缀 `v`/`V`，忽略构建元数据 `+...`，识别预发布后缀 `-...`）。
   - 严格按数值段比较（`2.10.0 > 2.2.0`、`2.0.1 > 2.0.0`、`2.0.0 > 2.0.0-beta.1`），实现 `Comparable`、`Equatable`、`Sendable`。
2. **更新配置扩展（`Option1Core/Config.swift`）**：
   - 新增 `UpdateConfig: Codable, Equatable, Sendable`：
     - `autoCheckEnabled: Bool`（默认 `true`）
     - `lastCheckDate: Date?`（默认 `nil`，用于 24 小时周期节流，持久化在 `~/.option1/config.json`）
   - `AppConfig` 增加 `update: UpdateConfig = .default`，解码缺省字段时自动回退 `.default`，完全兼容既有配置文件。
3. **GitHub Release 客户端与校验（`Option1Core/UpdateClient.swift`）**：
   - 定义共享模型：`ReleaseAsset`、`AppReleaseInfo`（版本号、tag、发布页 `htmlURL`、更新说明 `releaseNotes`、`.zip` 资产下载 URL 与文件名、`SHA256SUMS.txt` 下载 URL、发布时间）、`UpdateCheckResult`（`.upToDate(currentVersion)` / `.updateAvailable(AppReleaseInfo)`）、`UpdateError`（含简洁中文错误提示）。
   - 复用既有 `HTTPTransport` 协议实现 `GitHubReleaseClient`：
     - 请求 `GET https://api.github.com/repos/hinson0/option1/releases/latest`（带 `Accept: application/vnd.github+json` 与 `User-Agent: option1/<version>` 请求头，超时 `15s`）；
     - 拒绝 `draft == true` 或 `prerelease == true` 的响应；
     - 资产匹配规则：优先匹配 `option1-v*-macos-universal.zip`（次选任意 `.zip`），并定位 `SHA256SUMS.txt`；
     - 下载地址白名单校验：仅允许 `https` 且主机属于 `github.com`、`*.githubusercontent.com`；
     - 仅当 `remoteVersion > currentVersion` 时返回 `.updateAvailable`。
   - 提供纯函数 `ChecksumVerifier`：
     - 解析 `shasum -a 256` 标准格式（`<64-hex>  <filename>` 或单空格分隔），提取目标 `.zip` 对应的期望哈希；
     - 使用原生 `CryptoKit.SHA256` 流式/分块计算本地文件摘要并做大小写不敏感比对。
4. **安装资格与脚本生成（`Option1Core/UpdateInstallerPlan.swift`）**：
   - 纯函数判断当前运行包是否具备原地自更新条件：
     - 必须是 `.app` bundle 路径（非 `.build/debug/option1` 裸二进制）；
     - 不在只读挂载卷（目标 `.app` 及其父目录可写）；
   - 生成独立脱离进程替换脚本参数化模板（全部路径通过 `$1`–`$5` 位置参数传入，禁止拼接插值防注入）。

### 2. macOS 适配与 UI 层 `Option1App`

1. **更新管理器（`Option1App/AppUpdater.swift`）**：
   - 状态机：`UpdateStatus`（`.idle`、`.checking`、`.upToDate(checkedAt: Date)`、`.available(AppReleaseInfo)`、`.downloading(AppReleaseInfo, progress: Double?)`、`.verifying(AppReleaseInfo)`、`.installing(AppReleaseInfo)`、`.failed(message: String, releaseURL: URL)`）。
   - **后台静默调度**：
     - 若 `config.update.autoCheckEnabled == true`：应用启动后延迟 `5s` 检查（若距离 `lastCheckDate` 不足 24 小时则跳过自动检查，避免频繁打 GitHub API 触发匿名限流）；随后启动周期定时器（每 24 小时复查一次）。
     - 后台静默检查若因断网/限流失败，**不向用户报错打扰**，保持静默待下次检查；用户主动点击「检查更新」失败时，在「通用与外观」页内联展示清晰报错与「打开 GitHub 发布页」按钮。
   - **下载、校验、解压与原子替换重启**：
     1. 预检当前 `Bundle.main.bundleURL` 是否为可写 `.app`（不可写时直接进 `.failed` 并引导打开 GitHub 发布页）；
     2. 在独立临时目录 `NSTemporaryDirectory()/option1-update-<uuid>/` 下载 `.zip`（通过 `URLSession` 带下载进度回调）并拉取 `SHA256SUMS.txt`；
     3. 用 `ChecksumVerifier` 核对 `.zip` 的 SHA-256（缺失 `SHA256SUMS.txt`、缺少条目或哈希不符一律终止并清理临时目录）；
     4. 调用 `/usr/bin/ditto -xk <zip> <extractDir>` 解压，校验 `<extractDir>/option1.app` 存在、`Info.plist` 中 `CFBundleIdentifier == "com.option1.app"` 且可执行文件 `Contents/MacOS/option1` 存在；
     5. 对临时目录里的 `option1.app` 执行 `/usr/bin/xattr -cr` 清除隔离属性；
     6. 启动脱离进程组（`setsid`/后台子进程）的 `/bin/sh` 替换脚本（参数化传入 `oldPID`、`targetAppPath`、`stagedAppPath`、`backupAppPath`、`tempWorkDir`）：
        - 当前 `option1` 调 `NSApplication.shared.terminate(nil)` 正常退出（反注册热键）；
        - 脚本轮询等待 `oldPID` 退出（最多 10 秒）；
        - `mv "$TARGET" "$BACKUP"` → `mv "$STAGED" "$TARGET"`；若第二步失败则自动 `mv "$BACKUP" "$TARGET"` 回滚；
        - 成功后删除 `$BACKUP` 与 `$WORK_DIR`，执行 `open "$TARGET"` 拉起新版 `option1.app`。
2. **无打扰 UI 接入**：
   - **主窗口左侧导航（`MainWindowView.swift`）**：存在可用新版本时，在「通用与外观」Tab 右侧显示一枚克制的蓝色更新圆点提示（`Option1Theme.accentText`）。
   - **「通用与外观」页（`GeneralTabView.swift`）**：新增「软件更新」卡片（位于「外观与浮窗」与底部「退出」卡片之间）：
     - 展示当前版本（如 `当前版本 v2.0.0`，来自 `CFBundleShortVersionString`）+ 「自动检查更新」开关 + 「检查更新」按钮；
     - 当发现新版本 `vX.Y.Z` 时，卡片内展开更新摘要（支持简洁滚动查看 Release Notes）、「立即更新并重启」主按钮与「GitHub 发布页」次按钮；
     - 下载/校验/安装阶段内联展示进度条与阶段文案（下载中 / 校验 SHA-256 / 准备重启…），禁用重复点击；
     - 失败态内联展示原因 + 「重试」 + 「打开 GitHub 发布页」。
   - **菜单栏快捷菜单（`Option1AppMain.swift`）**：存在可用新版本时，在「打开 option1 设置…」下方增加「发现新版本 vX.Y.Z…」，点击直接打开主窗口并切换到「通用与外观」页。

## 命令与目录变更（Commands & Structure Delta）

沿用现有命令（无新工具链要求）：
```bash
swift test
swift build
./scripts/bundle-app.sh --release --version 2.0.0
```

新增/变更文件范围：
- `Sources/Option1Core/SemanticVersion.swift`（新增）
- `Sources/Option1Core/UpdateClient.swift`（新增）
- `Sources/Option1Core/UpdateInstallerPlan.swift`（新增）
- `Sources/Option1Core/Config.swift`（扩展 `UpdateConfig`）
- `Sources/Option1App/AppUpdater.swift`（新增）
- `Sources/Option1App/Option1ViewModel.swift`（桥接更新状态与动作）
- `Sources/Option1App/Option1AppMain.swift`（挂载更新调度器 + 快捷菜单新版本入口）
- `Sources/Option1App/MainWindowView.swift`（左侧「通用与外观」Tab 轻提示圆点）
- `Sources/Option1App/GeneralTabView.swift`（「软件更新」卡片 + 版本显示）
- `Tests/Option1CoreTests/UpdateTests.swift`（新增）及 `ConfigTests.swift` 增补测试

## 测试策略（Testing Strategy）

- **纯单元测试（`Tests/Option1CoreTests/UpdateTests.swift` + `ConfigTests.swift`，`swift test`）**：
  1. `SemanticVersion`：`v` 前缀解析、2/3 段版本号、`2.10.0 > 2.2.0` 数值比较、prerelease 排序、非法版本号拒绝；
  2. `UpdateConfig`：默认值 `autoCheckEnabled = true`、旧 JSON 无 `update` 字段向后兼容解码、`lastCheckDate` 持久化；
  3. `GitHubReleaseClient`（Mock `HTTPTransport`）：
     - 正常发现更高版本并准确匹配 Universal `.zip` 与 `SHA256SUMS.txt`；
     - 当前版本已最新或高于远端时返回 `.upToDate`；
     - 忽略 `draft` / `prerelease`；
     - 拒绝非 HTTPS 或非 GitHub 域名的资产 URL；
     - 处理 403 限流 / 404 / 500 / 畸形 JSON / 缺失 `.zip` 或 `SHA256SUMS.txt` 报错映射；
  4. `ChecksumVerifier`：解析双空格/单空格 `SHA256SUMS.txt`、真实临时文件 SHA-256 校验通过、篡改字节后校验失败、缺失目标文件名失败；
  5. `UpdateInstallerPlan`：裸二进制路径拒绝、不可写目录拒绝、有效可写 `.app` 路径通过、替换脚本在临时目录中对伪造 `.app` 执行真实替换与失败回滚验证。
- **macOS 真机验收清单**：
  - 将本地打包版本设为 `1.9.9`（`./scripts/bundle-app.sh --release --version 1.9.9`）放到可写测试目录启动，验证无弹窗打断下自动检测到 GitHub `releases/latest` 新版；
  - 验证菜单栏快捷菜单与主窗口「通用与外观」Tab 轻提示出现；
  - 点击「立即更新并重启」，验证下载进度、SHA-256 校验、自动退出旧进程、替换 `.app` 并拉起新版本，重启后版本号变为远端最新版且原 `~/.option1/config.json` 配置完好；
  - 验证断网或从只读目录运行点击更新时原 `.app` 完好且可点「打开 GitHub 发布页」兜底。

## 边界约束（Boundaries）

继承 [SPEC.md](./SPEC.md) 与 [SPEC-option1-redesign.md](./SPEC-option1-redesign.md) 全部约束，增量补充：

- **始终遵守（Always）**：
  - `Option1Core` 严禁引入 `AppKit` / `Carbon` / `SwiftUI`（CI 规则 `! grep -rnE "import (AppKit|Carbon|SwiftUI)" Sources/Option1Core/` 必须通过）；
  - 安装替换前必须同时通过 `SHA256SUMS.txt` 校验和解包后 `CFBundleIdentifier == "com.option1.app"` 校验；
  - 替换脚本必须使用位置参数传递路径，禁止任何 shell 字符串插值，并在移动失败时自动回滚原 `.app`；
  - 每次阶段收尾必须跑通 `swift test` 与 `swift build`。
- **先问再改（Ask first）**：
  - 引入任何第三方 SwiftPM 依赖（如 Sparkle）；
  - 修改 `.github/workflows/release.yml` 产物命名规则或新增发布文件；
  - 更改目标 GitHub 仓库（当前为 `hinson0/option1`）。
- **严禁做（Never）**：
  - 后台静默自动重启应用（必须由用户显式点击「立即更新并重启」）；
  - 查到新版本时弹出模态弹窗或抢占输入焦点的窗口；
  - 在未通过 SHA-256 校验或未确认原 `.app` 可安全备份前覆盖现有应用。

## 验收标准（Success Criteria）

1. `swift test`、`swift build` 与 `Option1Core` 纯净度检查全绿，`./scripts/bundle-app.sh` 正常打包。
2. 开启「自动检查更新」时，应用后台静默检测 `hinson0/option1` 最新正式 Release，全程绝不弹窗打断输入流，且遵循 24 小时节流避免频繁请求。
3. 检测到更高正式版本时，主窗口侧边栏「通用与外观」Tab 显示轻提示圆点、通用页「软件更新」卡片展示版本号与更新说明、菜单栏快捷菜单出现新版本入口。
4. 用户点击「立即更新并重启」后，完成 Universal `.zip` 下载、`SHA256SUMS.txt` 校验、`ditto` 解压与 Bundle ID 校验、原子替换当前 `.app` 并自动重启为新版本，且 `~/.option1/config.json` 配置零丢失。
5. 当发生断网、GitHub 限流、哈希校验失败、只读目录或开发态裸跑时，原 `.app` 保持原样不损坏，UI 清晰展示错误原因并提供「打开 GitHub 发布页」兜底入口。
6. 后台静默自动检查遇到网络失败时保持静默不骚扰；手动点击「检查更新」时提供明确状态反馈。

## 暂不纳入（Out of Scope / Deferred）

- **引入 Sparkle 框架 / `appcast.xml` / EdDSA 签名**；
- **Apple Developer ID 签名与 Notarization 公证流程**（后续若购入付费开发者账号再单开 Spec 集成）；
- **国内自定义加速镜像源 / 可配置第三方下载代理**；
- **增量差量更新包（bsdiff/delta）**；
- **prerelease / beta 更新通道与“跳过此版本”精细屏蔽列表**；
- **弹系统通知（UNUserNotificationCenter）或启动强制升级拦截**。

## 待确认问题（Open Questions）

无阻塞项（仓库已于 GitHub 正式改名为 `hinson0/option1`，更新源直接指向 `hinson0/option1`）。
