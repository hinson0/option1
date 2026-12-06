import AppKit
import SwiftUI
import Option1Core

@main
@MainActor
final class Option1AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var lastStatusIconBusyState: Bool?
    private var lastStatusIconLanguageBadge: String?

    private let configStore = ConfigStore()
    private let hotkeyManager = HotkeyManager()
    private let launchAtLoginManager = LaunchAtLoginManager()
    private let statusHUD = StatusHUD()
    private let resultPanel = TranslationResultPanel()
    private let clipboardManager = SystemClipboardManager()
    private let textInteractor = SystemTextInteractor()
    private let translationClient = TranslationClient()

    private lazy var coordinator = TranslationCoordinator(
        textInteractor: textInteractor,
        clipboard: clipboardManager,
        translator: translationClient,
        hud: statusHUD,
        resultCard: resultPanel
    )
    private lazy var viewModel = Option1ViewModel(
        configStore: configStore,
        hotkeyManager: hotkeyManager,
        launchAtLoginManager: launchAtLoginManager,
        translationClient: translationClient,
        onQuit: { NSApplication.shared.terminate(nil) }
    )
    private lazy var mainWindowController = MainWindowController(viewModel: viewModel)

    static func main() {
        let app = NSApplication.shared
        let delegate = Option1AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainMenuBuilder.installMainMenu()

        Option1Theme.applyApplicationAppearance(viewModel.config.ui.appearance)
        statusHUD.position = viewModel.config.ui.hudPosition

        viewModel.onConfigApplied = { [weak self] updated in
            self?.statusHUD.position = updated.ui.hudPosition
            Option1Theme.applyApplicationAppearance(updated.ui.appearance)
            self?.updateStatusIcon(isTranslating: self?.lastStatusIconBusyState ?? false)
        }

        resultPanel.onRetranslate = { [weak self] text, selection, direction, nativeLanguage, targetLanguage in
            guard let self else { throw Option1Error.networkFailure("应用已退出") }
            let config = self.viewModel.config
            let mode = self.viewModel.mode(for: selection)
            let start = Date()
            let output = try await self.translationClient.translate(
                text,
                mode: mode,
                direction: direction,
                nativeLanguage: nativeLanguage,
                targetLanguage: targetLanguage,
                config: config.api
            )
            let elapsed = Date().timeIntervalSince(start)
            return (output, elapsed, self.viewModel.effectiveModelName)
        }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.target = self
            button.action = #selector(handleStatusItemClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            // Keep toolTip nil to avoid macOS AppKit NSToolTipManager mispositioning NSStatusBarButton tooltips at cursor location.
            button.toolTip = nil
        }
        self.statusItem = item
        updateStatusIcon(isTranslating: false)

        statusHUD.onBusyStateChange = { [weak self] isBusy in
            self?.updateStatusIcon(isTranslating: isBusy)
        }

        hotkeyManager.onTrigger = { [weak self] slot in
            self?.handleHotkeyTrigger(slot)
        }

        do {
            try hotkeyManager.apply(viewModel.config.hotkeys)
        } catch let error as Option1Error {
            viewModel.hotkeyError = error.hudMessage
            Task { await statusHUD.showError(error.hudMessage) }
        } catch {
            Task { await statusHUD.showError("快捷键注册失败") }
        }

        if !viewModel.accessibilityTrusted || !viewModel.hasEffectiveAPIKey || viewModel.hotkeyError != nil {
            mainWindowController.showAndActivate()
        }

        // Silent background update monitoring (never interrupts typing with popups)
        viewModel.startUpdateMonitoring()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        mainWindowController.showAndActivate()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        resultPanel.hideImmediately()
        viewModel.stopMonitoring()
        hotkeyManager.unregisterAll()
    }

    @objc private func handleStatusItemClick(_ sender: AnyObject?) {
        let isRightClick = NSApp.currentEvent?.type == .rightMouseUp
        if isRightClick || viewModel.config.ui.menuBarClickAction == .showQuickMenu {
            showQuickStatusMenu()
        } else {
            mainWindowController.toggle()
        }
    }

    private func showQuickStatusMenu() {
        guard let statusItem, let button = statusItem.button else { return }
        viewModel.refreshSystemState()

        let menu = NSMenu()
        let openItem = NSMenuItem(title: "打开 option1 设置…", action: #selector(openMainWindowAction), keyEquivalent: ",")
        openItem.target = self
        menu.addItem(openItem)

        if let release = viewModel.availableUpdateRelease {
            let updateItem = NSMenuItem(
                title: "发现新版本 \(release.version.displayString)…",
                action: #selector(openUpdatesAction),
                keyEquivalent: ""
            )
            updateItem.target = self
            updateItem.image = makeUpdateDotImage()
            menu.addItem(updateItem)
        }

        menu.addItem(.separator())

        let translation = viewModel.config.translation
        let resolvedTarget = translation.resolvedTargetLanguage
        let langHeader = NSMenuItem(
            title: "目标语言（当前：\(resolvedTarget.displayName)）",
            action: nil,
            keyEquivalent: ""
        )
        langHeader.isEnabled = false
        menu.addItem(langHeader)

        let quickLanguages = translation.quickTargetLanguages
        for language in quickLanguages {
            let item = NSMenuItem(
                title: language.displayName,
                action: #selector(selectTargetLanguageFromMenu(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = TargetLanguageChoice.preset(language)
            item.state = translation.targetLanguage == .preset(language) ? .on : .off
            menu.addItem(item)
        }

        if case .preset(let activePreset) = translation.targetLanguage,
           !quickLanguages.contains(activePreset) {
            let extraItem = NSMenuItem(
                title: activePreset.displayName,
                action: #selector(selectTargetLanguageFromMenu(_:)),
                keyEquivalent: ""
            )
            extraItem.target = self
            extraItem.representedObject = TargetLanguageChoice.preset(activePreset)
            extraItem.state = .on
            menu.addItem(extraItem)
        } else if translation.targetLanguage == .custom {
            let customTitle = translation.hasNonEmptyCustomTargetLanguage
                ? "自定义：\(resolvedTarget.displayName)"
                : "自定义（未填写）"
            let extraItem = NSMenuItem(
                title: customTitle,
                action: #selector(selectTargetLanguageFromMenu(_:)),
                keyEquivalent: ""
            )
            extraItem.target = self
            extraItem.representedObject = TargetLanguageChoice.custom
            extraItem.state = .on
            menu.addItem(extraItem)
        }

        menu.addItem(moreLanguagesMenuItem(translation: translation))

        menu.addItem(.separator())

        let hotkeys = viewModel.config.hotkeys
        menu.addItem(styleMenuItem(
            title: "原地翻译风格（\(hotkeys.inPlace.displayString) · \(viewModel.inPlaceStyleLabel)）",
            selection: viewModel.config.persona.inPlaceSelection,
            action: #selector(selectInPlaceStyleFromMenu(_:))
        ))
        menu.addItem(styleMenuItem(
            title: "浮窗对照风格（\(hotkeys.popup.displayString) · \(viewModel.popupStyleLabel)）",
            selection: viewModel.config.persona.popupSelection,
            action: #selector(selectPopupStyleFromMenu(_:))
        ))

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出 option1", action: #selector(quitAction), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        button.performClick(nil)
        statusItem.menu = nil
    }

    private func makeUpdateDotImage() -> NSImage {
        let image = NSImage(size: NSSize(width: 8, height: 8), flipped: false) { rect in
            Option1Theme.statusGreenNS.setFill()
            NSBezierPath(ovalIn: rect).fill()
            return true
        }
        image.isTemplate = false
        return image
    }

    @objc private func openMainWindowAction() {
        mainWindowController.showAndActivate()
    }

    @objc private func openUpdatesAction() {
        mainWindowController.showAndActivate(tab: .general)
    }

    private func moreLanguagesMenuItem(translation: TranslationBehaviorConfig) -> NSMenuItem {
        let parent = NSMenuItem(title: "更多语言…", action: nil, keyEquivalent: "")
        let submenu = NSMenu(title: "更多语言…")
        for language in translation.moreTargetLanguages {
            let item = submenu.addItem(
                withTitle: language.displayName,
                action: #selector(selectTargetLanguageFromMenu(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = TargetLanguageChoice.preset(language)
            item.state = translation.targetLanguage == .preset(language) ? .on : .off
        }
        submenu.addItem(.separator())
        let customTitle = translation.hasNonEmptyCustomTargetLanguage
            ? "自定义（\(translation.customTargetLanguage.trimmingCharacters(in: .whitespacesAndNewlines))）"
            : "自定义…"
        let customItem = submenu.addItem(
            withTitle: customTitle,
            action: #selector(selectTargetLanguageFromMenu(_:)),
            keyEquivalent: ""
        )
        customItem.target = self
        customItem.representedObject = TargetLanguageChoice.custom
        customItem.state = translation.targetLanguage == .custom ? .on : .off
        parent.submenu = submenu
        return parent
    }

    @objc private func selectTargetLanguageFromMenu(_ sender: NSMenuItem) {
        guard let choice = sender.representedObject as? TargetLanguageChoice else { return }
        viewModel.selectTargetLanguage(choice)
        if choice == .custom && !viewModel.config.translation.hasNonEmptyCustomTargetLanguage {
            mainWindowController.showAndActivate(tab: .languages)
        }
    }

    private func styleMenuItem(title: String, selection: ActivePersonaSelection, action: Selector) -> NSMenuItem {
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let submenu = NSMenu(title: title)
        for style in ActivePersonaSelection.styles {
            let item = submenu.addItem(withTitle: style.styleLabel, action: action, keyEquivalent: "")
            item.target = self
            item.representedObject = style
            item.state = style == selection ? .on : .off
        }
        parent.submenu = submenu
        return parent
    }

    @objc private func selectInPlaceStyleFromMenu(_ sender: NSMenuItem) {
        guard let style = sender.representedObject as? ActivePersonaSelection else { return }
        viewModel.selectInPlaceStyle(style)
    }

    @objc private func selectPopupStyleFromMenu(_ sender: NSMenuItem) {
        guard let style = sender.representedObject as? ActivePersonaSelection else { return }
        viewModel.selectPopupStyle(style)
    }

    @objc private func quitAction() {
        NSApplication.shared.terminate(nil)
    }

    private func handleHotkeyTrigger(_ slot: HotkeySlot) {
        let latest = viewModel.config
        let (mode, presentation): (TranslationMode, TranslationPresentation) = switch slot {
        case .inPlace:
            (latest.persona.resolvedInPlaceMode, .auto)
        case .popup:
            (latest.persona.resolvedPopupMode, .resultCard)
        }

        if resultPanel.isVisible {
            resultPanel.hideImmediately()
        }

        Task { @MainActor in
            await coordinator.trigger(mode: mode, config: latest, presentation: presentation)
        }
    }

    private func updateStatusIcon(isTranslating: Bool) {
        let badge = viewModel.menuBarLanguageShortLabel
        guard lastStatusIconBusyState != isTranslating || lastStatusIconLanguageBadge != badge else { return }
        guard let button = statusItem?.button else { return }
        lastStatusIconBusyState = isTranslating
        lastStatusIconLanguageBadge = badge
        button.image = Self.makeStatusBarIcon(isTranslating: isTranslating, languageBadge: badge)
    }

    private static func makeStatusBarIcon(isTranslating: Bool, languageBadge: String?) -> NSImage {
        let keycapWidth: CGFloat = 24
        let height: CGFloat = 18

        let badgeAttr: NSAttributedString?
        let totalWidth: CGFloat
        if let badge = languageBadge, !badge.isEmpty {
            let badgeFont = NSFont.systemFont(ofSize: 10.5, weight: .semibold)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: badgeFont,
                .foregroundColor: NSColor.black
            ]
            let attr = NSAttributedString(string: badge, attributes: attrs)
            badgeAttr = attr
            totalWidth = ceil(keycapWidth + 3.0 + attr.size().width + 1.0)
        } else {
            badgeAttr = nil
            totalWidth = keycapWidth
        }

        let size = NSSize(width: totalWidth, height: height)
        let image = NSImage(size: size, flipped: false) { _ in
            let boxRect = NSRect(x: 1.0, y: 1.5, width: keycapWidth - 2.0, height: height - 3.0)
            let path = NSBezierPath(roundedRect: boxRect, xRadius: 4.5, yRadius: 4.5)

            let font = NSFont.monospacedSystemFont(ofSize: 10.5, weight: .bold)
            let glyphAttrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: NSColor.black,
                .kern: -0.4
            ]
            let glyph = NSAttributedString(string: "⌥1", attributes: glyphAttrs)
            let glyphSize = glyph.size()
            let glyphOrigin = NSPoint(
                x: boxRect.midX - glyphSize.width / 2.0,
                y: boxRect.midY - glyphSize.height / 2.0 + 0.3
            )

            if isTranslating {
                NSColor.black.setFill()
                path.fill()
                if let ctx = NSGraphicsContext.current?.cgContext {
                    ctx.saveGState()
                    ctx.setBlendMode(.clear)
                    glyph.draw(at: glyphOrigin)
                    ctx.restoreGState()
                }
            } else {
                path.lineWidth = 1.35
                NSColor.black.setStroke()
                path.stroke()
                glyph.draw(at: glyphOrigin)
            }

            if let badgeAttr {
                let badgeSize = badgeAttr.size()
                let badgeOrigin = NSPoint(
                    x: keycapWidth + 2.5,
                    y: (height - badgeSize.height) / 2.0 + 0.2
                )
                badgeAttr.draw(at: badgeOrigin)
            }
            return true
        }
        image.isTemplate = true
        if let badge = languageBadge, !badge.isEmpty {
            image.accessibilityDescription = isTranslating ? "option1（\(badge)，翻译中…）" : "option1（\(badge)）"
        } else {
            image.accessibilityDescription = isTranslating ? "option1（翻译中…）" : "option1"
        }
        return image
    }
}
