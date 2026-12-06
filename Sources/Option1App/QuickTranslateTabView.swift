import SwiftUI
import Option1Core

struct QuickTranslateTabView: View {
    @ObservedObject var viewModel: Option1ViewModel

    private var hotkeys: HotkeyConfig { viewModel.config.hotkeys }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            livePreviewCard
            hotkeysCard
            strategyCard
            safeguardCard
        }
    }

    private var livePreviewCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("原地翻译与浮窗对照")
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(Option1Theme.textPrimary)

                    Text("\(hotkeys.inPlace.displayString) 在输入框原地替换，只读选区可自动弹出浮卡。\(hotkeys.popup.displayString) 在浮窗对照原文和译文。两个快捷键共用目标语言，风格各自独立。")
                        .font(.system(size: 12))
                        .foregroundStyle(Option1Theme.textSecondary)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                // Mini embedded editor preview
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        Text("T   B   I   </>")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(Option1Theme.textTertiary)
                        Spacer()
                        Text(viewModel.previewDemoScene == .readOnly ? "只读网页 / PDF" : "可编辑输入框")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Option1Theme.textTertiary)
                    }
                    .padding(.bottom, 5)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(Option1Theme.divider).frame(height: 1)
                    }

                    Text(previewSampleText)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Option1Theme.textPrimary)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, minHeight: 34, alignment: .topLeading)

                    HStack {
                        Spacer()
                        HStack(spacing: 7) {
                            HStack(spacing: 2.5) {
                                ForEach([5.0, 9.0, 11.0, 8.0, 5.0], id: \.self) { h in
                                    Capsule()
                                        .fill(Option1Theme.accentText)
                                        .frame(width: 2.5, height: viewModel.previewDemoPhase == .translating ? h : 5)
                                }
                            }
                            Text(previewHUDCaption)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(Color(nsColor: Option1Theme.hudTextNS))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(
                            Capsule()
                                .fill(Color(nsColor: Option1Theme.hudBackgroundNS))
                        )
                        .overlay(
                            Capsule()
                                .stroke(Color(nsColor: Option1Theme.hudBorderNS), lineWidth: 1)
                        )
                        Spacer()
                    }
                }
                .padding(12)
                .frame(width: 280, height: 118)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Option1Theme.previewBackground)
                )
            }

            Rectangle()
                .fill(Option1Theme.divider)
                .frame(height: 1)

            HStack(spacing: 8) {
                previewDemoButton("试演原地替换", scene: .editable)
                previewDemoButton("试演只读浮卡", scene: .readOnly)
                previewDemoButton("试演浮窗对照", scene: .popup)

                Spacer(minLength: 8)

                Button {
                    viewModel.selectTab(.languages)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "globe")
                            .font(.system(size: 11))
                        Text(viewModel.targetLanguageLabel)
                            .font(.system(size: 11.5, weight: .medium))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9.5, weight: .semibold))
                    }
                    .foregroundStyle(Option1Theme.textSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Option1Theme.controlBackground.opacity(0.7))
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("当前目标语言：\(viewModel.targetLanguageLabel)，前往翻译语言设置")
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 15)
        .background(Option1Theme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: Option1Theme.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Option1Theme.cardRadius, style: .continuous)
                .stroke(Option1Theme.border, lineWidth: 1)
        )
    }

    private func previewDemoButton(_ title: String, scene: Option1ViewModel.PreviewDemoScene) -> some View {
        let isSelected = viewModel.previewDemoScene == scene
        return Button(title) {
            viewModel.triggerPreviewDemo(scene: scene)
        }
        .buttonStyle(.plain)
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(isSelected ? Option1Theme.accentText : Option1Theme.textPrimary)
        .padding(.horizontal, 11)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? Option1Theme.accentSoft : Option1Theme.controlBackground)
        )
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var previewSampleOutput: String {
        let target = viewModel.resolvedTargetLanguage
        switch target.preset {
        case .english:
            return "I'll send it right over as soon as I wrap this up."
        case .japanese:
            return "この要件、直し終わったらすぐ送るね。"
        case .korean:
            return "이거 수정 끝나자마자 바로 보내줄게."
        case .cantonese:
            return "呢个需求改完我即刻发畀你。"
        case .traditionalChinese:
            return "這個需求改完我馬上發給你。"
        case .french:
            return "Je t'envoie ça dès que j'ai fini les modifs."
        case .german:
            return "Ich schick dir das sofort, sobald ich fertig bin."
        case .spanish:
            return "En cuanto termine este cambio te lo mando."
        case .russian:
            return "Как только доделаю правки, сразу скину тебе."
        case .simplifiedChinese:
            return "这个需求改完我马上发你。"
        case nil:
            return "【\(target.displayName)】这个需求改完我马上发你。"
        }
    }

    private var previewReadOnlyInput: String {
        switch viewModel.resolvedTargetLanguage.preset {
        case .japanese:
            return "設定と状態をきれいに分離できます。"
        case .korean:
            return "설정과 상태를 깔끔하게 분리합니다."
        case .cantonese:
            return "咁样就可以将配置同状态分得好干净。"
        case .french:
            return "Cela découple proprement la configuration de l'état."
        case .german:
            return "Dies entkoppelt Konfiguration und Zustand sauber."
        case .spanish:
            return "Esto desacopla limpiamente la configuración del estado."
        case .russian:
            return "Это аккуратно отделяет конфигурацию от состояния."
        default:
            return "This cleanly decouples config from state."
        }
    }

    private var previewSampleText: String {
        switch (viewModel.previewDemoScene, viewModel.previewDemoPhase) {
        case (.editable, .ready), (.editable, .translating):
            return "这个需求改完我马上发你"
        case (.editable, .done):
            return previewSampleOutput
        case (.readOnly, .ready), (.readOnly, .translating):
            return previewReadOnlyInput
        case (.readOnly, .done):
            return "浮卡译文：这个方案把配置和状态解耦得很干净。"
        case (.popup, .ready), (.popup, .translating):
            return "这个需求改完我马上发你"
        case (.popup, .done):
            return "原文：这个需求改完我马上发你\n译文：\(previewSampleOutput)"
        }
    }

    private var previewHUDCaption: String {
        let langLabel = viewModel.targetLanguageLabel
        switch (viewModel.previewDemoScene, viewModel.previewDemoPhase) {
        case (.editable, .ready):
            return "按 \(hotkeys.inPlace.displayString) 原地直替（\(langLabel)）"
        case (.editable, .translating), (.readOnly, .translating):
            return "翻译中 · \(langLabel) · \(viewModel.inPlaceStyleLabel)"
        case (.editable, .done):
            return "已译为\(langLabel) · ⌘Z 可撤回"
        case (.readOnly, .ready):
            return "选中按 \(hotkeys.inPlace.displayString) 弹浮卡"
        case (.readOnly, .done):
            return "已弹出译文浮卡 · Esc 关闭"
        case (.popup, .ready):
            return "按 \(hotkeys.popup.displayString) 浮窗对照（\(langLabel)）"
        case (.popup, .translating):
            return "翻译中 · \(langLabel) · \(viewModel.popupStyleLabel)"
        case (.popup, .done):
            return "已显示对照译文 · 可切语种重译"
        }
    }

    private var hotkeysCard: some View {
        Option1Card(header: "全局快捷键", trailingText: "点击胶囊录键，按 Esc 取消") {
            Option1SettingRow(
                title: "原地翻译",
                subtitle: "默认 \(HotkeyBinding.defaultInPlace.displayString)。输入框直接替换原文，只读选区可自动弹出浮卡"
            ) {
                shortcutRecorder(for: .inPlace, defaultBinding: .defaultInPlace)
            }

            Option1RowDivider()

            Option1SettingRow(
                title: "浮窗对照",
                subtitle: "默认 \(HotkeyBinding.defaultPopup.displayString)。有选区翻选区，无选区翻整框，仅在浮窗查看和复制，原文保留"
            ) {
                shortcutRecorder(for: .popup, defaultBinding: .defaultPopup)
            }

            if let error = viewModel.hotkeyError {
                Option1RowDivider()
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11.5))
                    Text(error)
                        .font(.system(size: 12))
                }
                .foregroundStyle(Option1Theme.statusAmber)
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
            }
        }
    }

    private func shortcutRecorder(for slot: HotkeySlot, defaultBinding: HotkeyBinding) -> some View {
        ShortcutRecorderCapsule(
            binding: viewModel.config.hotkeys[keyPath: slot.bindingKeyPath],
            defaultBinding: defaultBinding,
            isRecording: viewModel.recordingSlot == slot,
            isHovered: viewModel.hoveredHotkeySlot == slot,
            onHoverChange: { hovering in
                if hovering {
                    viewModel.hoveredHotkeySlot = slot
                } else if viewModel.hoveredHotkeySlot == slot {
                    viewModel.hoveredHotkeySlot = nil
                }
            },
            onToggleRecording: { viewModel.toggleRecording(slot) },
            onReset: { viewModel.resetHotkey(for: slot) }
        )
    }

    private var strategyCard: some View {
        Option1Card(header: "翻译策略") {
            styleRow(
                title: "原地翻译风格",
                subtitle: "按 \(hotkeys.inPlace.displayString) 翻译时生效（默认口语化）",
                selection: Binding(
                    get: { viewModel.config.persona.inPlaceSelection },
                    set: { viewModel.selectInPlaceStyle($0) }
                )
            )

            Option1RowDivider()

            styleRow(
                title: "浮窗对照风格",
                subtitle: "按 \(hotkeys.popup.displayString) 浮窗对照时生效（默认书面）",
                selection: Binding(
                    get: { viewModel.config.persona.popupSelection },
                    set: { viewModel.selectPopupStyle($0) }
                )
            )

            Option1RowDivider()

            Option1SettingRow(
                title: "只读区域自动弹出译文浮卡",
                subtitle: "在网页、PDF 等只读区域选中文字，按 \(hotkeys.inPlace.displayString) 自动弹出浮卡查看与复制；\(hotkeys.popup.displayString) 始终弹出浮窗对照"
            ) {
                Toggle("", isOn: Binding(
                    get: { viewModel.config.translation.showCardOnReadOnly },
                    set: { viewModel.updateShowCardOnReadOnly($0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .accessibilityLabel("只读区域自动弹出译文浮卡")
            }
        }
    }

    private var safeguardCard: some View {
        Option1Card {
            Option1SettingRow(
                title: "剪贴板与防误贴守护",
                subtitle: "全程保留原剪贴板（含文本与图片）；请求期间切窗自动取消粘贴；支持目标应用 ⌘Z 撤回"
            ) {
                Text("始终开启")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Option1Theme.statusGreen)
            }
        }
    }

    private func styleRow(title: String, subtitle: String, selection: Binding<ActivePersonaSelection>) -> some View {
        Option1SettingRow(title: title, subtitle: subtitle) {
            Picker(title, selection: selection) {
                ForEach(ActivePersonaSelection.styles, id: \.self) { style in
                    Text(style.styleLabel).tag(style)
                }
            }
            .labelsHidden()
            .frame(width: 148)
            .accessibilityLabel(title)
        }
    }
}
