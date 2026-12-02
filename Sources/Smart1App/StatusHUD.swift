import AppKit
import Smart1Core

private final class NonActivatingHUDPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class StatusHUD: HUDPresenting {
    private var panel: NonActivatingHUDPanel?
    private var spinner: NSProgressIndicator?
    private var iconView: NSImageView?
    private var labelField: NSTextField?
    private var autoHideTask: Task<Void, Never>?

    var onBusyStateChange: (@MainActor (Bool) -> Void)?

    func showTranslating(label: String) async {
        autoHideTask?.cancel()
        onBusyStateChange?(true)
        ensurePanel()

        spinner?.isHidden = false
        spinner?.startAnimation(nil)
        iconView?.isHidden = true
        labelField?.stringValue = "翻译中 · \(label)"
        labelField?.textColor = .labelColor

        layoutAndShow()
    }

    func showError(_ message: String) async {
        autoHideTask?.cancel()
        onBusyStateChange?(false)
        ensurePanel()

        spinner?.stopAnimation(nil)
        spinner?.isHidden = true
        iconView?.isHidden = false
        iconView?.image = NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: "错误")
        iconView?.contentTintColor = .systemOrange
        labelField?.stringValue = message
        labelField?.textColor = .labelColor

        layoutAndShow()

        autoHideTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(2200))
            guard !Task.isCancelled else { return }
            self?.dismissPanel()
        }
    }

    func hide() async {
        autoHideTask?.cancel()
        onBusyStateChange?(false)
        dismissPanel()
    }

    private func dismissPanel() {
        spinner?.stopAnimation(nil)
        panel?.orderOut(nil)
    }

    private func ensurePanel() {
        guard panel == nil else { return }

        let panel = NonActivatingHUDPanel(
            contentRect: NSRect(x: 0, y: 0, width: 220, height: 38),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]

        let visualEffect = NSVisualEffectView()
        visualEffect.material = .hudWindow
        visualEffect.blendingMode = .behindWindow
        visualEffect.state = .active
        visualEffect.wantsLayer = true
        visualEffect.layer?.cornerRadius = 19
        visualEffect.layer?.masksToBounds = true
        visualEffect.layer?.borderWidth = 0.5
        visualEffect.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.35).cgColor

        let spinner = NSProgressIndicator()
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.translatesAutoresizingMaskIntoConstraints = false

        let iconView = NSImageView()
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.isHidden = true

        let label = NSTextField(labelWithString: "")
        label.font = NSFont.systemFont(ofSize: 13, weight: .medium)
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView(views: [spinner, iconView, label])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 8, left: 14, bottom: 8, right: 16)
        stack.translatesAutoresizingMaskIntoConstraints = false

        visualEffect.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: visualEffect.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: visualEffect.trailingAnchor),
            stack.topAnchor.constraint(equalTo: visualEffect.topAnchor),
            stack.bottomAnchor.constraint(equalTo: visualEffect.bottomAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 15),
            iconView.heightAnchor.constraint(equalToConstant: 15)
        ])

        panel.contentView = visualEffect
        self.panel = panel
        self.spinner = spinner
        self.iconView = iconView
        self.labelField = label
    }

    private func layoutAndShow() {
        guard let panel, let contentView = panel.contentView else { return }
        contentView.layoutSubtreeIfNeeded()
        let fittingSize = contentView.fittingSize
        let width = min(max(fittingSize.width, 130), 420)
        let height = max(fittingSize.height, 36)

        let screen = targetScreen()
        let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let originX = visibleFrame.midX - width / 2
        let originY = visibleFrame.minY + 96

        panel.setFrame(NSRect(x: originX, y: originY, width: width, height: height), display: true)
        panel.orderFrontRegardless()
    }

    private func targetScreen() -> NSScreen? {
        let mouseLocation = NSEvent.mouseLocation
        return NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) }) ?? NSScreen.main
    }
}
