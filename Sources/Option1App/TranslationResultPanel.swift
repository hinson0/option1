import AppKit
import SwiftUI
import Option1Core

private final class FloatingResultPanelWindow: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class TranslationResultCardState: ObservableObject {
    @Published var sourceText: String = ""
    @Published var translatedText: String = ""
    @Published var hotkeyDisplay: String = "⌥1"
    @Published var cardTitle: String = "只读选区译文"
    @Published var selectedSelection: ActivePersonaSelection = .preset(.colloquial)
    @Published var modelName: String = APIConfig.defaultModel
    @Published var elapsedSeconds: TimeInterval = 0
    @Published var direction: TranslationDirection = .auto
    @Published var isRetranslating: Bool = false
    @Published var errorMessage: String?
    @Published var didCopy: Bool = false
}

@MainActor
final class TranslationResultPanel: ResultCardPresenting {
    private var panel: FloatingResultPanelWindow?
    private let state = TranslationResultCardState()
    private var globalClickMonitor: Any?
    private var localClickMonitor: Any?
    private var localKeyMonitor: Any?
    private var globalKeyMonitor: Any?
    private var retranslateTask: Task<Void, Never>?
    private var copyFeedbackTask: Task<Void, Never>?

    var onRetranslate: (@MainActor (_ text: String, _ selection: ActivePersonaSelection, _ direction: TranslationDirection) async throws -> (String, TimeInterval, String))?

    func showResult(_ payload: TranslationCardPayload) async {
        retranslateTask?.cancel()
        copyFeedbackTask?.cancel()

        state.sourceText = payload.sourceText
        state.translatedText = payload.translatedText
        state.hotkeyDisplay = payload.hotkeyDisplay
        state.cardTitle = payload.presentation == .resultCard ? "浮窗对照译文" : "只读选区译文"
        state.modelName = payload.modelName
        state.elapsedSeconds = payload.elapsedSeconds
        state.direction = payload.direction
        state.isRetranslating = false
        state.errorMessage = nil
        state.didCopy = false
        state.selectedSelection = selectionFromMode(payload.mode)

        ensurePanel()
        positionNearMouseAndShow()
        installDismissMonitors()
    }

    var isVisible: Bool {
        panel?.isVisible ?? false
    }

    func hide() async {
        await hide(restorePreviousApp: false)
    }

    func hide(restorePreviousApp: Bool) async {
        retranslateTask?.cancel()
        copyFeedbackTask?.cancel()
        removeMonitors()
        panel?.orderOut(nil)
    }

    private func selectionFromMode(_ mode: TranslationMode) -> ActivePersonaSelection {
        switch mode {
        case .colloquial:
            return .preset(.colloquial)
        case .persona(let label, _):
            if let preset = PersonaPreset.allCases.first(where: { $0.displayName == label }) {
                return .preset(preset)
            }
            return .custom
        }
    }

    private func ensurePanel() {
        guard panel == nil else { return }

        let panel = FloatingResultPanelWindow(
            contentRect: NSRect(x: 0, y: 0, width: 412, height: 220),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]

        let rootView = TranslationResultCardView(
            state: state,
            onSelectPersona: { [weak self] selection in
                self?.triggerRetranslate(selection: selection)
            },
            onCopy: { [weak self] in
                self?.copyTranslatedText()
            },
            onClose: { [weak self] in
                Task { await self?.hide() }
            }
        )
        let hosting = NSHostingController(rootView: rootView)
        hosting.sizingOptions = .preferredContentSize
        panel.contentViewController = hosting
        self.panel = panel
    }

    private func positionNearMouseAndShow() {
        guard let panel, let contentView = panel.contentView else { return }
        contentView.layoutSubtreeIfNeeded()
        let fitting = contentView.fittingSize
        let width: CGFloat = 412
        let height = min(max(fitting.height, 168), 420)

        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let margin: CGFloat = 14

        var originX = mouse.x - width * 0.25
        originX = min(max(originX, visible.minX + margin), visible.maxX - width - margin)

        var originY = mouse.y - height - 18
        if originY < visible.minY + margin {
            originY = mouse.y + 18
        }
        originY = min(max(originY, visible.minY + margin), visible.maxY - height - margin)

        panel.setFrame(NSRect(x: originX, y: originY, width: width, height: height), display: true)
        panel.orderFrontRegardless()
    }

    private func triggerRetranslate(selection: ActivePersonaSelection) {
        guard let onRetranslate else { return }
        retranslateTask?.cancel()
        state.selectedSelection = selection
        state.isRetranslating = true
        state.errorMessage = nil
        state.didCopy = false

        let text = state.sourceText
        let direction = state.direction
        retranslateTask = Task { [weak self] in
            guard let self else { return }
            do {
                let (translated, elapsed, model) = try await onRetranslate(text, selection, direction)
                guard !Task.isCancelled else { return }
                self.state.translatedText = translated
                self.state.elapsedSeconds = elapsed
                self.state.modelName = model
                self.state.isRetranslating = false
                self.state.errorMessage = nil
                Task { @MainActor [weak self] in
                    await Task.yield()
                    self?.resizeKeepingTopEdge()
                }
            } catch is CancellationError {
                return
            } catch let error as Option1Error {
                self.state.isRetranslating = false
                self.state.errorMessage = error.hudMessage
            } catch {
                self.state.isRetranslating = false
                self.state.errorMessage = error.localizedDescription
            }
        }
    }

