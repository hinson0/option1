import AppKit
import Option1Core

private final class NonActivatingHUDPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private final class WaveformIndicatorView: NSView {
    private var barLayers: [CALayer] = []
    private let baseHeights: [CGFloat] = [5, 9, 12, 8, 5]

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        setupBars()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: 24, height: 14)
    }

    private func setupBars() {
        let barWidth: CGFloat = 2.6
        let spacing: CGFloat = 2.6
        for index in 0..<baseHeights.count {
            let layer = CALayer()
            layer.backgroundColor = Option1Theme.hudAccentNS.cgColor
            layer.cornerRadius = barWidth / 2
            let h = baseHeights[index]
            layer.frame = CGRect(
                x: CGFloat(index) * (barWidth + spacing),
                y: (14 - h) / 2,
                width: barWidth,
                height: h
            )
            self.layer?.addSublayer(layer)
            barLayers.append(layer)
        }
    }

    func startAnimating() {
        stopAnimating()
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            return
        }
        for (index, layer) in barLayers.enumerated() {
            let anim = CABasicAnimation(keyPath: "transform.scale.y")
            anim.fromValue = 0.48
            anim.toValue = 1.25
            anim.duration = 0.42
            anim.autoreverses = true
            anim.repeatCount = .infinity
            anim.beginTime = CACurrentMediaTime() + Double(index) * 0.08
            anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(anim, forKey: "pulse")
        }
    }

    func stopAnimating() {
        for layer in barLayers {
            layer.removeAllAnimations()
        }
    }
}

@MainActor
final class StatusHUD: HUDPresenting {
    private var panel: NonActivatingHUDPanel?
    private var waveformView: WaveformIndicatorView?
    private var iconView: NSImageView?
    private var labelField: NSTextField?
    private var autoHideTask: Task<Void, Never>?

    var position: HUDPosition = .bottomCenter
    var onBusyStateChange: (@MainActor (Bool) -> Void)?

    func showTranslating(label: String) async {
        autoHideTask?.cancel()
        onBusyStateChange?(true)
        ensurePanel()

        waveformView?.isHidden = false
        waveformView?.startAnimating()
        iconView?.isHidden = true
        labelField?.stringValue = "翻译中 · \(label)"
        labelField?.textColor = Option1Theme.hudTextNS

        layoutAndShow()
    }

    func showError(_ message: String) async {
        autoHideTask?.cancel()
        onBusyStateChange?(false)
        ensurePanel()

        waveformView?.stopAnimating()
        waveformView?.isHidden = true
        iconView?.isHidden = false
        iconView?.image = NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: "错误")
        iconView?.contentTintColor = .systemOrange
        labelField?.stringValue = message
        labelField?.textColor = Option1Theme.hudTextNS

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
        waveformView?.stopAnimating()
        panel?.orderOut(nil)
    }

    private func ensurePanel() {
        guard panel == nil else { return }

        let panel = NonActivatingHUDPanel(
            contentRect: NSRect(x: 0, y: 0, width: 220, height: 36),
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

        let container = NSView()
        container.wantsLayer = true
        container.layer?.backgroundColor = Option1Theme.hudBackgroundNS.cgColor
        container.layer?.cornerRadius = 18
        container.layer?.masksToBounds = true
        container.layer?.borderWidth = 1
        container.layer?.borderColor = Option1Theme.hudBorderNS.cgColor

        let waveform = WaveformIndicatorView(frame: NSRect(x: 0, y: 0, width: 24, height: 14))
        waveform.translatesAutoresizingMaskIntoConstraints = false

        let iconView = NSImageView()
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.isHidden = true

        let label = NSTextField(labelWithString: "")
        label.font = NSFont.systemFont(ofSize: 12.5, weight: .medium)
        label.textColor = Option1Theme.hudTextNS
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView(views: [waveform, iconView, label])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 9
        stack.edgeInsets = NSEdgeInsets(top: 8, left: 15, bottom: 8, right: 17)
        stack.translatesAutoresizingMaskIntoConstraints = false

        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            stack.topAnchor.constraint(equalTo: container.topAnchor),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            waveform.widthAnchor.constraint(equalToConstant: 24),
            waveform.heightAnchor.constraint(equalToConstant: 14),
            iconView.widthAnchor.constraint(equalToConstant: 15),
            iconView.heightAnchor.constraint(equalToConstant: 15)
        ])

        panel.contentView = container
        self.panel = panel
        self.waveformView = waveform
        self.iconView = iconView
        self.labelField = label
    }

    private func layoutAndShow() {
        guard let panel, let contentView = panel.contentView else { return }
        contentView.layoutSubtreeIfNeeded()
        let fittingSize = contentView.fittingSize
        let width = min(max(fittingSize.width, 136), 440)
        let height = max(fittingSize.height, 36)

        let mouse = NSEvent.mouseLocation
        let screen = targetScreen(for: mouse)
        let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let margin: CGFloat = 14

        let originX: CGFloat
        let originY: CGFloat
        switch position {
        case .bottomCenter:
            originX = visibleFrame.midX - width / 2
            originY = visibleFrame.minY + 96
        case .nearCursor:
            originX = min(max(mouse.x - width / 2, visibleFrame.minX + margin), visibleFrame.maxX - width - margin)
            let preferredY = mouse.y + 22
            if preferredY + height + margin <= visibleFrame.maxY {
                originY = preferredY
            } else {
                originY = max(mouse.y - height - 22, visibleFrame.minY + margin)
            }
        }

        panel.setFrame(NSRect(x: originX, y: originY, width: width, height: height), display: true)
        panel.orderFrontRegardless()
    }

    private func targetScreen(for mouseLocation: NSPoint) -> NSScreen? {
        NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) }) ?? NSScreen.main
    }
}
