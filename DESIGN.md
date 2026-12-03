---
name: option1
description: Tactile dark-graphite macOS native menu-bar utility for instant ⌥1/⌥2 in-place translation and read-only selection cards.
colors:
  sidebar-graphite-dark: "#1B1B1E"
  canvas-obsidian-dark: "#131315"
  card-slate-dark: "#222225"
  control-recess-dark: "#303035"
  nav-active-dark: "#2E2E33"
  preview-well-dark: "#17171A"
  hud-obsidian: "#0D0D10"
  sidebar-mist-light: "#F3F4F6"
  canvas-cloud-light: "#FAFAFC"
  card-pure-light: "#FFFFFF"
  control-recess-light: "#ECEEF2"
  nav-active-light: "#E4E7EE"
  text-primary-dark: "#F2F2F5"
  text-secondary-dark: "#A6A6B0"
  text-tertiary-dark: "#8F8F9B"
  text-primary-light: "#141518"
  text-secondary-light: "#50545F"
  text-tertiary-light: "#636875"
  cobalt-fill-dark: "#2563EB"
  cobalt-ink-dark: "#82B1FF"
  cobalt-fill-light: "#1D4ED8"
  status-green-dark: "#32D583"
  status-green-fill: "#15803D"
  status-amber-dark: "#F59E0B"
  status-amber-light: "#B45309"
  status-red-dark: "#F87171"
  status-red-light: "#DC2626"
typography:
  pane-title:
    fontFamily: "-apple-system, SF Pro Text, PingFang SC, sans-serif"
    fontSize: "19px"
    fontWeight: 600
    lineHeight: 1.25
    letterSpacing: "-0.02em"
  card-heading:
    fontFamily: "-apple-system, SF Pro Text, PingFang SC, sans-serif"
    fontSize: "13px"
    fontWeight: 600
    lineHeight: 1.35
  body:
    fontFamily: "-apple-system, SF Pro Text, PingFang SC, sans-serif"
    fontSize: "13.5px"
    fontWeight: 500
    lineHeight: 1.45
  caption:
    fontFamily: "-apple-system, SF Pro Text, PingFang SC, sans-serif"
    fontSize: "12px"
    fontWeight: 400
    lineHeight: 1.5
  mono-data:
    fontFamily: "ui-monospace, SF Mono, Menlo, monospace"
    fontSize: "12.5px"
    fontWeight: 500
    lineHeight: 1.4
rounded:
  control: "8px"
  nav-item: "10px"
  card: "13px"
  floating-panel: "14px"
  window: "16px"
  pill: "999px"
spacing:
  xs: "4px"
  sm: "8px"
  md: "14px"
  lg: "18px"
  xl: "28px"
components:
  card-group:
    backgroundColor: "{colors.card-slate-dark}"
    rounded: "{rounded.card}"
    padding: "14px 18px"
  shortcut-capsule:
    backgroundColor: "{colors.control-recess-dark}"
    textColor: "{colors.text-primary-dark}"
    typography: "{typography.mono-data}"
    rounded: "{rounded.control}"
    width: "210px"
    height: "34px"
  nav-item-active:
    backgroundColor: "{colors.nav-active-dark}"
    textColor: "{colors.text-primary-dark}"
    typography: "{typography.body}"
    rounded: "{rounded.nav-item}"
    height: "38px"
  button-primary:
    backgroundColor: "{colors.cobalt-fill-dark}"
    textColor: "#FFFFFF"
    rounded: "{rounded.control}"
    padding: "7px 14px"
  hud-pill:
    backgroundColor: "{colors.hud-obsidian}"
    textColor: "{colors.text-primary-dark}"
    rounded: "{rounded.pill}"
    padding: "8px 17px"
---

# Design System: option1

## Overview

**Creative North Star: "The Silent Keycap Desk"**

`option1` is a calm, tactile macOS native utility whose entire daily workflow lives behind two keystrokes (`⌥1` and `⌥2`). Its visual language pairs a quiet two-step dark-graphite shell (with an equally disciplined light-mist pairing) against sharp 1px hairline seams, generous row spacing, and a single cobalt focus accent. Inspired by the structural clarity of Doubao Input Method for macOS, the interface replaces cramped menu-bar popovers with a breathable 4-tab split-pane settings window while keeping transient surfaces—the non-activating obsidian HUD pill and the read-only floating translation card—featherweight and zero-distraction.

