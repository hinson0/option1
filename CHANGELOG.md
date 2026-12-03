# Changelog

All notable changes to `option1` (formerly `smart1`) are documented in this file.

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
