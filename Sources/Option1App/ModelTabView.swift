import SwiftUI
import Option1Core

struct ModelTabView: View {
    @ObservedObject var viewModel: Option1ViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Option1Card {
                HStack {
                    Text("服务商与接口")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Option1Theme.textPrimary)
                    Spacer()
                    Option1SegmentedBar(
                        items: ModelProviderPreset.allCases,
                        selection: viewModel.activeProviderPreset,
                        title: { $0.title },
                        onSelect: { viewModel.applyProviderPreset($0) }
                    )
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 11)

                Option1RowDivider()

                VStack(alignment: .leading, spacing: 14) {
                    // API Key
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("API Key")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Option1Theme.textSecondary)
                            Spacer()
                            if viewModel.usingEnvAPIKey {
                                Text("已读取环境变量 DEEPSEEK_API_KEY")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(Option1Theme.statusGreen)
                            } else {
                                Text("留空自动读取 DEEPSEEK_API_KEY")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(Option1Theme.textTertiary)
                            }
                        }

                        HStack(spacing: 8) {
                            Group {
                                if viewModel.revealAPIKey {
                                    TextField("sk-...", text: Binding(
                                        get: { viewModel.config.api.apiKey },
                                        set: { viewModel.updateAPIKey($0) }
                                    ))
                                } else {
                                    SecureField("sk-...", text: Binding(
                                        get: { viewModel.config.api.apiKey },
                                        set: { viewModel.updateAPIKey($0) }
                                    ))
                                }
                            }
                            .textFieldStyle(.plain)
                            .font(.system(size: 12.5, design: .monospaced))
                            .foregroundStyle(Option1Theme.textPrimary)

                            Button {
                                viewModel.revealAPIKey.toggle()
                            } label: {
                                Image(systemName: viewModel.revealAPIKey ? "eye.slash" : "eye")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Option1Theme.textSecondary)
                            }
                            .buttonStyle(.plain)
                            .help(viewModel.revealAPIKey ? "隐藏密钥" : "显示密钥")
                            .accessibilityLabel(viewModel.revealAPIKey ? "隐藏 API Key" : "显示 API Key")
                        }
                        .padding(.horizontal, 11)
                        .frame(height: 34)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Option1Theme.previewBackground)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(Option1Theme.border, lineWidth: 1)
                        )
                    }

                    // Base URL
                    fieldRow(
                        label: "Base URL",
                        placeholder: APIConfig.defaultBaseURL,
                        text: Binding(
                            get: { viewModel.config.api.baseURL },
                            set: { viewModel.updateBaseURL($0) }
                        )
                    )

                    // Model
                    fieldRow(
                        label: "Model",
                        placeholder: APIConfig.defaultModel,
                        text: Binding(
                            get: { viewModel.config.api.model },
                            set: { viewModel.updateModel($0) }
                        )
                    )
                }
                .padding(18)
            }

            Option1Card {
                Option1SettingRow(
                    title: "连通性测试",
                    subtitle: connectionSubtitle
                ) {
                    Button {
                        viewModel.testConnection()
                    } label: {
                        Text(viewModel.connectionStatus == .testing ? "测试中…" : "测试连接")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Option1Theme.accentFill)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.connectionStatus == .testing)
                }

                if case .success(let msg) = viewModel.connectionStatus {
                    Option1RowDivider()
                    Text(msg)
                        .font(.system(size: 12))
                        .foregroundStyle(Option1Theme.statusGreen)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                } else if case .failure(let msg) = viewModel.connectionStatus {
                    Option1RowDivider()
                    Text(msg)
                        .font(.system(size: 12))
                        .foregroundStyle(Option1Theme.statusAmber)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                }

                Option1RowDivider()

                Option1SettingRow(
                    title: "本地私有配置",
                    subtitle: "仅存于本机 ~/.option1/config.json（自动兼容迁移旧 ~/.smart1 配置），绝不上传云端"
                ) {
                    Text("0600")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Option1Theme.textTertiary)
                }
            }
        }
    }

    private var connectionSubtitle: String {
        switch viewModel.connectionStatus {
        case .idle:
            return "发送一句简短中文测试端到端翻译耗时与密钥有效性"
        case .testing:
            return "正在请求 \(viewModel.effectiveModelName)…"
        case .success:
            return "连接验证通过"
        case .failure:
            return "连接验证失败，请检查密钥或 Base URL"
        }
    }

    private func fieldRow(label: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Option1Theme.textSecondary)

            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5, design: .monospaced))
                .foregroundStyle(Option1Theme.textPrimary)
                .padding(.horizontal, 11)
                .frame(height: 34)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Option1Theme.previewBackground)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Option1Theme.border, lineWidth: 1)
                )
        }
    }
}