**Key Characteristics:**
- Two-step tonal surface layering (sidebar `#1B1B1E`, canvas `#131315`, grouped cards `#222225`) defined by 1px hairline borders rather than heavy drop shadows.
- Uniform linear SF Symbols paired with clear SF Pro / PingFang SC Chinese-English typography and monospaced hotkey/model readouts.
- Single disciplined cobalt accent (`#2563EB` fill / `#82B1FF` dark-surface ink) reserved strictly for active focus, recording states, and primary actions.
- Zero unsolicited hover popups or chrome clutter; status indicators (green ready, amber attention, red quit) appear only where they carry operational meaning.

## Colors

The palette is built on a tight matte-graphite neutral scale for Dark Mode (default) and crisp cool-mist neutrals for Light Mode, anchored by one high-contrast cobalt accent and WCAG AA semantic status tokens.

### Primary
- **Cobalt Fill** (`#2563EB` dark / `#1D4ED8` light): Solid primary buttons (`测试连接`, `复制译文`) and active switches, ensuring ≥4.5:1 contrast with white labels.
- **Cobalt Ink** (`#82B1FF` dark / `#1D4ED8` light): Accent text on dark recessed fills, active `⌥2 生效` badges, and inline action links (`恢复默认`).

### Neutral
- **Sidebar Graphite / Mist** (`#1B1B1E` dark / `#F3F4F6` light): Left 214pt navigation rail housing integrated macOS traffic lights, brand mark, 4 tabs, and bottom status anchor.
- **Canvas Obsidian / Cloud** (`#131315` dark / `#FAFAFC` light): Right scrollable detail backdrop.
- **Card Slate / Pure** (`#222225` dark / `#FFFFFF` light): Grouped 13pt setting cards and floating read-only translation card body.
- **Control Recess** (`#303035` dark / `#ECEEF2` light): Wide shortcut recorder capsules, unselected persona tiles, and segmented control tracks.
- **Preview Well** (`#17171A` dark / `#F1F3F7` light): Recessed mini-editor demonstration frame, prompt editor surface, and API text fields.
- **HUD Obsidian** (`#0D0D10` at 94%): Non-activating status HUD pill across both themes for instant edge legibility over any host application window.

### Semantic
- **Ready Green** (`#32D583` dark text / `#15803D` light text & solid copied button fill): Accessibility granted badge, auto-saved indicator, and verified connection feedback.
- **Attention Amber** (`#F59E0B` dark / `#B45309` light): Missing Accessibility permission, hotkey conflict warning, and API error alerts.
- **Isolated Red** (`#F87171` dark / `#DC2626` light): Reserved solely for the physically isolated outline `退出 option1` button.

**The Single Accent Rule.** Only one cobalt accent drives interactive focus and primary actions; status colors enter strictly for system state and never as decorative badges.

## Typography

Native macOS `SF Pro Text` + `PingFang SC` carries all Chinese and English UI copy; `SF Mono` is reserved strictly for hotkey symbols (`⌥ + 1`), API endpoints/model IDs (`deepseek-chat`), latency readouts (`0.56s`), and POSIX permissions (`0600`).

- **Pane Title (`19pt` Semibold, `-0.02em`)**: Top header of each detail tab (`快捷翻译`, `提示词`, `大模型`, `通用与外观`).
- **Card Heading (`13pt` Semibold)**: Section headers inside grouped cards (`全局快捷键`, `翻译策略`, `Persona 角色预设`).
- **Setting Row Title (`13.5pt` Medium)**: Primary label on every control row.
- **Setting Row Subtitle (`12pt` Regular, secondary ink)**: Concrete behavior explanation beneath each control label.
- **Monospaced Data (`12.5pt` Medium, `SF Mono`)**: Hotkey bindings, API fields, and elapsed timings.

## Layout

- **Main Window**: `840 × 590pt` default (`760 × 520pt` minimum), `fullSizeContentView` with hidden title text so native macOS traffic lights sit cleanly above the `214pt` left sidebar. Window position persists via `Option1MainWindow` frame autosave.
- **Detail Canvas**: `28pt` horizontal padding, `14pt` vertical stack rhythm between grouped cards, `14pt × 18pt` internal row padding, with a `1pt` divider between sibling rows inside a card.
- **Floating Read-Only Card**: `412pt` fixed width, dynamic height clamped `168–420pt`, positioned near the cursor and strictly clamped inside the active screen's `visibleFrame`.
- **Non-Activating HUD Pill**: Auto-sized `136–440pt × 36pt`, placed either bottom-center (`minY + 96pt`) or near the cursor with screen-edge clamping.

