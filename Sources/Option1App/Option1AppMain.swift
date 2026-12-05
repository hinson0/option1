import AppKit
import SwiftUI
import Option1Core

@main
@MainActor
final class Option1AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var lastStatusIconBusyState: Bool?
    private var hotkeyTriggerVersion: Int = 0
    private var resultPanelFocusReturnTask: Task<Void, Never>?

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
        }

        resultPanel.onRetranslate = { [weak self] text, selection, direction in
            guard let self else { throw Option1Error.networkFailure("应用已退出") }
            let config = self.viewModel.config
            let mode = self.viewModel.mode(for: selection)
            let start = Date()
            let output = try await self.translationClient.translate(
                text,
                mode: mode,
                direction: direction,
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

        let hotkeys = viewModel.config.hotkeys
        let personaHeader = NSMenuItem(
            title: "Persona 风格（\(hotkeys.persona.displayString) 原地 / \(hotkeys.popup.displayString) 浮窗）",
            action: nil,
            keyEquivalent: ""
        )
        personaHeader.isEnabled = false
        menu.addItem(personaHeader)

        for preset in PersonaPreset.allCases {
            let item = NSMenuItem(title: preset.displayName, action: #selector(selectPresetFromMenu(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = preset.rawValue
            item.state = (viewModel.config.persona.selection == .preset(preset)) ? .on : .off
            menu.addItem(item)
        }

        let customItem = NSMenuItem(title: "自定义", action: #selector(selectCustomFromMenu), keyEquivalent: "")
        customItem.target = self
        customItem.state = (viewModel.config.persona.selection == .custom) ? .on : .off
        menu.addItem(customItem)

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

    @objc private func selectPresetFromMenu(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String,
           let preset = PersonaPreset(rawValue: raw) {
            viewModel.selectPreset(preset)
        }
    }

    @objc private func selectCustomFromMenu() {
        viewModel.selectCustomPersona()
    }

    @objc private func quitAction() {
        NSApplication.shared.terminate(nil)
    }

    private func handleHotkeyTrigger(_ slot: HotkeySlot) {
        hotkeyTriggerVersion += 1
        let triggerVersion = hotkeyTriggerVersion
        let latest = viewModel.config
        let (mode, presentation): (TranslationMode, TranslationPresentation) = switch slot {
        case .colloquial:
            (latest.persona.resolvedColloquialMode, .auto)
        case .persona:
            (latest.persona.resolvedMode, .auto)
        case .popup:
            (latest.persona.resolvedMode, .resultCard)
        }

        Task { @MainActor in
            // The panel may already be hidden while focus is still returning.
            if resultPanelFocusReturnTask == nil, resultPanel.isVisible {
                if NSApp.isActive {
                    resultPanelFocusReturnTask = Task { @MainActor in
                        await resultPanel.hide(restorePreviousApp: true)
                        try? await Task.sleep(for: .milliseconds(60))
                        resultPanelFocusReturnTask = nil
                    }
                } else {
                    await resultPanel.hide(restorePreviousApp: false)
                }
            }

            await resultPanelFocusReturnTask?.value
            guard triggerVersion == hotkeyTriggerVersion else { return }
            await coordinator.trigger(mode: mode, config: latest, presentation: presentation)
        }
    }

    private func updateStatusIcon(isTranslating: Bool) {
        guard lastStatusIconBusyState != isTranslating else { return }
        guard let button = statusItem?.button else { return }
        lastStatusIconBusyState = isTranslating
        button.image = Self.makeStatusBarIcon(isTranslating: isTranslating)
    }

    private static func makeStatusBarIcon(isTranslating: Bool) -> NSImage {
        let size = NSSize(width: 24, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            let boxRect = rect.insetBy(dx: 1.0, dy: 1.5)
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
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = isTranslating ? "option1（翻译中…）" : "option1"
        return image
    }
}
