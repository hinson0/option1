---
version: 1
slug: "sources-option1app-mainwindowview-swift"
primary_target: "Sources/Option1App/MainWindowView.swift"
related_targets: ["Sources/Option1App/TranslationResultPanel.swift","Sources/Option1App/StatusHUD.swift"]
---

# Surface Brief: option1 macOS Main Window, Result Card & HUD

- **Mode:** Operate
- **Scope:** Native macOS standalone settings window (`MainWindowView.swift`), read-only selection floating translation card (`TranslationResultPanel.swift`), and non-activating status HUD (`StatusHUD.swift`).
- **Audience & Job:** Bilingual macOS users who trigger `⌥1` / `⌥2` for zero-window in-place translation in editable fields or floating result cards on read-only selections, and occasionally open the window to tune hotkeys, personas/prompts, model API, or appearance.
- **Constraints:** Pure Swift 6 + SwiftUI/AppKit, macOS 14+, zero third-party dependencies, Light & Dark modes, Reduce Motion respected, no automatic mouse-selection toolbar.

## Direction contract

THESIS: A quiet, tactile charcoal macOS utility modeled on Doubao Input Method's split-pane craft—replacing the cramped 340pt popover with a calm 4-tab window where `⌥1` / `⌥2` is both the product name and the entire interaction model.

OWN-WORLD: Two-step matte graphite surfaces (sidebar `#1B1B1E`, canvas `#131315`, grouped 13pt cards `#222225` with 1px hairline seams, paired with crisp `#F3F4F6` / `#FAFAFC` / `#FFFFFF` light mode), single disciplined cobalt accent (`#2563EB` fill / `#82B1FF` dark-surface ink), semantic green/amber status indicators, uniform linear SF Symbols, and wide recessed shortcut recorder capsules with inline reset triggers.

STORY: Users immediately understand the two-path `⌥1` / `⌥2` flow via the live preview card, trust the clipboard/window-switch safeguards, configure prompts and models without clutter, and read read-only translations in a featherweight dismissible card.

FIRST VIEWPORT: 840×590 native macOS window with integrated traffic lights over a 214pt left sidebar (`option1` badge, 4 linear nav items: 快捷翻译 / 提示词 / 大模型 / 通用与外观, and bottom accessibility+model status anchor) paired with a scrollable right canvas leading with a split copy+mini-editor live preview card, followed by the 2-row global hotkey card with wide recorder+reset capsules and translation strategy card.

FORM: User-pinned Doubao macOS dark-graphite split-pane utility (informed by prototype `.impeccable/mocks/option1-design-v1.html`), seed:a89640b22bbec44f.

FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance.
