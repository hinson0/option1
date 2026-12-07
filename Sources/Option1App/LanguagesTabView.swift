import SwiftUI
import Option1Core

struct LanguagesTabView: View {
    @ObservedObject var viewModel: Option1ViewModel
    @FocusState private var isCustomLanguageFocused: Bool

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 5)

    private var translation: TranslationBehaviorConfig {
        viewModel.config.translation
    }

    private var resolvedTarget: ResolvedTargetLanguage {
        translation.resolvedTargetLanguage
    }

    private var pairHeaderText: String {
        switch translation.direction {
        case .auto:
            return "\(translation.nativeLanguage.displayName) ↔ \(resolvedTarget.displayName)"
        case .toTarget:
            return "任意语言 → \(resolvedTarget.displayName)"
        }
    }

    private var directionSubtitle: String {
        let nativeName = translation.nativeLanguage.displayName
        let targetName = resolvedTarget.displayName
        switch translation.direction {
        case .auto:
            if resolvedTarget.isCantonese && translation.nativeLanguage.isChineseStandard {
                return "输入普通话/书面中文译为地道粤语白话；输入粤语或其他外语自动译回\(nativeName)"
            }
            return "输入\(nativeName)译为\(targetName)；输入\(targetName)或其他外语自动译回\(nativeName)"
        case .toTarget:
            return "无论输入何种语言，始终直接译为\(targetName)"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            targetLanguageCard
            nativeAndDirectionCard
        }
        .onDisappear {
            viewModel.commitCustomTargetLanguageDraft()
        }
        .onChange(of: translation.targetLanguage) { _, newValue in
            if newValue == .custom && !translation.hasNonEmptyCustomTargetLanguage {
                isCustomLanguageFocused = true
            }
        }
        .onChange(of: isCustomLanguageFocused) { _, focused in
            if !focused {
                viewModel.commitCustomTargetLanguageDraft()
            }
        }
    }

    private var targetLanguageCard: some View {
        Option1Card(header: "目标语言", trailingText: pairHeaderText) {
            VStack(alignment: .leading, spacing: 12) {
                Text("快捷键 \(viewModel.config.hotkeys.inPlace.displayString) 与 \(viewModel.config.hotkeys.popup.displayString) 共用当前目标语言；可在菜单栏一键切换，浮窗对照内支持临时切换重译。")
                    .font(.system(size: 12))
                    .foregroundStyle(Option1Theme.textSecondary)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)

                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(translation.availableTargetLanguages) { language in
                        languageTile(
                            title: language.displayName,
                            shortTag: language.shortLabel,
                            isSelected: translation.targetLanguage == .preset(language),
                            action: { viewModel.selectTargetLanguage(.preset(language)) }
                        )
                    }

                    languageTile(
                        title: "自定义",
                        shortTag: translation.hasNonEmptyCustomTargetLanguage
                            ? ResolvedTargetLanguage.makeCustomShortLabel(from: translation.customTargetLanguage)
                            : "＋",
                        isSelected: translation.targetLanguage == .custom,
                        action: {
                            viewModel.selectTargetLanguage(.custom)
                            isCustomLanguageFocused = true
                        }
                    )
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 15)

            if translation.targetLanguage == .custom {
                Option1RowDivider()

                Option1SettingRow(
                    title: "自定义目标语言",
                    subtitle: customLanguageHint
                ) {
                    TextField(
                        "如：泰语 / 四川话 / 文言文",
                        text: Binding(
                            get: { viewModel.customTargetLanguageDraft },
                            set: { viewModel.updateCustomTargetLanguageDraft($0) }
                        )
                    )
                    .onSubmit {
                        viewModel.commitCustomTargetLanguageDraft()
                    }
                    .textFieldStyle(.plain)
                    .focused($isCustomLanguageFocused)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Option1Theme.textPrimary)
                    .padding(.horizontal, 11)
                    .frame(width: 210, height: 34)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Option1Theme.previewBackground)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(
                                resolvedTarget.isCustomFallback ? Option1Theme.statusAmber.opacity(0.65) : Option1Theme.border,
                                lineWidth: 1
                            )
                    )
                    .accessibilityLabel("自定义目标语言名称")
                }
            }
        }
    }

    private var customLanguageHint: String {
        if resolvedTarget.isCustomFallback {
            return "请填写语言或方言名称；留空时将自动回退为\(resolvedTarget.displayName)"
        }
        return "已生效：按「\(resolvedTarget.displayName)」翻译（菜单栏短标：\(resolvedTarget.shortLabel)）"
    }

    private func languageTile(
        title: String,
        shortTag: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Text(title)
                    .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? Option1Theme.accentText : Option1Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)

                Text(shortTag)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(isSelected ? Option1Theme.accentText.opacity(0.85) : Option1Theme.textTertiary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .padding(.horizontal, 6)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isSelected ? Option1Theme.accentSoft : Option1Theme.controlBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(isSelected ? Option1Theme.accentBorder : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var nativeAndDirectionCard: some View {
        Option1Card(header: "母语与互译方向") {
            Option1SettingRow(
                title: "我的母语",
                subtitle: "默认简体中文；修改为其他母语时，若与目标语言冲突将自动避重"
            ) {
                Picker("", selection: Binding(
                    get: { viewModel.config.translation.nativeLanguage },
                    set: { viewModel.updateNativeLanguage($0) }
                )) {
                    ForEach(TranslationLanguage.allCases) { language in
                        Text(language.displayName).tag(language)
                    }
                }
                .labelsHidden()
                .frame(width: 148)
                .accessibilityLabel("我的母语")
            }

            Option1RowDivider()

            Option1SettingRow(
                title: "翻译方向",
                subtitle: directionSubtitle
            ) {
                Picker("", selection: Binding(
                    get: { viewModel.config.translation.direction },
                    set: { viewModel.updateDirection($0) }
                )) {
                    ForEach(TranslationDirection.allCases) { dir in
                        Text(dir.displayName).tag(dir)
                    }
                }
                .labelsHidden()
                .frame(width: 148)
                .accessibilityLabel("翻译方向")
            }
        }
    }
}