## Elevation & Depth

- **Main Window Interior (Flat Tonal Layering)**: Cards separate from the canvas via 1-step tonal lift (`#131315` → `#222225`) plus a `1pt` hairline stroke (`rgba(255,255,255,0.07)` dark / `rgba(17,24,39,0.08)` light). No interior drop shadows.
- **Transient Floating Surfaces**: Only OS-level floating panels (`TranslationResultPanel` and `StatusHUD`) carry macOS native window shadow plus a `1pt` edge stroke for separation over arbitrary host apps.

**The One-Elevation Rule.** Never stack drop shadows on top of hairline borders inside the main window; reserve window shadows strictly for floating panels over external apps.

## Shapes

- **Grouped Cards**: `13pt` continuous rounded rectangles (`RoundedRectangle(cornerRadius: 13, style: .continuous)`).
- **Floating Translation Card**: `14pt` continuous rounded rectangle.
- **Controls, Inputs, Shortcut Capsules**: `8pt` continuous rounded rectangles.
- **Sidebar Nav Items & Persona Tiles**: `10pt` continuous rounded rectangles.
- **HUD & Status Pills**: Full capsule (`999px`).

## Components

### Shortcut Recorder Capsule (`ShortcutRecorderCapsule`)
- `210 × 34pt` recessed capsule (`control-recess`), monospaced spaced binding (`⌥ + 1`), inline right-aligned `arrow.counterclockwise` per-slot reset button (dimmed/disabled when already default).
- Clicking enters active recording state (`accentSoft` fill + `accentBorder` 1pt stroke + `请按组合键… (Esc 取消)`), suspending global Carbon hotkeys until committed or cancelled.

### Grouped Setting Card (`Option1Card` + `Option1SettingRow`)
- Optional `13pt` header bar separated by a `1pt` divider; stacked setting rows separated by `1pt` dividers; left column holds title + descriptive subtitle, right column holds native `Picker`, `Toggle(.switch)`, `Option1SegmentedBar`, or `ShortcutRecorderCapsule`.

### Floating Read-Only Translation Card (`TranslationResultPanel`)
- Triggered only on confirmed read-only selections via `⌥1` / `⌥2`.
- Header shows the actual trigger hotkey (`⌥1` / `⌥2` / custom), persona quick-switch menu (retranslates in place without touching the clipboard), and `Esc` dismiss chip.
- Body shows selectable translated text above a 2-line source excerpt; footer shows latency + model name and a high-contrast `复制译文` primary button (transitions to `#15803D` `已复制` on click).

### Non-Activating Status HUD (`StatusHUD`)
- Borderless `NSPanel` (`canBecomeKey = false`, `ignoresMouseEvents = true`), obsidian `#0D0D10` capsule with a 5-bar cobalt waveform indicator (static when Reduce Motion is enabled) and amber warning icon for transient errors (auto-dismisses after `2.2s`).

## Do's and Don'ts

### Do:
- **Do** use `Option1Theme` dynamic semantic tokens so Dark Mode, Light Mode, and System appearance switch instantaneously with WCAG AA contrast (≥4.5:1).
- **Do** keep all translation triggers unified under the 2 global hotkeys (`⌥1` / `⌥2`) and verify `AXEditable` / attribute settability before ever sending `Cmd+A` or `Cmd+V`.
- **Do** keep `Option1Core` 100% pure `Foundation` with zero `AppKit`, `Carbon`, or `SwiftUI` imports.
- **Do** honor `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion` in HUD and preview animations.

### Don't:
- **Don't** add unsolicited mouse-selection hover toolbars or popups that interrupt reading or copying.
- **Don't** introduce third-party SwiftPM dependencies or `@State` macros that break Xcode-free macOS CLT builds.
- **Don't** render white text on bright neon green (`#32D583`) or low-contrast accents; always use `statusGreenFill` (`#15803D`) or `accentFill` (`#2563EB`/`#1D4ED8`) for white button labels.
- **Don't** place destructive actions (`退出 option1`) adjacent to routine toggles; keep them in an isolated bottom card with outline treatment.
