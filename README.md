# smart1

> **English** | [简体中文](./README.zh-CN.md)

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
