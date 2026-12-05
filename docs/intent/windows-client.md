# 意图记录：Windows 并行客户端（`option1`）

> 记录通过 `/interview-me` 与杨子确认的最终需求边界与决策依据，作为后续规格与实施计划的唯一意图基准。

- **Outcome（目标产出）**：在现有 `option1` 仓库并行交付一套独立、轻量的 Windows 10/11 客户端，功能完整对齐 macOS 版（输入框原地直替、只读选区浮卡、四栏深浅色设置页、剪贴板全格式还原、开机自启、静默自动更新），默认全局快捷键 `Ctrl+1` / `Ctrl+2`（设置页可自定义）。
- **User（目标用户）**：杨子本人及家人（要求零技术门槛、双击一步安装、后续自动更新免手动下载）。
- **Why now（当前动机）**：在 Windows 电脑上延续 macOS `option1` 的高频翻译心流，并让家人也能无障碍安装与自动保持最新。
- **Success（验收标准）**：GitHub Actions 自动产出 Windows 安装包并发布到 `hinson0/option1` GitHub Releases；在真实 Windows 10/11 机子上实测双击免运行库安装、`Ctrl+1` / `Ctrl+2` 原地替换与只读浮卡稳定可用，且能通过 GitHub Releases 完成静默自动更新且用户配置零丢失。
- **Constraint（硬性约束）**：
  - 绝不动现有 macOS 纯 Swift 原生版（双端并行维护、功能统一）；
  - Windows 端必须零额外运行库、体量与常驻内存尽量轻（避免 Electron 类重壳）；
  - 默认快捷键坚持 `Ctrl+1` / `Ctrl+2`（发生宿主应用冲突时再由用户在设置页自行改键）。
- **Out of scope（明确不做）**：
  - 不把 macOS 改写为跨平台架构；
  - 不支持 Windows 7/8 与 Windows ARM64；
  - 不做跨设备云端配置同步；
  - 不上架 Microsoft Store、不购买付费代码签名证书（接受首次安装手动点击一次 SmartScreen「仍要运行」）；
  - 不死磕与 macOS 像素级 UI 一致。
