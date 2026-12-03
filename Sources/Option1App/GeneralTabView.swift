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
}
