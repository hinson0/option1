import SwiftUI
import Option1Core

struct GeneralTabView: View {
    @ObservedObject var viewModel: Option1ViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Option1Card(header: "系统与权限") {
                Option1SettingRow(
                    title: "辅助功能权限",
                    subtitle: "用于无感抓取选中文本、识别只读区域与原地安全粘贴"
                ) {
                    if viewModel.accessibilityTrusted {
                        HStack(spacing: 5) {
                            Image(systemName: "checkmark.shield.fill")
                                .font(.system(size: 12))
                            Text("已授权")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(Option1Theme.statusGreen)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule().fill(Option1Theme.statusGreenSoft)
                        )
                    } else {
                        Button {
                            viewModel.requestAccessibilityPermission()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "exclamationmark.shield.fill")
                                    .font(.system(size: 12))
                                Text("前往授予权限")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .foregroundStyle(Option1Theme.statusAmber)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Option1Theme.statusAmberSoft)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                Option1RowDivider()

                Option1SettingRow(
                    title: "开机自动启动",
                    subtitle: "通过标准用户级 LaunchAgent（com.option1.app.plist）随系统静默启动"
                ) {
                    Toggle("", isOn: Binding(
                        get: { viewModel.launchAtLogin },
                        set: { viewModel.toggleLaunchAtLogin($0) }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .accessibilityLabel("开机自动启动")
                }

                Option1RowDivider()

                Option1SettingRow(
                    title: "点击菜单栏图标",
                    subtitle: "选择直接唤起独立主窗口，或弹出轻量快捷切换菜单"
                ) {
                    Picker("", selection: Binding(
                        get: { viewModel.config.ui.menuBarClickAction },
                        set: { viewModel.updateMenuBarClickAction($0) }
                    )) {
                        ForEach(MenuBarClickAction.allCases) { action in
                            Text(action.displayName).tag(action)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 148)
                    .accessibilityLabel("点击菜单栏图标行为")
                }

                Option1RowDivider()

                Option1SettingRow(
                    title: "菜单栏显示当前语种短标",
                    subtitle: "目标语言非英语时，在菜单栏图标旁显示单色短标（如 粤、日、韩），防止忘记切回"
                ) {
                    Toggle("", isOn: Binding(
                        get: { viewModel.config.ui.showMenuBarLanguageBadge },
                        set: { viewModel.updateShowMenuBarLanguageBadge($0) }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .accessibilityLabel("菜单栏显示当前语种短标")
                }
            }

            Option1Card(header: "外观与浮窗") {
                Option1SettingRow(
                    title: "界面外观",
                    subtitle: "支持深炭黑、浅色清雾或跟随 macOS 系统外观"
                ) {
                    Option1SegmentedBar(
                        items: AppAppearance.allCases,
                        selection: viewModel.config.ui.appearance,
                        title: { $0.displayName },
                        onSelect: { viewModel.updateAppearance($0) }
                    )
                }

                Option1RowDivider()

                Option1SettingRow(
                    title: "状态 HUD 出现位置",
                    subtitle: "不抢占输入焦点的极轻翻译进度药丸位置"
                ) {
                    Picker("", selection: Binding(
                        get: { viewModel.config.ui.hudPosition },
                        set: { viewModel.updateHUDPosition($0) }
                    )) {
                        ForEach(HUDPosition.allCases) { pos in
                            Text(pos.displayName).tag(pos)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 148)
                    .accessibilityLabel("状态 HUD 出现位置")
                }
            }

            Option1Card(header: "软件更新", trailingText: "当前 \(viewModel.currentVersionDisplay)") {
                Option1SettingRow(
                    title: "自动检查更新",
                    subtitle: "每 4 小时静默检查 GitHub Releases 正式版，不弹窗打断输入"
                ) {
                    Toggle("", isOn: Binding(
                        get: { viewModel.config.update.autoCheckEnabled },
                        set: { viewModel.updateAutoCheckEnabled($0) }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .accessibilityLabel("自动检查更新")
                }

                Option1RowDivider()

                updateStatusSection
            }

            if let error = viewModel.generalError {
                Option1Card {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 12))
                        Text(error)
                            .font(.system(size: 12))
                    }
                    .foregroundStyle(Option1Theme.statusAmber)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                }
            }

            // Deliberately isolated quit row
            Option1Card {
                Option1SettingRow(
                    title: "option1",
                    subtitle: "原生 SwiftUI / AppKit · 零第三方依赖 · 无 Dock 图标常驻菜单栏"
                ) {
                    Button {
                        viewModel.quit()
                    } label: {
                        Text("退出 option1")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Option1Theme.statusRed)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(Option1Theme.statusRed.opacity(0.4), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private var updateStatusSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(updatePrimaryTitle)
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(updateTitleColor)
                    Text(updateSubtitleText)
                        .font(.system(size: 12))
                        .foregroundStyle(Option1Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                updateActionButtons
            }

            if case .downloading(_, let progress) = viewModel.updateStatus {
                if let progress {
                    ProgressView(value: progress)
                        .progressViewStyle(.linear)
                        .tint(Option1Theme.accentFill)
                } else {
                    ProgressView()
                        .progressViewStyle(.linear)
                        .tint(Option1Theme.accentFill)
                }
            } else if case .verifying = viewModel.updateStatus {
                ProgressView()
                    .progressViewStyle(.linear)
                    .tint(Option1Theme.accentFill)
            } else if case .installing = viewModel.updateStatus {
                ProgressView()
                    .progressViewStyle(.linear)
                    .tint(Option1Theme.accentFill)
            }

            if let release = viewModel.availableUpdateRelease,
               !release.releaseNotes.isEmpty,
               case .available = viewModel.updateStatus {
                ScrollView {
                    Text(release.releaseNotes)
                        .font(.system(size: 12))
                        .foregroundStyle(Option1Theme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(maxHeight: 108)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Option1Theme.previewBackground)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(Option1Theme.border, lineWidth: 1)
                )
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }

    @ViewBuilder
    private var updateActionButtons: some View {
        switch viewModel.updateStatus {
        case .checking:
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                Text("检查中…")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Option1Theme.textSecondary)
            }

        case .available(let release):
            HStack(spacing: 8) {
                Button {
                    viewModel.openUpdateReleasePage(release.htmlURL)
                } label: {
                    Text("发布页")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Option1Theme.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Option1Theme.controlBackground)
                        )
                }
                .buttonStyle(.plain)

                Button {
                    viewModel.installAvailableUpdate()
                } label: {
                    Text("立即更新并重启")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Option1Theme.accentFill)
                        )
                }
                .buttonStyle(.plain)
            }

        case .downloading, .verifying, .installing:
            EmptyView()

        case .failed(_, let releaseURL, let retryRelease):
            HStack(spacing: 8) {
                Button {
                    viewModel.openUpdateReleasePage(releaseURL)
                } label: {
                    Text("打开发布页")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Option1Theme.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Option1Theme.controlBackground)
                        )
                }
                .buttonStyle(.plain)

                Button {
                    if retryRelease != nil {
                        viewModel.installAvailableUpdate()
                    } else {
                        viewModel.checkForUpdatesManually()
                    }
                } label: {
                    Text("重试")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Option1Theme.accentText)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Option1Theme.accentSoft)
                        )
                }
                .buttonStyle(.plain)
            }

