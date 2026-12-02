import AppKit
import SwiftUI
import Smart1Core

@main
@MainActor
final class Smart1AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?

    private let configStore = ConfigStore()
    private let hotkeyManager = HotkeyManager()
    private let launchAtLoginManager = LaunchAtLoginManager()
    private let statusHUD = StatusHUD()
    private let clipboardManager = SystemClipboardManager()
    private let textInteractor = SystemTextInteractor()
    private let translationClient = TranslationClient()
    private lazy var coordinator = TranslationCoordinator(
        textInteractor: textInteractor,
        clipboard: clipboardManager,
        translator: translationClient,
        hud: statusHUD
    )
    private lazy var viewModel = Smart1ViewModel(
        configStore: configStore,
        hotkeyManager: hotkeyManager,
        launchAtLoginManager: launchAtLoginManager,
        translationClient: translationClient,
        onQuit: { NSApplication.shared.terminate(nil) }
    )

    static func main() {
        let app = NSApplication.shared
        let delegate = Smart1AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        installStandardEditMenu()

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.target = self
            button.action = #selector(togglePopover(_:))
        }
        self.statusItem = item
        updateStatusIcon(isTranslating: false)

        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        let hostingController = NSHostingController(rootView: PopoverView(viewModel: viewModel))
        hostingController.sizingOptions = .preferredContentSize
        popover.contentViewController = hostingController
        self.popover = popover

        statusHUD.onBusyStateChange = { [weak self] isBusy in
            self?.updateStatusIcon(isTranslating: isBusy)
        }

        hotkeyManager.onTrigger = { [weak self] slot in
            self?.handleHotkeyTrigger(slot)
        }

        do {
            try hotkeyManager.apply(viewModel.config.hotkeys)
        } catch let error as Smart1Error {
            viewModel.hotkeyError = error.hudMessage
            Task { await statusHUD.showError(error.hudMessage) }
        } catch {
            Task { await statusHUD.showError("快捷键注册失败") }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotkeyManager.unregisterAll()
    }

    func popoverDidClose(_ notification: Notification) {
        viewModel.endRecording()
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let popover, let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            viewModel.refreshSystemState()
            NSApp.activate(ignoringOtherApps: true)
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    private func handleHotkeyTrigger(_ slot: HotkeySlot) {
        let latest = viewModel.config
        let mode: TranslationMode
        switch slot {
        case .colloquial:
            mode = latest.persona.resolvedColloquialMode
        case .persona:
            mode = latest.persona.resolvedMode
        }

        Task {
            await coordinator.trigger(mode: mode, config: latest)
        }
    }

    private func installStandardEditMenu() {
        let mainMenu = NSMenu()
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")

        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redoItem = NSMenuItem(title: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        redoItem.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(redoItem)
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")

        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)
        NSApp.mainMenu = mainMenu
    }

    private func updateStatusIcon(isTranslating: Bool) {
        guard let button = statusItem?.button else { return }
        let symbolName = isTranslating ? "ellipsis.bubble.fill" : "character.bubble"
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "smart1")
        image?.isTemplate = true
        button.image = image
        button.toolTip = isTranslating ? "smart1（翻译中…）" : "smart1"
    }
}
