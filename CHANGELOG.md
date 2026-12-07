# Changelog

All notable changes to `option1` (formerly `smart1`) are documented in this file.

## [2.5.3] - 2026-12-07

### Fixed
- **Strip legacy English wording from style prompts on non-English language pairs (macOS & Windows)**:
  - Automatically neutralizes legacy English-specific wording and example phrases (such as `书面及商务英语`, `美式/英式日常聊天口语`, and English slang examples) in `PromptBuilder` whenever English is neither the native nor target language, while preserving user-defined cleanup rules and tone guidance and adding a hard `NEVER output English` lock.
  - Preserves English examples intact when targeting built-in English or custom English variants (e.g. `美式英语`).
- **Support bare Chinese place names as custom dialects without requiring a "话" suffix (macOS & Windows)**:
  - Automatically interprets 2–8 character bare Chinese place names (such as `四川`, `江西抚州`, `东北`, `潮汕`) as that region's authentic spoken dialect inside the translation prompt without altering UI display labels or misclassifying suffixed languages/styles (e.g. `文言文`, `泰语`).
  - Prevents formal style presets from flattening regional Chinese dialects back into standard Mandarin.

## [2.5.2] - 2026-12-07

### Fixed
- **Prevent style prompts from overriding the active target language (macOS & Windows)**:
  - Enforced strict output-language priority in `PromptBuilder` across both `auto` and `toTarget` directions so legacy or user-edited style instructions mentioning another language (such as English examples in customized presets) only guide tone/register and never hijack output into a third language.
  - Explicitly instructed the model to interpret custom targets as a target language, regional dialect, or writing style (e.g. `四川话`, `四川`, `江西抚州话`) and never reply with clarifying questions on short fragments.
- **Protect CJK IME composition in the custom target language field (macOS & Windows)**:
  - Decoupled live draft text from sanitized config writes in macOS **翻译语言** (`LanguagesTabView`) and skipped overwriting focused input on Windows (`LanguagesPage`), normalizing cleanly on submit/blur so Chinese pinyin input is never interrupted mid-word.
  - Made `Option1Theme.applyApplicationAppearance` idempotent on macOS so editing settings no longer resets `NSApp.appearance` on every keystroke.

## [2.5.1] - 2026-12-06

### Fixed
- **Prevent model name truncation in the macOS sidebar status anchor**:
  - Moved the active target language indicator onto the first line beside `已就绪` (`已就绪 · <语言>`) when healthy (omitted during permission/API warning states) so the second line is dedicated exclusively to the model identifier (e.g. `deepseek-chat`).
  - Reclaimed ~20pt of horizontal space by replacing the extra `Spacer` gap with a full-width text column, keeping both status and model name legible without premature ellipsis.

## [2.5.0] - 2026-12-06

### Added
- **Multilingual & Cantonese bidirectional translation across macOS and Windows**:
  - Added a dedicated **「翻译语言」 (Translation Languages)** sidebar tab on both platforms with a 1-click keycap grid for 10 built-in languages (`英语`, `日语`, `韩语`, `粤语`, `繁体中文`, `法语`, `德语`, `西班牙语`, `俄语`, `简体中文`) plus a single **Custom** language/dialect fallback slot (e.g., `四川话`, `泰语`, `文言文`).
  - Added configurable **Native Language** (defaults to Simplified Chinese with automatic native/target conflict avoidance) and **Translation Direction** (`双向自动互译` / `固定译为目标语言`), including vernacular Cantonese detection and authentic wording rules for Chinese ↔ Cantonese and automatic fallback to your native language for third-party languages.
  - Added 1-click quick language switching (top 4 languages + `更多语言…` submenu) in both the macOS menu-bar menu and Windows system-tray menu while keeping `⌥1`/`⌥2` (`Ctrl+1`/`Ctrl+2`) sharing one global target language.
  - Added the **「菜单栏显示当前语种短标」** setting in macOS **General & Appearance** (enabled by default) to display a monochrome language badge beside `[⌥1]` when targeting a non-English language (e.g., `[⌥1] 粤`, `[⌥1] 日`), paired with language-aware status HUD labels (`翻译中 · 粤语 · 口语`) and sidebar status readouts.
  - Added an inline target-language selector to the floating comparison and read-only result cards on both platforms for temporary per-card retranslation without altering the global target language.

