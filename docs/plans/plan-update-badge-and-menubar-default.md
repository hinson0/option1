# Implementation Plan: 4 小时静默更新检查、绿色「新版」提醒与菜单栏默认打开主窗口

## Overview

在 macOS 与 Windows 双端同步落地三项交互与更新体验改进：
1. **自动更新检查周期缩短**：后台静默检查 GitHub Releases 的默认间隔从 24 小时调整为 **4 小时**，后台唤醒评估节拍从 1 小时缩短为 **30 分钟**，减少休眠唤醒后的感知延迟，同时远低于 GitHub 免费 API 限流门槛。
2. **两处显性绿色更新提醒**：
   - 主窗口左侧边栏「通用与外观」右侧：将原有 7px 蓝点替换为浅绿底绿字的 **「新版」小胶囊徽章**（深/浅色模式自适应）；
   - 菜单栏 / 托盘快捷菜单：「发现新版本 vX.Y.Z…」项增加醒目绿色圆点标识，点击直达「通用与外观」更新区；
   - 顶部菜单栏 `⌥1` 图标与 Windows 托盘图标本体保持干净，不添加角标。
3. **菜单栏 / 托盘左键点击默认改回「打开主窗口」**：默认值为 `openMainWindow` / `OpenMainWindow`，缺省解码同样回退为打开主窗口；老用户配置文件中已显式保存为 `showQuickMenu` 的偏好继续保留，不强制覆写。

### Out of scope
- 不在顶部菜单栏 `⌥1` 图标或 Windows 托盘图标本体上加红/绿角标；
- 不在「通用与外观」页面新增检查频率下拉框；
- 不发系统推送通知或主动弹窗打断输入。

## Dependency Graph

```text
Phase 1 (macOS 端)
  Task 1: Option1Core 4h 检查间隔 + 默认 openMainWindow + 单测
      │
      └── Task 2: Option1App 侧边栏「新版」胶囊 + 菜单栏绿点 + 30m 唤醒 + 文案

Phase 2 (Windows 端，可与 Phase 1 并行)
  Task 3: Option1.Core 4h 检查间隔 + 默认 OpenMainWindow + 单测
      │
      ├── Task 4: Option1.App 主题 StatusGreenSoftBrush + 侧边栏「新版」胶囊
      └── Task 5: Option1.App 托盘菜单绿点更新项 + 30m 唤醒 + 通用页文案
```

## Architecture Decisions

- **保持单一真实间隔常量（Core 下沉）**：`UpdateInstallerPlan.defaultCheckInterval`（macOS：`4 * 60 * 60`）与 `UpdateInstallerPlan.DefaultCheckInterval`（Windows：`TimeSpan.FromHours(4)`）继续作为双端唯一间隔来源，App 层的后台循环仅负责每 30 分钟醒来调用 `shouldPerformAutomaticCheck` / `ShouldPerformAutomaticCheck`，避免间隔硬编码散落。
- **绿色「新版」徽章复用现有语义色系**：
  - macOS 直接复用 `Option1Theme.statusGreen`（文字）+ `Option1Theme.statusGreenSoft`（浅绿背景）+ `Capsule()` 样式；
  - Windows 在 `Option1Theme.xaml` 与 `ThemeManager.cs` 补齐对应的 `StatusGreenSoftBrush`（深色 `#2432D583` / 浅色 `#1F15803D`），配合 `StatusGreenTextBrush` 渲染圆角胶囊，与 macOS 保持视觉一致。
- **快捷菜单绿色标识零额外依赖**：
  - macOS 在 `Option1AppMain.showQuickStatusMenu()` 为「发现新版本」`NSMenuItem` 动态绘制 8×8 非模板绿色圆点 `NSImage`（`isTemplate = false`），确保不被菜单模板色冲灰；
  - Windows 在 `TrayIconManager.ShowContextMenu()` 为「发现新版本」项添加 `🟢 ` 醒目前缀，保持原生 Win32 菜单零额外依赖与资源零泄漏。
- **配置默认回退不破坏老用户显式选择**：
  - macOS `UIConfig` 默认值与缺省解码回退改为 `.openMainWindow`，已显式写入 `"showQuickMenu"` 的 `~/.option1/config.json` 照常读取为 `.showQuickMenu`；
  - Windows `UiConfig` 默认值与 `TrayClickAction` 缺省回退改为 `TrayClickAction.OpenMainWindow`，已显式写入 `"showQuickMenu"` 的 `%AppData%\option1\config.json` 同样保持原值。

## Task List

### Phase 1: macOS 端
- [ ] Task 1: macOS Core — 4 小时自动检查间隔与菜单栏左键默认 `openMainWindow`（含单测）
- [ ] Task 2: macOS App — 侧边栏绿色「新版」胶囊、菜单栏下拉绿点、30 分钟唤醒节拍与文案同步

### Checkpoint: macOS 端验收
- [ ] `swift test` 全量通过，`swift build` 零报错

### Phase 2: Windows 端
- [ ] Task 3: Windows Core — 4 小时自动检查间隔与托盘左键默认 `OpenMainWindow`（含单测）
- [ ] Task 4: Windows App — 补齐浅绿主题画刷并将侧边栏蓝点升级为绿色「新版」胶囊
- [ ] Task 5: Windows App — 托盘菜单绿色更新标识、30 分钟唤醒节拍与通用页文案同步

### Checkpoint: Windows 端与全量验收
- [ ] `dotnet test windows/tests/Option1.Core.Tests/Option1.Core.Tests.csproj` 全量通过
- [ ] `dotnet build windows/src/Option1.App/Option1.App.csproj -p:EnableWindowsTargeting=true` 零报错通过

## Risks and Mitigations

| Risk | Impact | Mitigation |
|------|--------|------------|
| 老用户的配置文件已显式写入 `"menuBarClickAction": "showQuickMenu"`，升级后点击菜单栏仍弹菜单可能误以为没生效 | Low | 遵循不覆写用户显式偏好的原则；在交付说明中提示老用户如曾保存过该项可在设置中一键切回，新装与未配置项自动默认打开主窗口 |
| 缩短到 4 小时检查频率是否触发 GitHub API 未认证限流（60 次/小时/IP） | Low | 单机每 4 小时仅发 1 次 `/releases/latest` 请求（仅占限额 1/240），且 `lastCheckDate` 持久化跨重启生效 |
| macOS `NSMenuItem.image` 若误设为 `isTemplate = true` 会被系统染成黑白灰，失去绿色提示效果 | Low | 显式设置 `image.isTemplate = false` 并使用与当前深/浅色匹配的绿色绘制 |

## Open Questions

无（所有频率、样式与默认行为细节均已确认）。
