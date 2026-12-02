# smart1

> **English** | [中文说明](#中文说明)

A lightweight, native macOS menu-bar utility (~14 MB RAM, zero Dock icon, zero third-party dependencies) that translates whatever you just typed into English **in-place** via global hotkeys — without switching windows, copy-pasting, or popup interruptions.

## Demo

Type in Chinese in WeChat and press **⌥1** (the default shortcut). smart1 replaces the text with conversational English in the same input box.

https://github.com/user-attachments/assets/c1d29cc4-a13f-4ccb-970d-3be959540e43

## Features

- **No-Selection In-Place Translation**: Type Chinese (or mixed Chinese/English) in any input box and press a hotkey — `smart1` grabs the text, calls an OpenAI-compatible API (DeepSeek by default), and replaces it right where your cursor is.
- **2 Rebindable Global Hotkeys** (click-to-record in the menu-bar popover, hot-reloaded without restart):
  - **Slot 1 (default `⌥1`) — Colloquial Mode**: Translates using the editable **口语化 (Colloquial)** prompt for lively, natural US/UK everyday spoken English (including mainstream recognized expressions like `no zuo no die` and `niubility` when fitting).
  - **Slot 2 (default `⌥2`) — Persona Mode**: Translates using whichever Persona is active in the popover (`口语化` / `书面` / `计算机` / `医疗` / `学术` / `自定义`), with a resizable multi-line prompt editor that auto-saves your tweaks.
- **Selection-First Safety Guard**: If you manually select text (e.g., inside a long document, code editor, or terminal), `smart1` replaces **only** the selection; when nothing is selected, it captures the whole input box.
- **Non-Intrusive & Safe**:
  - Borderless, non-activating floating HUD pill — never steals keyboard focus.
  - Preserves and restores your pre-existing clipboard contents (plain text, rich text, images, files) on every exit path.
  - Native `⌘Z` undo restores your original text in standard macOS apps.
  - Aborts pasting automatically if you switch to another app while a request is in-flight.
- **Launch at Login**: One-click toggle in the popover backed by a standard macOS user LaunchAgent (`~/Library/LaunchAgents/com.smart1.app.plist`).

## Requirements

- macOS 14+ (Apple Silicon or Intel)
- Swift 6.0+ toolchain (Command Line Tools is enough — **no Xcode.app required**)
- DeepSeek API key (or any OpenAI-compatible API endpoint/key)

## Quick Start

### Option A: Download Prebuilt App (Recommended)

Download the latest universal macOS `.dmg` or `.zip` from [GitHub Releases](https://github.com/hinson0/smart1/releases/latest), drag `smart1.app` into `/Applications`, and if macOS Gatekeeper blocks first launch (ad-hoc signed), run:

```bash
xattr -cr /Applications/smart1.app
```

### Option B: Build from Source

```bash
# 1. Run unit tests (Swift Testing)
swift test

# 2. Build Release, ad-hoc sign, and install to ~/Applications/smart1.app
./scripts/bundle-app.sh --install

# 3. Launch smart1 (runs in the macOS menu bar)
open ~/Applications/smart1.app
```

1. Click the `smart1` menu-bar icon.
2. Click **授予辅助功能** (Grant Accessibility) and enable `smart1` in **System Settings → Privacy & Security → Accessibility**.
3. Open **API 配置**, paste your DeepSeek API key (or export `DEEPSEEK_API_KEY` in your shell), and click **测试连接**.
4. Type in any chat/browser/AI input box and press `⌥1` or `⌥2`.

> **Note on ad-hoc signing**: Rebuilding locally changes the ad-hoc binary signature, so macOS may require removing (`-`) and re-adding (`+`) `~/Applications/smart1.app` in Accessibility settings after a rebuild.

## Configuration

Settings and your API key are persisted locally at `~/.smart1/config.json` (directory `0700`, file `0600`) and are never committed to Git. If `apiKey` is empty, `smart1` falls back to the `DEEPSEEK_API_KEY` environment variable.

## Architecture

- `Sources/Smart1Core/`: Pure `Foundation`-only business logic (`Config`, `HotkeyBinding`, `PromptBuilder`, `TranslationClient`, `TranslationCoordinator`, `LaunchAtLogin`) — 100% unit-tested via `swift test`.
- `Sources/Smart1App/`: Thin macOS `AppKit`/`SwiftUI` adapter layer (`HotkeyManager` via Carbon `RegisterEventHotKey`, `TextInteractor` via `CGEventSource(.privateState)`, `ClipboardSnapshot`, `StatusHUD`, `PopoverView`).
- `Tests/Smart1CoreTests/`: Swift Testing unit & state-machine test suites.

---

## 中文说明

[Back to English](#smart1)

`smart1` 是一个原生 Swift 编写的 macOS 轻量菜单栏工具（空闲物理内存约 14 MB、无 Dock 图标、零第三方依赖）：在任意文字输入框打完中文后，**无需选中、无需切窗口、无需弹窗确认**，按下全局快捷键即可原地直接替换成英文。

### 演示视频

在微信输入中文，按默认快捷键 **⌥1**，smart1 就会在同一个输入框里把中文替换成口语化英文。

https://github.com/user-attachments/assets/c1d29cc4-a13f-4ccb-970d-3be959540e43

### 核心特性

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

### 环境要求

- macOS 14+
- Swift 6.0+（仅需系统 Command Line Tools，**无需安装 Xcode.app**）
- DeepSeek API Key（或任意 OpenAI 兼容接口）

### 快速开始

#### 方式一：直接下载预编译安装包（推荐）

前往 [GitHub Releases](https://github.com/hinson0/smart1/releases/latest) 下载最新的 Universal 版 `.dmg` 或 `.zip`，将 `smart1.app` 拖入「应用程序」；由于采用 ad-hoc 自签名，首次打开若被 macOS 拦截可执行一次：

```bash
xattr -cr /Applications/smart1.app
```

#### 方式二：本地源码构建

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

### 配置与隐私

配置和 API Key 保存在本机 `~/.smart1/config.json`（目录权限 `0700`、文件权限 `0600`），不会进入 Git 仓库；配置文件中 `apiKey` 留空时会自动回退读取环境变量 `DEEPSEEK_API_KEY`。