### Changed
- **Language-agnostic style presets**: Updated all 5 built-in default style instructions (`口语化`, `书面`, `计算机`, `医疗`, `学术`) to work naturally across any target language while keeping user-customized prompts and silent typo/filler cleanup intact.
- **Settings UI polish & lossless config compatibility**:
  - Reworked the macOS **Quick Translation** live preview card so the 3 demo buttons span a clean full-width bottom bar with language-reactive preview samples and a direct shortcut to **翻译语言**.
  - Updated the macOS **Model** tab icon to `brain` and removed redundant legacy `.smart1` migration copy from the local config caption.
  - Automatically migrates legacy `"toEnglish"` direction values to `"toTarget"` and defaults missing language fields to Simplified Chinese ↔ English.

## [2.4.0] - 2026-12-06

### Changed
- **Consolidated shortcuts into 2 interaction-based slots with independent translation styles across macOS and Windows**:
  - **Translate in place (`⌥1` / `Ctrl+1`, default style: Conversational)**: No longer locked to Conversational — you can bind any of the 6 style presets (`口语化` / `书面` / `计算机` / `医疗` / `学术` / `自定义`) independently while preserving editable in-place replacement and optional read-only floating cards (`showCardOnReadOnly`).
  - **Popup preview (`⌥2` / `Ctrl+2`, default style: Formal)**: Fully inherits the former `⌥3` / `Ctrl+3` floating comparison mode (preserving the original text, supporting in-card style switching, copy, and `Esc`/outside-click dismissal) with its own independent style selector; removed the legacy 3rd shortcut slot (`⌥3` / `Ctrl+3`).
  - **Lossless upgrade from legacy 2-slot and 3-slot configurations**: Automatically migrates the first binding to Translate in place (style set to Conversational), moves the second binding to Popup preview (inheriting your previously selected style, or Formal if unset), discards the old 3rd slot, and preserves all API settings and customized prompts.
- **Plain-language Chinese UI ("翻译风格" instead of "Persona / 语域")**:
  - Replaced `Persona` and `语域` labels across macOS and Windows settings windows, menu-bar / tray menus, floating cards, and documentation with straightforward Chinese terminology (`翻译风格` / `风格预设`).
  - Separated prompt editing from slot assignment: clicking a style tile in the **Prompts** tab only switches which prompt you are editing, while live shortcut badges indicate which slot(s) currently use each style.

### Added
- **Global silent typo & filler-word cleanup in translation prompts**:
  - Added a shared system prompt rule across both macOS and Windows (`Auto` and `ToEnglish` directions) that infers and corrects obvious typos, homophone mistakes, and speech-to-text errors from context and omits meaningless verbal fillers (e.g. "嗯", "呃", "那个", "就是说", "uh", "um") while preserving genuine tone and emotional nuance.

## [2.3.2] - 2026-12-05

### Fixed
- **Prevent floating translation cards from bringing the background settings window to the front on macOS**:
  - Switched the floating translation card (`⌥3` popup preview and `⌥1`/`⌥2` read-only card) to a `.nonactivatingPanel` presented with `orderFrontRegardless()` instead of activating `NSApp`, so leaving the settings window open in the background no longer pops it over your active app when translating.
  - Preserved text selection (`⌘C`), persona dropdown switching, and clean `Esc` dismissal (via a scoped `CGEventTap` that consumes bare `Esc` without leaking it to the underlying app or interfering with open menus/modified shortcuts), and removed the now-obsolete post-hide focus-return delay.

## [2.3.1] - 2026-12-05

### Changed
- **Faster background update checks (4-hour interval across macOS and Windows)**:
  - Shortened the quiet automatic GitHub Releases check interval from 24 hours to **4 hours** (evaluated every 30 minutes) and persisted the latest automatic check attempt timestamp (`lastAttemptDate`) so failed or rate-limited checks still honor the 4-hour throttle across restarts.
