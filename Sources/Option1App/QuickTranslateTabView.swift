import SwiftUI
import Option1Core

struct QuickTranslateTabView: View {
    @ObservedObject var viewModel: Option1ViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            livePreviewCard
            hotkeysCard
            strategyCard
            safeguardCard
        }
    }

    private var livePreviewCard: some View {
        HStack(alignment: .center, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("原地翻译与浮窗对照")
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(Option1Theme.textPrimary)

                Text("\(viewModel.config.hotkeys.colloquial.displayString) / \(viewModel.config.hotkeys.persona.displayString) 在输入框原地替换，只读选区可自动弹出浮卡。\(viewModel.config.hotkeys.popup.displayString) 用当前 Persona 在浮窗对照原文和译文。")
                    .font(.system(size: 12))
                    .foregroundStyle(Option1Theme.textSecondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)

                previewDemoButtons
                    .padding(.top, 4)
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
                    .frame(maxWidth: .infinity, minHeight: 36, alignment: .topLeading)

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
            .frame(width: 280, height: 126)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Option1Theme.previewBackground)
            )
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background(Option1Theme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: Option1Theme.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Option1Theme.cardRadius, style: .continuous)
                .stroke(Option1Theme.border, lineWidth: 1)
        )
    }

    private var previewDemoButtons: some View {
        let editable = previewDemoButton("试演原地替换", scene: .editable)
        let readOnly = previewDemoButton("试演只读浮卡", scene: .readOnly)
        let popup = previewDemoButton("试演浮窗对照", scene: .popup)

        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                editable
                readOnly
                popup
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    editable
                    readOnly
                }
                popup
            }
            VStack(alignment: .leading, spacing: 6) {
                editable
                readOnly
                popup
            }
        }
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

    private var previewSampleText: String {
        switch (viewModel.previewDemoScene, viewModel.previewDemoPhase) {
        case (.editable, .ready), (.editable, .translating):
            return "这个需求改完我马上发你"
        case (.editable, .done):
            return "I'll send it right over as soon as I wrap this up."
        case (.readOnly, .ready), (.readOnly, .translating):
            return "This cleanly decouples config from state."
        case (.readOnly, .done):
            return "浮卡译文：这个方案把配置和状态解耦得很干净。"
        case (.popup, .ready), (.popup, .translating):
            return "我会尽快回复你。"
        case (.popup, .done):
            return "原文：我会尽快回复你。\n译文：I'll get back to you soon."
        }
    }

    private var previewHUDCaption: String {
        switch (viewModel.previewDemoScene, viewModel.previewDemoPhase) {
        case (.editable, .ready):
            return "按 \(viewModel.config.hotkeys.colloquial.displayString) 原地直替"
        case (.editable, .translating):
            return "翻译中 · 口语"
        case (.editable, .done):
            return "已原地替换 · ⌘Z 可撤回"
        case (.readOnly, .ready):
            return "选中按 \(viewModel.config.hotkeys.colloquial.displayString) 弹浮卡"
        case (.readOnly, .translating):
            return "只读选区 · 翻译中"
        case (.readOnly, .done):
            return "已弹出译文浮卡 · Esc 关闭"
        case (.popup, .ready):
            return "按 \(viewModel.config.hotkeys.popup.displayString) 浮窗对照"
        case (.popup, .translating):
            return "浮窗对照 · 翻译中"
        case (.popup, .done):
            return "已显示对照译文 · 可复制"
        }
    }

    private var hotkeysCard: some View {
        Option1Card(header: "全局快捷键", trailingText: "点击胶囊录键，按 Esc 取消") {
            Option1SettingRow(
                title: "口语模式",
                subtitle: "固定走「口语化」提示词，适合微信、Slack 与日常沟通"
            ) {
                shortcutRecorder(for: .colloquial, defaultBinding: .defaultColloquial)
            }

            Option1RowDivider()

            Option1SettingRow(
                title: "Persona 模式",
                subtitle: "按「提示词」页当前选中的专业语域或自定义风格输出"
            ) {
                shortcutRecorder(for: .persona, defaultBinding: .defaultPersona)
            }

            Option1RowDivider()

            Option1SettingRow(
                title: "浮窗对照模式",
                subtitle: "默认 \(HotkeyBinding.defaultPopup.displayString)。有选区翻选区，无选区翻整框。使用当前 Persona 风格，译文仅在浮窗查看和复制，原文保留。"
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
            Option1SettingRow(
                title: "Persona 模式当前语域",
                subtitle: "按 \(viewModel.config.hotkeys.persona.displayString) 原地翻译或 \(viewModel.config.hotkeys.popup.displayString) 浮窗对照时生效，与「提示词」页同步"
            ) {
                Picker("", selection: personaBinding) {
                    ForEach(PersonaPreset.allCases) { preset in
                        Text(preset.displayName).tag(ActivePersonaSelection.preset(preset))
                    }
                    Text("自定义").tag(ActivePersonaSelection.custom)
                }
                .labelsHidden()
                .frame(width: 148)
                .accessibilityLabel("Persona 模式当前语域")
            }

            Option1RowDivider()

            Option1SettingRow(
                title: "翻译方向",
                subtitle: "选中英文按快捷键时自动译为中文，中文译为英文；也可锁定译为英文"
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

            Option1RowDivider()

            Option1SettingRow(
                title: "只读区域自动弹出译文浮卡",
                subtitle: "在网页、PDF 等只读区域选中文字，按 \(viewModel.config.hotkeys.colloquial.displayString) 或 \(viewModel.config.hotkeys.persona.displayString) 自动弹出浮卡查看与复制"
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

    private var personaBinding: Binding<ActivePersonaSelection> {
        Binding(
            get: { viewModel.config.persona.selection },
            set: { newValue in
                switch newValue {
                case .preset(let preset):
                    viewModel.selectPreset(preset)
                case .custom:
                    viewModel.selectCustomPersona()
                }
            }
        )
    }
}
