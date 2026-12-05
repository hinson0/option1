import SwiftUI
import Option1Core

struct PromptsTabView: View {
    @ObservedObject var viewModel: Option1ViewModel

    private let columns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Option1Card(
                header: "Persona 角色预设",
                trailingText: "当前风格同时用于 \(viewModel.config.hotkeys.persona.displayString) 原地翻译和 \(viewModel.config.hotkeys.popup.displayString) 浮窗对照"
            ) {
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(PersonaPreset.allCases) { preset in
                        let selected = viewModel.config.persona.selection == .preset(preset)
                        personaCell(
                            title: preset.displayName,
                            hint: hint(for: preset),
                            isSelected: selected
                        ) {
                            viewModel.selectPreset(preset)
                        }
                    }
                    personaCell(
                        title: "自定义",
                        hint: "自由定制人设与语气",
                        isSelected: viewModel.config.persona.selection == .custom
                    ) {
                        viewModel.selectCustomPersona()
                    }
                }
                .padding(16)
            }

            Option1Card {
                HStack {
                    Text("\(viewModel.activePersonaLabel) · 提示词")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Option1Theme.textPrimary)

                    Spacer()

                    HStack(spacing: 12) {
                        Text("已自动保存")
                            .font(.system(size: 12))
                            .foregroundStyle(Option1Theme.statusGreen)

                        if viewModel.config.persona.canResetActivePrompt {
                            Button(viewModel.config.persona.selection == .custom ? "清空" : "恢复默认") {
                                viewModel.resetActivePrompt()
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
                            get: { viewModel.config.persona.activeEditorText },
                            set: { viewModel.updateActivePromptText($0) }
                        )
                    )
                    .font(.system(size: 13))
                    .foregroundStyle(Option1Theme.textPrimary)
                    .scrollContentBackground(.hidden)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .frame(minHeight: 185)

                    if viewModel.config.persona.activeEditorText.isEmpty {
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
                    Text("系统仅返回译文，保留代码标识符与 URL。\(viewModel.config.hotkeys.colloquial.displayString) 固定使用「口语化」提示词，\(personaShortcuts) 使用当前风格。")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Option1Theme.textSecondary)
                    Spacer()
                    Text("\(viewModel.config.persona.activeEditorText.count) 字")
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(Option1Theme.textTertiary)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
            }
        }
    }

    private var personaShortcuts: String {
        "\(viewModel.config.hotkeys.persona.displayString) / \(viewModel.config.hotkeys.popup.displayString)"
    }

    private func personaCell(
        title: String,
        hint: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Option1Theme.textPrimary)
                    Spacer()
                    if isSelected {
                        Text("\(personaShortcuts) 生效")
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