- **Clearer green update indicators**:
  - Upgraded the **General & Appearance** sidebar indicator to a green **「新版」** pill badge with WCAG AA contrast in both dark and light themes.
  - Added a green dot indicator to the **「发现新版本 vX.Y.Z…」** quick-menu item (non-template green dot on macOS, native Win32 `MIIM_BITMAP` green dot on Windows) while keeping the menu-bar and system-tray icons uncluttered.
- **Menu-bar & system-tray left-click default restored**:
  - Reverted the default left-click action for new installs and missing config entries back to **Open Main Window** (`openMainWindow`), while preserving existing users' explicitly saved `showQuickMenu` preference.

## [2.3.0] - 2026-12-05

### Added
- **Popup Preview Mode across macOS (`⌥3`) and Windows (`Ctrl+3`)**:
  - Translates the current selection (including read-only text) or falls back to the entire input field when nothing is selected, using the active Persona style (same as `⌥2` / `Ctrl+2`).
  - Never replaces text in place — always opens the floating **「浮窗对照译文」** card so you can compare against the original text, switch styles to retranslate, and click **Copy** when ready without polluting the clipboard beforehand.
  - Added the 3rd customizable global shortcut slot in **Quick Translation** settings with 3-slot conflict checking, per-slot reset, tray/menu-bar visibility, and lossless upgrade from legacy 2-slot configurations.

### Fixed
- **Safer hotkey registration & rapid re-trigger handling**:
  - Preserves working custom shortcuts on macOS startup if another slot conflicts on upgrade, opens settings when startup registration reports an error, and reports duplicate-slot conflicts distinctly on both platforms.
  - Coalesces rapid consecutive hotkey presses while the floating result card is returning focus on macOS and Windows so stale triggers never overwrite newer ones or capture the popup itself.

## [2.2.0] - 2026-12-05

### Added
- **Parallel Windows 10/11 (`x64`) client (`windows/`)**:
  - Built on `.NET 10 LTS` WPF (`Option1.Core`, `Option1.App`, `Option1.Core.Tests`) with zero modification to the pure Swift macOS client.
  - Default global hotkeys `Ctrl+1` (Colloquial) and `Ctrl+2` (Persona) via Win32 `RegisterHotKey` (`MOD_NOREPEAT`), rebindable in the 4-tab dark/light settings window.
  - Supports in-place replacement (with `GetAsyncKeyState` modifier-release settle, `SendInput`, foreground HWND+PID focus guard, and full-format `EnumClipboardFormats` snapshot/restore), UI Automation password & read-only detection, non-activating obsidian HUD, read-only floating translation card, system tray quick menu, and `HKCU` launch-at-login.
  - Added per-user Inno Setup installer (`option1-vX.Y.Z-windows-x64-setup.exe`), in-app SHA-256 verified silent auto-updater, and dual-platform GitHub Actions release packaging with unified `SHA256SUMS.txt`.
- **Real-time macOS Accessibility permission sync**: Automatically syncs Accessibility permission grant status via app activation, distributed notifications, and bounded polling while the permission prompt or main window is active.

### Changed
- **macOS menu-bar click default**: Clicking the menu-bar icon now defaults to opening the lightweight quick menu for new installs (existing explicit `openMainWindow` preferences are preserved).

### Fixed
- **Prevent stray `"option1"` macOS tooltip popups**: Removed the native `NSStatusBarButton` tooltip (keeping dynamic VoiceOver `accessibilityDescription`) and deduplicated status-icon redraws so AppKit's `NSToolTipManager` no longer spawns orphaned `"option1"` tooltips at the mouse cursor after hotkeys or menu-bar clicks.

## [2.1.0] - 2026-12-03

### Added
- **Quiet in-app auto-update via GitHub Releases (`hinson0/option1`)**:
  - Periodically checks `hinson0/option1` latest official GitHub Releases in the background (with 24-hour throttling and a toggle in **General & Appearance**) without popping up interrupting windows or notifications.
  - Surfaces subtle update indicators in the **General & Appearance** sidebar tab, menu-bar quick menu, and a new **Software Update** card with release notes preview and manual **Check for Updates**.
  - One-click **Update & Restart** downloads the Universal `.zip`, verifies its digest against `SHA256SUMS.txt` via native `CryptoKit`, validates bundle identity (`com.option1.app`), clears quarantine attributes, and atomically swaps & relaunches the app with automatic rollback on failure.
  - Safeguards read-only/AppTranslocation/dev runs by never touching the current app and providing a fallback link to GitHub Releases.
