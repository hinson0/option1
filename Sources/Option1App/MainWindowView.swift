import SwiftUI
import Option1Core

struct MainWindowView: View {
    @ObservedObject var viewModel: Option1ViewModel

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle()
                .fill(Option1Theme.divider)
                .frame(width: 1)
            detailPane
        }
        .frame(minWidth: 760, minHeight: 520)
        .background(Option1Theme.mainBackground)
        .onAppear {
            viewModel.refreshSystemState()
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Space reserved for integrated macOS traffic lights
            Spacer().frame(height: 36)

            // Brand header
            HStack(spacing: 10) {
                brandIconView
                    .frame(width: 34, height: 34)

                Text("option1")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Option1Theme.textPrimary)
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 18)

            // Navigation items
            VStack(spacing: 3) {
                ForEach(MainSidebarTab.allCases) { tab in
                    sidebarItem(tab)
                }
            }

            Spacer()

            // Bottom status anchor
            Rectangle()
                .fill(Option1Theme.divider)
                .frame(height: 1)
                .padding(.bottom, 10)

            Button {
                viewModel.selectTab(viewModel.accessibilityTrusted ? .model : .general)
            } label: {
                HStack(spacing: 0) {
                    ZStack {
                        Circle()
                            .fill(statusHealthy ? Option1Theme.statusGreenSoft : Option1Theme.statusAmberSoft)
                        Image(systemName: statusHealthy ? "checkmark" : "exclamationmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(statusHealthy ? Option1Theme.statusGreen : Option1Theme.statusAmber)
                    }
                    .frame(width: 30, height: 30)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(statusAnchorTitle)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(Option1Theme.textPrimary)
                                .lineLimit(1)
                                .layoutPriority(1)
                            if statusHealthy {
                                Text("·")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(Option1Theme.textTertiary)
                                    .fixedSize()
                                Text(viewModel.targetLanguageLabel)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(Option1Theme.textSecondary)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                            }
                        }
                        Text(viewModel.effectiveModelName)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Option1Theme.textSecondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 10)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Option1Theme.textTertiary)
                        .padding(.leading, 6)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 7)
                .contentShape(Rectangle())
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.clear)
                )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 14)
        .frame(width: 214)
        .frame(maxHeight: .infinity)
        .background(Option1Theme.sidebarBackground)
    }

    private func sidebarItem(_ tab: MainSidebarTab) -> some View {
        let isActive = viewModel.selectedTab == tab
        let isHovered = viewModel.hoveredTab == tab
        let showsUpdateBadge = tab == .general && viewModel.hasAvailableUpdate

        return Button {
            viewModel.selectTab(tab)
        } label: {
            HStack(spacing: 11) {
                Image(systemName: tab.symbolName)
                    .font(.system(size: 15, weight: .regular))
                    .frame(width: 19, alignment: .center)
                    .foregroundStyle(isActive ? Option1Theme.textPrimary : Option1Theme.textSecondary)

                Text(tab.title)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(isActive ? Option1Theme.textPrimary : Option1Theme.textSecondary)

                Spacer()

                if showsUpdateBadge {
                    Text("新版")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Option1Theme.statusGreen)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Option1Theme.statusGreenSoft))
                }
            }
            .padding(.horizontal, 11)
            .frame(height: 38)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isActive ? Option1Theme.navActive : (isHovered ? Option1Theme.navHover : Color.clear))
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(showsUpdateBadge ? "\(tab.title)，有可用新版本" : tab.title)
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .onHover { hovering in
            viewModel.hoveredTab = hovering ? tab : (viewModel.hoveredTab == tab ? nil : viewModel.hoveredTab)
        }
    }

    private var detailPane: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(viewModel.selectedTab.title)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Option1Theme.textPrimary)
                Spacer()
            }
            .padding(.horizontal, 28)
            .padding(.top, 22)
            .padding(.bottom, 12)

            ScrollView {
                Group {
                    switch viewModel.selectedTab {
                    case .quickTranslate:
                        QuickTranslateTabView(viewModel: viewModel)
                    case .languages:
                        LanguagesTabView(viewModel: viewModel)
                    case .prompts:
                        PromptsTabView(viewModel: viewModel)
                    case .model:
                        ModelTabView(viewModel: viewModel)
                    case .general:
                        GeneralTabView(viewModel: viewModel)
                    }
                }
                .padding(.horizontal, 28)
                .padding(.top, 4)
                .padding(.bottom, 28)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Option1Theme.mainBackground)
    }

    private var brandIconView: some View {
        Group {
            if let iconURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
               let nsImage = NSImage(contentsOf: iconURL) {
                Image(nsImage: nsImage)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.114, green: 0.306, blue: 0.847),
                                    Color(red: 0.043, green: 0.098, blue: 0.259)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    Text("⌥1")
                        .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                        .tracking(-0.4)
                        .foregroundStyle(Color.white)
                }
            }
        }
    }

    private var statusHealthy: Bool {
        viewModel.accessibilityTrusted && viewModel.hasEffectiveAPIKey
    }

    private var statusAnchorTitle: String {
        if !viewModel.accessibilityTrusted {
            return "需授予辅助功能"
        }
        if !viewModel.hasEffectiveAPIKey {
            return "未配置 API Key"
        }
        return "已就绪"
    }
}
