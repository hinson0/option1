import AppKit
import SwiftUI
import Option1Core

@MainActor
final class MainWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private let viewModel: Option1ViewModel

    init(viewModel: Option1ViewModel) {
        self.viewModel = viewModel
        super.init()
    }

    var isVisible: Bool {
        window?.isVisible ?? false
    }

    func showAndActivate(tab: MainSidebarTab? = nil) {
        if let tab {
            viewModel.selectTab(tab)
        }
        viewModel.refreshSystemState()
        viewModel.setMainWindowVisible(true)
        Option1Theme.applyApplicationAppearance(viewModel.config.ui.appearance)

        let window = ensureWindow()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func hide() {
        viewModel.endRecording()
        viewModel.revealAPIKey = false
        viewModel.setMainWindowVisible(false)
        window?.orderOut(nil)
    }

    func toggle() {
        if let window, window.isVisible, NSApp.isActive {
            hide()
        } else {
            showAndActivate()
        }
    }

    private func ensureWindow() -> NSWindow {
        if let window {
            return window
        }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 840, height: 590),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "option1"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 760, height: 520)
        window.center()
        window.setFrameAutosaveName("Option1MainWindow")
        window.delegate = self

        let hosting = NSHostingController(rootView: MainWindowView(viewModel: viewModel))
        window.contentViewController = hosting
        self.window = window
        return window
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        viewModel.endRecording()
        viewModel.revealAPIKey = false
        viewModel.setMainWindowVisible(false)
        sender.orderOut(nil)
        return false
    }

    func windowDidBecomeKey(_ notification: Notification) {
        viewModel.refreshSystemState()
    }

    func windowDidMiniaturize(_ notification: Notification) {
        viewModel.setMainWindowVisible(false)
    }

    func windowDidDeminiaturize(_ notification: Notification) {
        viewModel.refreshSystemState()
        viewModel.setMainWindowVisible(true)
    }

    func windowDidResignKey(_ notification: Notification) {
        viewModel.endRecording()
        viewModel.revealAPIKey = false
    }
}
