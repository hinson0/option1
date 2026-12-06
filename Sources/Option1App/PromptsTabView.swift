import SwiftUI
import Option1Core

struct PromptsTabView: View {
    @ObservedObject var viewModel: Option1ViewModel

    private var hotkeys: HotkeyConfig { viewModel.config.hotkeys }

    private let columns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Option1Card(
                header: "翻译风格预设",
                trailingText: "点选卡片编辑对应提示词；可在「快捷翻译」页为 \(hotkeys.inPlace.displayString) / \(hotkeys.popup.displayString) 分别指定风格"
            ) {
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(PersonaPreset.allCases) { preset in
                        styleCell(.preset(preset), hint: hint(for: preset))
                    }
                    styleCell(.custom, hint: "自由定制表达风格与语气")
                }
                .padding(16)
            }

            Option1Card {
                HStack {
                    Text("\(viewModel.editingStyleLabel) · 提示词")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Option1Theme.textPrimary)

                    Spacer()

                    HStack(spacing: 12) {
                        Text("已自动保存")
                            .font(.system(size: 12))
                            .foregroundStyle(Option1Theme.statusGreen)

                        if viewModel.canResetEditingPrompt {
                            Button(viewModel.editingSelection == .custom ? "清空" : "恢复默认") {
                                viewModel.resetEditingPrompt()
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Option1Theme.accentText)
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 13)
                .padding(.bottom, 10)

                Option1RowDivider()

                ZStack(alignment: .topLeading) {
                    TextEditor(
                        text: Binding(
                            get: { viewModel.editingPromptText },
                            set: { viewModel.updateEditingPromptText($0) }
                        )
                    )
                    .font(.system(size: 13))
                    .foregroundStyle(Option1Theme.textPrimary)
                    .scrollContentBackground(.hidden)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .frame(minHeight: 185)

                    if viewModel.editingPromptText.isEmpty {
                        Text("输入角色、语气与表达要求，支持多行详细描述…\n例如：像硅谷资深工程师写英文 PR 评论，简洁直接，不绕弯子")
                            .font(.system(size: 13))
                            .foregroundStyle(Option1Theme.textTertiary)
                            .padding(.horizontal, 19)
                            .padding(.vertical, 12)
                            .allowsHitTesting(false)
                    }
                }
                .background(Option1Theme.previewBackground)

                Option1RowDivider()

                HStack {
                    Text("系统仅返回译文，保留代码标识符与 URL，并自动忽略无意义的口水词与明显错别字。")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Option1Theme.textSecondary)
                    Spacer()
                    Text("\(viewModel.editingPromptText.count) 字")
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(Option1Theme.textTertiary)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
            }
        }
    }

    private func shortcutBadge(for style: ActivePersonaSelection) -> String {
        var keys: [String] = []
        if viewModel.config.persona.inPlaceSelection == style { keys.append(hotkeys.inPlace.displayString) }
        if viewModel.config.persona.popupSelection == style { keys.append(hotkeys.popup.displayString) }
        return keys.joined(separator: " · ")
    }

    private func styleCell(_ style: ActivePersonaSelection, hint: String) -> some View {
        let isSelected = viewModel.editingSelection == style
        let badge = shortcutBadge(for: style)
        return Button {
            viewModel.selectEditingStyle(style)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(style.styleLabel)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Option1Theme.textPrimary)
                    Spacer()
                    if !badge.isEmpty {
                        Text(badge)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Option1Theme.accentText)
                            .multilineTextAlignment(.trailing)
                    }
                }
                Text(hint)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Option1Theme.textSecondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isSelected ? Option1Theme.accentSoft : Option1Theme.controlBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(isSelected ? Option1Theme.accentBorder : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func hint(for preset: PersonaPreset) -> String {
        switch preset {
        case .colloquial: "地道松弛日常聊天"
        case .formal: "工作邮件与正式沟通"
        case .computerScience: "软件工程与 PR 评审"
        case .medical: "临床与医学术语"
        case .academic: "论文与严谨学术语体"
        }
    }
}
