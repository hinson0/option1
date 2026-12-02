# smart1

> [English](./README.md) | **简体中文**

`smart1` 是一个原生 Swift 编写的 macOS 轻量菜单栏工具（空闲物理内存约 14 MB、无 Dock 图标、零第三方依赖）：在任意文字输入框打完中文后，**无需选中、无需切窗口、无需弹窗确认**，按下全局快捷键即可原地直接替换成英文。

## 演示视频

在微信输入中文，按默认快捷键 **⌥1**，smart1 就会在同一个输入框里把中文替换成口语化英文。

https://github.com/user-attachments/assets/c1d29cc4-a13f-4ccb-970d-3be959540e43

## 核心特性

- **无选中原地直替**：在聊天框、网页输入框、AI 对话框里打完字直接按快捷键，自动抓字、调接口并原地替换为英文。
- **2 组可自定义全局快捷键**（菜单栏面板点击录键，热更新即时生效，支持 `Esc` 取消与一键恢复默认）：
  - **槽位 1（默认 `⌥1`）— 口语模式**：固定走「口语化」提示词，输出地道松弛的美式/英式日常聊天英文（符合语境时自然保留 `no zuo no die`、`niubility` 等主流收录热词）。
  - **槽位 2（默认 `⌥2`）— Persona 模式**：按面板当前选中的风格输出（内置 `口语化`、`书面`、`计算机`、`医疗`、`学术` 与留空的 `自定义` 6 个标签）；下方常驻可拖拽调高的多行提示词编辑框，直接修改自动保存，并支持一键恢复默认。
- **选中优先防误触**：在长文档、代码编辑器或终端中手动选中局部文字时，仅翻译并替换选中部分；未选中时自动抓整框。
- **无打扰与安全守护**：
  - 无边框不抢焦浮窗 HUD，全程不抢输入焦点。
  - 任意退出路径（成功、报错、空输入、切窗、连按取消）均完整还原原有剪贴板（含文本、富文本、图片、文件）。
  - 支持目标软件内 `⌘Z` 原生一键撤回原文。
  - 请求等待期间切到其他软件时自动取消粘贴，绝不乱贴到错窗口。
- **开机自启**：面板一键开关，底层管理标准用户级 LaunchAgent（`~/Library/LaunchAgents/com.smart1.app.plist`）。

## 环境要求

- macOS 14+（同时支持 Apple Silicon 与 Intel）
- Swift 6.0+（仅需系统 Command Line Tools，**无需安装 Xcode.app**）
- DeepSeek API Key（或任意 OpenAI 兼容接口）

## 快速开始

### 方式一：直接下载预编译安装包（推荐）

前往 [GitHub Releases](https://github.com/hinson0/smart1/releases/latest) 下载最新的 Universal 版 `.dmg` 或 `.zip`，将 `smart1.app` 拖入「应用程序」；由于采用 ad-hoc 自签名，首次打开若被 macOS 拦截可执行一次：

```bash
xattr -cr /Applications/smart1.app
```

### 方式二：本地源码构建

```bash
# 1. 运行全部单元测试
swift test

# 2. 编译 Release 版本、自签名并安装到 ~/Applications/smart1.app
./scripts/bundle-app.sh --install

# 3. 启动菜单栏应用
open ~/Applications/smart1.app
```

1. 点击顶部菜单栏 `smart1` 气泡图标打开面板；
2. 点击右上角 **「授予辅助功能」**，在系统设置 → 隐私与安全性 → 辅助功能中勾选 `smart1`；
3. 展开 **「API 配置」**，填入 DeepSeek API Key（或设置环境变量 `DEEPSEEK_API_KEY`），点 **「测试连接」** 验证；
4. 在任意输入框打一句中文，不选中直接按 `⌥1` 或 `⌥2` 即可原地替换。

> **本地重编权限提示**：本地使用 ad-hoc 签名编译时，每次重新编译会变更二进制哈希；如重编后系统提示无权限，在系统设置的辅助功能列表里点 `-` 删除旧项，再点 `+` 重新添加 `~/Applications/smart1.app` 即可。

## 配置与隐私

配置和 API Key 保存在本机 `~/.smart1/config.json`（目录权限 `0700`、文件权限 `0600`），不会进入 Git 仓库；配置文件中 `apiKey` 留空时会自动回退读取环境变量 `DEEPSEEK_API_KEY`。

## 代码结构

- `Sources/Smart1Core/`：纯 `Foundation` 核心业务层（配置、快捷键模型、Prompt 构造、OpenAI 兼容客户端、协调状态机、开机自启），全部由 `swift test` 单测覆盖。
- `Sources/Smart1App/`：薄 macOS `AppKit`/`SwiftUI` 适配层（Carbon `RegisterEventHotKey` 全局热键、`CGEventSource(.privateState)` 防串键抓字粘贴、剪贴板全类型快照、不抢焦 HUD、菜单栏面板）。
- `Tests/Smart1CoreTests/`：Swift Testing 单元与状态机测试套件。