- **Standard `⌘W` window close shortcut**: Pressing `⌘W` while the main settings window is focused hides the window cleanly without quitting the background menu-bar agent.

### Fixed
- **Support `⌘Q` to quit when active**: Added standard macOS App and File menus to `NSApp.mainMenu` so pressing `⌘Q` while `option1` (settings window or floating result card) is active cleanly terminates the app and unregisters global hotkeys, while preserving all `Edit` shortcuts and shortcut-recording interception.

### Changed
- **Renamed GitHub repository to `hinson0/option1`**: Updated release links in `README.md`, `README.zh-CN.md`, and the in-app updater endpoint.

## [2.0.0] - 2026-12-03

### Breaking Changes
- **Renamed product and bundle from `smart1` to `option1`**:
  - App bundle is now `option1.app` (`com.option1.app`), SwiftPM targets renamed to `Option1Core`, `Option1App`, and `Option1CoreTests`.
  - Configuration now persists at `~/.option1/config.json` (existing `~/.smart1/config.json` is automatically copied on first launch while keeping the old directory intact).
  - LaunchAgent plist moved to `~/Library/LaunchAgents/com.option1.app.plist` (legacy `com.smart1.app.plist` is automatically cleaned up when toggling launch at login).
  - Because `CFBundleIdentifier` changed to `com.option1.app`, grant Accessibility permission once for `option1` on upgrade.

### Added
- **Read-only selection floating translation card (`⌥1` / `⌥2`)**: Selecting text in browsers, PDFs, or read-only documents and pressing `⌥1` / `⌥2` detects read-only context via macOS Accessibility (never sending `Cmd+A` or `Cmd+V`) and opens a compact floating translation card with persona switching, one-click copy, and `Esc`/outside-click dismissal without polluting the clipboard.
- **Auto Chinese ↔ English translation (default)**: Automatically translates Chinese/mixed input to English and English input to Simplified Chinese, with a setting to lock English-only output.
- **Standalone 4-tab macOS settings window**: Replaces the 340pt menu-bar popover with an `840×590` integrated traffic-light window (`快捷翻译`, `提示词`, `大模型`, `通用与外观`), wide per-slot shortcut recorder capsules with inline reset, live bottom status anchor, provider presets (`DeepSeek` / `OpenAI` / custom OpenAI-compatible), and Dark / Light / System appearance modes.
- **Obsidian status HUD**: Non-activating pill HUD with bottom-center or near-cursor placement and Reduce Motion support.
- **Unified visual identity**: Added the Cobalt Architectural Prism `AppIcon.icns` across Finder/Spotlight and the main window header, paired with a monochrome vector `⌥1` keycap menu-bar template icon.
- **Design system & specs**: Added `PRODUCT.md`, `DESIGN.md`, `.impeccable/design.json`, and `docs/specs/SPEC-option1-redesign.md`.

### Security
- Blocked text capture inside macOS Secure Event Input and `AXSecureTextField` password fields, and capped single-request input length at 30,000 characters.
- Enforced HTTPS for remote API `baseURL` endpoints (allowing HTTP only for loopback hosts) and restricted `DEEPSEEK_API_KEY` environment fallback strictly to official DeepSeek HTTPS domains.
- Skipped password-manager concealed pasteboard items during clipboard snapshots and tagged temporary translation pastes as transient (`org.nspasteboard.TransientType`).
- Hardened GitHub Actions release workflow permissions (`contents: read` at workflow level, `contents: write` scoped strictly to the release job) and validated version/build arguments in `scripts/bundle-app.sh`.

## [1.0.0] - 2026-11-30

### Added
- Initial `smart1` macOS menu-bar utility for instant in-place English translation via `⌥1` / `⌥2`, clipboard snapshot/restore, `⌘Z` undo support, 6 Personas, and user LaunchAgent support.
