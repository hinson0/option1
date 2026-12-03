# option1

> [English](./README.md) | **简体中文**

`option1`（原名 `smart1`）是一个原生 Swift 编写的 macOS 轻量菜单栏工具（空闲物理内存约 14 MB、无 Dock 图标、零第三方依赖）：把一切翻译交互收口在全局快捷键 **`⌥1` / `⌥2`** 上——在可编辑输入框直接原地替换，在网页、PDF 等只读区域选中文字按同一快捷键即刻弹出轻量译文浮卡。

## 演示视频

在微信输入中文，按默认快捷键 **⌥1**，option1 就会在同一个输入框里把中文替换成口语化英文。

https://github.com/user-attachments/assets/c1d29cc4-a13f-4ccb-970d-3be959540e43

## 核心特性

- **极简 `⌥1` / `⌥2` 统一交互（零烦人自动划词弹窗）**：
  - **可编辑输入框**：打完中文无需选中直接按 `⌥1`/`⌥2` 整框原地替换；手动选中局部时仅替换选区。
  - **只读区域（网页 / PDF / 文档）**：选中文字后同样按 `⌥1`/`⌥2`，自动识别只读上下文（绝不触发 `Cmd+A`），弹出轻量悬浮译文卡片，支持切换风格原地重译、一键复制与 `Esc` 秒关。
  - **自动中英互译（默认）**：中文/中英混输自动译为目标风格英文，选中英文自动译为自然简体中文；也可在设置中锁定为「固定译为英文」。
- **2 组可自定义全局快捷键**（独立主窗口宽胶囊点击录键 + 单槽一键 `↺` 复位，热更新即时生效，支持 `Esc` 取消）：
  - **槽位 1（默认 `⌥1`）— 口语模式**：固定走「口语化」提示词，输出地道松弛的日常聊天风格。
  - **槽位 2（默认 `⌥2`）— Persona 模式**：按当前选中的风格输出（内置 `口语化`、`书面`、`计算机`、`医疗`、`学术` 与 `自定义` 6 个角色），提示词实时自动保存并支持一键恢复默认。
- **macOS 独立 4 栏设置主窗口**：融合交通灯的左侧导航（`快捷翻译` / `提示词` / `大模型` / `通用与外观` + 左下角权限与模型状态锚点），支持深炭黑 / 浅色清雾 / 跟随系统外观实时切换。
- **无打扰与安全守护**：
  - 深曜石不抢焦药丸 HUD（支持底部居中或跟随光标，遵循系统 Reduce Motion），全程不抢输入焦点。
  - 任意退出路径（成功、报错、空输入、切窗、只读纯查看）均完整还原原有剪贴板（含文本、富文本、图片、文件）。
  - 支持目标软件内 `⌘Z` 原生一键撤回原文，请求等待期间切窗自动取消粘贴。
- **开机自启与旧版平滑迁移**：一键管理 `~/Library/LaunchAgents/com.option1.app.plist`（自动清理旧 `com.smart1.app.plist`）；首次运行自动复制迁移旧版 `~/.smart1/config.json` 至 `~/.option1/config.json`。

## 环境要求

- macOS 14+（同时支持 Apple Silicon 与 Intel）
- Swift 6.0+（仅需系统 Command Line Tools，**无需安装 Xcode.app**）
- DeepSeek API Key（或任意 OpenAI 兼容接口）

## 快速开始

### 方式一：直接下载预编译安装包（推荐）

前往 [GitHub Releases](https://github.com/hinson0/option1/releases/latest) 下载最新的 Universal 版 `.dmg` 或 `.zip`，将 `option1.app` 拖入「应用程序」；由于采用 ad-hoc 自签名，首次打开若被 macOS 拦截可执行一次：

```bash
xattr -cr /Applications/option1.app
```

### 方式二：本地源码构建

```bash
# 1. 运行全部单元测试
swift test

# 2. 编译 Release 版本、自签名并安装到 ~/Applications/option1.app
./scripts/bundle-app.sh --install

# 3. 启动菜单栏应用
open ~/Applications/option1.app
```

1. 点击顶部菜单栏 `option1` 图标打开主窗口；
2. 在 **通用与外观** 点击 **「前往授予权限」**，在系统设置 → 隐私与安全性 → 辅助功能中勾选 `option1`；
3. 切到 **大模型**，填入 DeepSeek API Key（或设置环境变量 `DEEPSEEK_API_KEY`），点 **「测试连接」** 验证；
4. 在任意输入框打字或网页选词，直接按 `⌥1` 或 `⌥2` 即可体验。

> **本地重编权限提示**：本地使用 ad-hoc 签名编译时，每次重新编译会变更二进制哈希；如重编后系统提示无权限，在系统设置的辅助功能列表里点 `-` 删除旧项，再点 `+` 重新添加 `~/Applications/option1.app` 即可。

## 配置与隐私

配置和 API Key 保存在本机 `~/.option1/config.json`（目录权限 `0700`、文件权限 `0600`），不会进入 Git 仓库；旧版 `~/.smart1/config.json` 会在首次启动时自动复制迁移且保留原文件。配置文件中 `apiKey` 留空时自动回退读取环境变量 `DEEPSEEK_API_KEY`。

## 代码结构

- `Sources/Option1Core/`：纯 `Foundation` 核心业务层（配置与旧版迁移、快捷键模型、双向 Prompt 构造、OpenAI 兼容客户端、原地/只读协调状态机、开机自启），全部由 `swift test` 单测覆盖。
- `Sources/Option1App/`：薄 macOS `AppKit`/`SwiftUI` 适配层（Carbon `RegisterEventHotKey` 全局热键、Accessibility 只读焦点判定、`CGEventSource(.privateState)` 防串键抓字粘贴、剪贴板全类型快照、不抢焦药丸 HUD、只读悬浮译文卡片与 4 栏独立主窗口）。
- `Tests/Option1CoreTests/`：Swift Testing 单元与状态机测试套件。
