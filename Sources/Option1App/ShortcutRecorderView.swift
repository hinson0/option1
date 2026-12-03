import SwiftUI
import Option1Core

struct ShortcutRecorderCapsule: View {
    let binding: HotkeyBinding
    let defaultBinding: HotkeyBinding
    let isRecording: Bool
    let isHovered: Bool
    let onHoverChange: (Bool) -> Void
    let onToggleRecording: () -> Void
    let onReset: () -> Void

    private var formattedBinding: String {
        var parts: [String] = []
        if binding.modifiers.contains(.control) { parts.append("⌃") }
        if binding.modifiers.contains(.option)  { parts.append("⌥") }
        if binding.modifiers.contains(.shift)   { parts.append("⇧") }
        if binding.modifiers.contains(.command) { parts.append("⌘") }
        parts.append(HotkeyBinding.keyDisplayName(for: binding.keyCode))
        return parts.joined(separator: " + ")
    }

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onToggleRecording) {
                HStack {
                    Text(isRecording ? "请按组合键… (Esc 取消)" : formattedBinding)
                        .font(.system(size: 12.5, weight: .medium, design: isRecording ? .default : .monospaced))
                        .foregroundStyle(isRecording ? Option1Theme.accentText : Option1Theme.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if !isRecording {
                Button(action: onReset) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(binding == defaultBinding ? Option1Theme.textTertiary.opacity(0.6) : Option1Theme.textSecondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(binding == defaultBinding)
                .help("恢复默认 \(defaultBinding.displayString)")
                .accessibilityLabel("恢复默认快捷键 \(defaultBinding.displayString)")
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .frame(width: 210, height: 34)
        .background(
            RoundedRectangle(cornerRadius: Option1Theme.controlRadius, style: .continuous)
                .fill(isRecording ? Option1Theme.accentSoft : (isHovered ? Option1Theme.controlHover : Option1Theme.controlBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: Option1Theme.controlRadius, style: .continuous)
                .stroke(isRecording ? Option1Theme.accentBorder : Color.clear, lineWidth: 1)
        )
        .onHover { hovering in
            onHoverChange(hovering)
        }
    }
}
