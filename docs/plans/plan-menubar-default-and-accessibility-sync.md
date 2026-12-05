# Implementation Plan: 菜单栏默认轻量快捷菜单与辅助功能权限实时同步

Source spec: [docs/specs/SPEC-menubar-default-and-accessibility-sync.md](../specs/SPEC-menubar-default-and-accessibility-sync.md)

## Overview

本次增量改动分两块落地：
1. 将 `Option1Core` 中 `UIConfig.menuBarClickAction` 的默认值与缺省解码回退值调整为 `.showQuickMenu`（轻量快捷菜单），同时保护已有老配置文件不覆写；
2. 拆出可单测的辅助功能同步状态策略（`Option1Core`），并在 `Option1App` 中接入 `AccessibilityPermissionMonitor`（应用激活/窗口聚焦 + `com.apple.accessibility.api` 分布式通知 + 按需 0.5s 受控轮询）以及理顺点击「前往授予权限」的首次/后续行为，实现免重启实时变绿且后台零空转。

## Dependency Graph

```text
Task 1: Config.swift 默认值改造 + ConfigTests（独立切片）

Task 2: AccessibilitySyncPolicy 纯状态机 + 单测（Option1Core 基础）
    │
    └── Task 3: AccessibilityPermissionMonitor + ViewModel + MainWindowController 接线（Option1App）
            │
            └── Task 4: 全量构建、打包核对与规格状态收口（依赖 Task 1 & Task 3）
```

> 注：Task 1 与 Task 2 相互独立，可按序快速推进或并行；Task 3 依赖 Task 2；Task 4 汇总验证全部改动。

## Architecture Decisions

- **纯状态机下沉到 `Option1Core`（零 AppKit 依赖）**：将「点击动作决策（首次注册+跳设置 / 后续直达设置 / 已授权直接刷绿）」与「是否允许轮询的生命周期判断（窗口可见或 60s 观察期内且未授权）」抽象为纯值类型 `AccessibilitySyncPolicy`，用 `swift test` 100% 确定性覆盖边界，避免 AppKit 层散落易错布尔旗标。
- **高频轮询与盘面状态分离**：`Option1ViewModel` 拆出仅调用 `AXIsProcessTrusted()` 的轻量方法 `refreshAccessibilityStatus()`，供分布式通知和 0.5s 轮询调用；窗口显示与切回前台时才调用完整 `refreshSystemState()`（顺带检查 `LaunchAgent` plist），避免高频扫盘。
- **三路协同 + 零后台常驻定时器**：分布式通知负责即时响应（加 150ms 防抖避开 TCC 落盘竞态），`didBecomeActive` / `windowDidBecomeKey` 负责切回兜底，0.5s 轮询仅在未授权且可见/观察窗口内运行，一旦授权成功或窗口隐藏超时即立刻停止。

## Task List

### Phase 1: Core Defaults & Pure Sync Policy
- [ ] Task 1: 调整 `UIConfig.menuBarClickAction` 默认值为轻量快捷菜单并补齐单测
- [ ] Task 2: 在 `Option1Core` 实现 `AccessibilitySyncPolicy` 状态机与单元测试

### Checkpoint: Core & Policy Ready
- [ ] `swift test` 全部通过（含 `ConfigTests` 与 `AccessibilitySyncPolicyTests`）
- [ ] `Option1Core` 保持零 `AppKit` / `Carbon` / `SwiftUI` 导入

### Phase 2: App Runtime Sync & Click Flow
- [ ] Task 3: 在 `Option1App` 实现 `AccessibilityPermissionMonitor` 并接入 `Option1ViewModel` / `MainWindowController` / `Option1AppMain`

### Checkpoint: Runtime Build & Manual Ready
- [ ] `swift build` 零报错、零新增并发警告
- [ ] `swift test` 全绿

### Phase 3: Verification & Spec Closure
- [ ] Task 4: 全量测试、打包验真与文档状态收口

### Checkpoint: Complete
- [ ] 满足 [SPEC-menubar-default-and-accessibility-sync.md](../specs/SPEC-menubar-default-and-accessibility-sync.md) 全部验收标准
- [ ] 规格状态更新为 `implemented`，变更已同步折回基础规格

## Risks and Mitigations

| Risk | Impact | Mitigation |
|------|--------|------------|
| macOS 发送 `com.apple.accessibility.api` 通知瞬间 TCC 数据库尚未刷出新值，`AXIsProcessTrusted()` 读到旧值 | Med | 收到分布式通知后延迟 `150ms` 再复查，且未授权时叠加 `0.5s` 受控轮询兜底 |
| 窗口已隐藏或已授权时忘记停掉轮询任务导致后台空转 | Med | 轮询开关统一由 `AccessibilitySyncPolicy.shouldPoll(now:)` 驱动；每次状态/窗口可见性变更统一重算并 `cancel()` 无需运行的任务 |
| ad-hoc 签名覆盖升级后旧开关失效导致系统侧不放行 | Low | 属 macOS TCC 硬边界，规格已透明说明；一旦用户在系统设置删旧重加生效，实时监测同样秒绿 |
| `Option1App` 退出或对象释放时通知观察者泄漏 | Low | 在 `AccessibilityPermissionMonitor.stop()` 与 `deinit` 中显式注销通知中心观察者并取消所有 `Task` |

## Open Questions

无（所有需求与首次点击行为细节已在规格审核阶段确认完毕）。
