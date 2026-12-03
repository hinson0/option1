# option1

> **English** | [简体中文](./README.zh-CN.md)

`option1` (formerly `smart1`) is a lightweight, native macOS menu-bar utility (~14 MB idle RAM, zero Dock icon, zero third-party dependencies) that unifies all translation workflows under **`⌥1` / `⌥2`**: in-place translation in editable fields, and a featherweight floating translation card when pressing the same hotkey on selected text in read-only apps (web pages, PDFs, docs).

## Demo

Type in Chinese in WeChat and press **⌥1** (the default shortcut). `option1` replaces the text with conversational English in the same input box.

https://github.com/user-attachments/assets/c1d29cc4-a13f-4ccb-970d-3be959540e43

## Features

- **Unified `⌥1` / `⌥2` Workflow (No Intrusive Hover Popups)**:
  - **Editable Inputs**: Type and press `⌥1` / `⌥2` with no selection to translate the whole box in-place, or select a slice to replace only the selection.
  - **Read-Only Selections**: Select text in a browser, PDF, or doc and press `⌥1` / `⌥2`. `option1` detects read-only context via macOS Accessibility (never sending `Cmd+A`), preserves your clipboard, and opens a compact floating translation card with persona switching, one-click copy, and `Esc` dismiss.
  - **Auto Chinese ↔ English (Default)**: Automatically translates Chinese to English and English to Simplified Chinese, with an option to lock to English-only output.
- **2 Rebindable Global Hotkeys** (wide click-to-record capsules with per-slot `↺` reset, hot-reloaded without restart):
  - **Slot 1 (default `⌥1`) — Colloquial Mode**: Always uses your editable **口语化 (Colloquial)** prompt.
  - **Slot 2 (default `⌥2`) — Persona Mode**: Uses your active Persona (`口语化` / `书面` / `计算机` / `医疗` / `学术` / `自定义`) with an auto-saving prompt editor.
- **4-Tab Native macOS Settings Window**: Integrated traffic-light sidebar (`快捷翻译`, `提示词`, `大模型`, `通用与外观`) plus a live bottom status anchor and Dark / Light / System appearance modes.
- **Non-Intrusive & Safe**:
  - Obsidian non-activating HUD pill (bottom-center or near-cursor, Reduce Motion aware) — never steals keyboard focus.
  - Full clipboard snapshot & restore (text, rich text, images, files) across every exit path, native `⌘Z` undo, and automatic abort on window switch.
- **Launch at Login & Seamless Upgrade**: Manages `~/Library/LaunchAgents/com.option1.app.plist` (auto-cleaning legacy `com.smart1.app.plist`) and auto-migrates `~/.smart1/config.json` to `~/.option1/config.json`.

## Requirements

- macOS 14+ (Apple Silicon or Intel)
- Swift 6.0+ toolchain (Command Line Tools is enough — **no Xcode.app required**)
- DeepSeek API key (or any OpenAI-compatible API endpoint/key)

## Quick Start

### Option A: Download Prebuilt App (Recommended)

Download the latest universal macOS `.dmg` or `.zip` from [GitHub Releases](https://github.com/hinson0/option1/releases/latest), drag `option1.app` into `/Applications`, and if macOS Gatekeeper blocks first launch (ad-hoc signed), run:

```bash
xattr -cr /Applications/option1.app
```

### Option B: Build from Source

```bash
# 1. Run unit tests (Swift Testing)
swift test

# 2. Build Release, ad-hoc sign, and install to ~/Applications/option1.app
./scripts/bundle-app.sh --install

# 3. Launch option1 (runs in the macOS menu bar)
open ~/Applications/option1.app
```

1. Click the `option1` menu-bar icon to open the main window.
2. Open **通用与外观** and grant **Accessibility** permission for `option1`.
3. Open **大模型**, paste your DeepSeek API key (or export `DEEPSEEK_API_KEY`), and click **测试连接**.
4. Press `⌥1` or `⌥2` in any editable input box or after selecting text on any webpage/PDF.

## Configuration

Settings and your API key are stored locally at `~/.option1/config.json` (directory `0700`, file `0600`) and are never committed to Git. Existing `~/.smart1/config.json` files are copied automatically on first launch while leaving the legacy directory intact.

## Architecture

- `Sources/Option1Core/`: Pure `Foundation`-only core (`Config`, `HotkeyBinding`, `PromptBuilder`, `TranslationClient`, `TranslationCoordinator`, `LaunchAtLogin`) — 100% unit-tested via `swift test`.
- `Sources/Option1App/`: Native macOS `AppKit`/`SwiftUI` layer (`MainWindowController`, `MainWindowView`, `TranslationResultPanel`, `StatusHUD`, `HotkeyManager`, `TextInteractor`, `ClipboardSnapshot`).
- `Tests/Option1CoreTests/`: Swift Testing unit & state-machine test suites.