        case .idle, .upToDate:
            Button {
                viewModel.checkForUpdatesManually()
            } label: {
                Text("检查更新")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Option1Theme.textPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Option1Theme.controlBackground)
                    )
            }
            .buttonStyle(.plain)
        }
    }

    private var updatePrimaryTitle: String {
        switch viewModel.updateStatus {
        case .idle:
            return "检查 GitHub Releases 新版本"
        case .checking:
            return "正在检查新版本…"
        case .upToDate:
            return "已是最新版本"
        case .available(let release):
            return "发现新版本 \(release.version.displayString)"
        case .downloading(let release, let progress):
            if let progress {
                return "正在下载 \(release.version.displayString)（\(Int(progress * 100))%）"
            }
            return "正在下载 \(release.version.displayString)…"
        case .verifying:
            return "正在校验 SHA-256 完整性…"
        case .installing:
            return "正在替换并重启应用…"
        case .failed:
            return "更新未完成"
        }
    }

    private var updateSubtitleText: String {
        switch viewModel.updateStatus {
        case .idle:
            if let lastChecked = viewModel.config.update.lastCheckDate {
                return "上次检查：\(Self.formatTimestamp(lastChecked))"
            }
            return "从 hinson0/option1 获取最新正式版与 SHA-256 校验包"
        case .checking:
            return "正在连接 GitHub Releases API…"
        case .upToDate(let checkedAt):
            return "当前 \(viewModel.currentVersionDisplay) 已是最新 · 检查于 \(Self.formatTimestamp(checkedAt))"
        case .available(let release):
            if let bytes = release.assetSizeBytes, bytes > 0 {
                let mb = Double(bytes) / 1_048_576.0
                return String(format: "%@ · %.1f MB · 自动校验 SHA-256 后原地替换重启", release.assetName, mb)
            }
            return "\(release.assetName) · 自动校验 SHA-256 后原地替换重启"
        case .downloading(let release, _):
            return "下载目标：\(release.assetName)"
        case .verifying:
            return "核对 SHA256SUMS.txt，校验失败将中止安装并保留原应用"
        case .installing:
            return "旧版本将优雅退出，替换完成后自动拉起新版本"
        case .failed(let message, _, _):
            return message
        }
    }

    private var updateTitleColor: Color {
        switch viewModel.updateStatus {
        case .available:
            return Option1Theme.accentText
        case .failed:
            return Option1Theme.statusAmber
        default:
            return Option1Theme.textPrimary
        }
    }

    private static func formatTimestamp(_ date: Date) -> String {
        date.formatted(.dateTime.month(.twoDigits).day(.twoDigits).hour().minute())
    }
}