    private func resizeKeepingTopEdge() {
        guard let panel, let contentView = panel.contentView else { return }
        contentView.layoutSubtreeIfNeeded()
        let oldFrame = panel.frame
        let newHeight = min(max(contentView.fittingSize.height, 168), 420)
        let screen = panel.screen ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let margin: CGFloat = 14
        let rawOriginY = oldFrame.maxY - newHeight
        let clampedOriginY = min(max(rawOriginY, visible.minY + margin), visible.maxY - newHeight - margin)
        panel.setFrame(NSRect(x: oldFrame.minX, y: clampedOriginY, width: oldFrame.width, height: newHeight), display: true)
    }

    private func copyTranslatedText() {
        guard !state.translatedText.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(state.translatedText, forType: .string)
        state.didCopy = true
        copyFeedbackTask?.cancel()
        copyFeedbackTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1200))
            guard !Task.isCancelled else { return }
            self?.state.didCopy = false
        }
    }

    private func installDismissMonitors() {
        removeMonitors()

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { // Esc
                Task { @MainActor in await self?.hide() }
                return nil
            }
            return event
        }

        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { // Esc
                Task { @MainActor in
                    guard let self, self.isVisible else { return }
                    await self.hide()
                }
            }
        }

        localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, let panel = self.panel, panel.isVisible else { return event }
            if let windowLevel = event.window?.level.rawValue,
               windowLevel >= NSWindow.Level.popUpMenu.rawValue {
                return event
            }
            if !panel.frame.contains(NSEvent.mouseLocation) {
                Task { @MainActor in await self.hide() }
            }
            return event
        }

        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                guard let self, let panel = self.panel, panel.isVisible else { return }
                let mouse = NSEvent.mouseLocation
                if !panel.frame.contains(mouse), !self.isPointInsidePopUpMenuWindow(mouse) {
                    await self.hide()
                }
            }
        }
    }

    private func isPointInsidePopUpMenuWindow(_ point: NSPoint) -> Bool {
        NSApp.windows.contains { window in
            window.isVisible
                && window.level.rawValue >= NSWindow.Level.popUpMenu.rawValue
                && window.frame.contains(point)
        }
    }

    private func removeMonitors() {
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
        if let globalKeyMonitor {
            NSEvent.removeMonitor(globalKeyMonitor)
            self.globalKeyMonitor = nil
        }
        if let localClickMonitor {
            NSEvent.removeMonitor(localClickMonitor)
            self.localClickMonitor = nil
        }
        if let globalClickMonitor {
            NSEvent.removeMonitor(globalClickMonitor)
            self.globalClickMonitor = nil
        }
    }
}

private struct TranslationResultCardView: View {
    @ObservedObject var state: TranslationResultCardState
    let onSelectPersona: (ActivePersonaSelection) -> Void
    let onCopy: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack(spacing: 8) {
                Text(state.hotkeyDisplay)
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(Option1Theme.accentText)

                Text(state.cardTitle)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Option1Theme.textPrimary)

                Menu {
                    ForEach(PersonaPreset.allCases) { preset in
                        Button(preset.displayName) {
                            onSelectPersona(.preset(preset))
                        }
                    }
                    Divider()
                    Button("自定义") {
                        onSelectPersona(.custom)
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(activeLabel)
                            .font(.system(size: 11.5, weight: .medium))
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundStyle(Option1Theme.textPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Option1Theme.controlBackground)
                    )
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                Spacer()

                Button(action: onClose) {
                    Text("Esc")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(Option1Theme.textSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Option1Theme.controlBackground)
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 11)

            Divider().overlay(Option1Theme.divider)

            // Body
            VStack(alignment: .leading, spacing: 10) {
                if state.isRetranslating {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text("正在按「\(activeLabel)」重新翻译…")
                            .font(.system(size: 13))
                            .foregroundStyle(Option1Theme.textSecondary)
                    }
                    .padding(.vertical, 6)
                } else if let error = state.errorMessage {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(Option1Theme.statusAmber)
                } else {
                    ScrollView {
                        Text(state.translatedText)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Option1Theme.textPrimary)
                            .lineSpacing(4)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 168)
                }

                Divider().overlay(Option1Theme.divider)

                Text("原文：\(state.sourceText)")
                    .font(.system(size: 12))
                    .foregroundStyle(Option1Theme.textSecondary)
                    .lineLimit(2)
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)

            // Footer
            HStack {
                Text(String(format: "%.2fs · %@", state.elapsedSeconds, state.modelName))
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(Option1Theme.textTertiary)

                Spacer()

                Button(action: onCopy) {
                    HStack(spacing: 5) {
                        Image(systemName: state.didCopy ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 11, weight: .semibold))
                        Text(state.didCopy ? "已复制" : "复制译文")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(state.didCopy ? Option1Theme.statusGreenFill : Option1Theme.accentFill)
                    )
                }
                .buttonStyle(.plain)
                .disabled(state.isRetranslating || state.translatedText.isEmpty)
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 10)
            .background(Option1Theme.previewBackground)
        }
        .frame(width: 412)
        .background(Option1Theme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Option1Theme.borderStrong, lineWidth: 1)
        )
    }

    private var activeLabel: String {
        switch state.selectedSelection {
        case .preset(let preset):
            return preset.displayName
        case .custom:
            return "自定义"
        }
    }
}
