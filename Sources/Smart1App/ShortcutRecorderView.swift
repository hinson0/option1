import SwiftUI
import Smart1Core

struct ShortcutRecorderButton: View {
    let binding: HotkeyBinding
    let isRecording: Bool
    let onToggleRecording: () -> Void

    var body: some View {
        Button(action: onToggleRecording) {
            Text(isRecording ? "请按组合键… (Esc 取消)" : binding.displayString)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(isRecording ? Color.accentColor : Color.primary)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .frame(minWidth: 72)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isRecording ? Color.accentColor.opacity(0.12) : Color(nsColor: .controlBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(isRecording ? Color.accentColor : Color(nsColor: .separatorColor), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}
