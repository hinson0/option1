import Foundation

public enum TranslationMode: Equatable, Sendable {
    case colloquial(String? = nil)
    case persona(label: String, instruction: String)

    public var hudLabel: String {
        switch self {
        case .colloquial:
            return "口语"
        case .persona(let label, _):
            let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "自定义" : trimmed
        }
    }
}

public enum TranslationPresentation: Equatable, Sendable {
    case auto
    case resultCard
}

public enum PersonaPreset: String, CaseIterable, Codable, Identifiable, Equatable, Sendable {
    case colloquial
    case formal
    case computerScience
    case medical
    case academic

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .colloquial: "口语化"
        case .formal: "书面"
        case .computerScience: "计算机"
        case .medical: "医疗"
        case .academic: "学术"
        }
    }

    public var instruction: String {
        switch self {
        case .colloquial:
            return """
            地道、松弛的美式/英式日常聊天口语——像母语者跟朋友、伴侣、熟人发消息一样自然（不要死板教科书英语）。
            - 多用自然缩略和日常表达（如 "What'd you have for dinner?"、"Let's hit up..."、"gonna"、"no worries"、"sounds like a plan"）。
            - 简短顺口、有人味，优先口语流畅度。
            - 遇到已被英文词典或主流网络文化收录的中式热词/梗（如 no zuo no die、niubility、add oil、long time no see、people mountain people sea、you can you up、guanxi、tuhao），在符合语境和幽默感时直接自然使用，不要强行翻成干巴巴的书面语。
            """
        case .formal:
            return "正式、得体的书面及商务英语。措辞清晰礼貌、结构严谨，避免俚语和过于随意的口语缩写，适合邮件、公告与正式沟通。"
        case .computerScience:
            return "精准、简练的计算机与软件工程英文，使用地道的技术术语（架构、系统、算法、协议、代码评审），适合技术文档、PR、Issue 和开发沟通。"
        case .medical:
            return "准确、专业的临床与生物医学英文，使用规范的医学术语，表述客观严谨、清晰无歧义。"
        case .academic:
            return "严谨、达到论文发表水准的学术英文，措辞客观克制、逻辑清晰、术语规范，适合科研论文、摘要与学术交流。"
        }
    }
}

public enum Option1Error: Error, Equatable, Sendable {
    case missingAPIKey
    case missingAccessibilityPermission
    case emptyInput
    case focusChanged
    case hotkeyRegistrationFailed(String)
    case apiError(statusCode: Int, message: String)
    case networkFailure(String)
    case invalidResponse

    public var hudMessage: String {
        switch self {
        case .missingAPIKey:
            "请先在菜单栏配置 API Key"
        case .missingAccessibilityPermission:
            "请先授予辅助功能权限"
        case .emptyInput:
            "未检测到可翻译文本"
        case .focusChanged:
            "已切换窗口，已取消替换"
        case .hotkeyRegistrationFailed(let detail):
            detail.isEmpty ? "快捷键注册失败（可能存在冲突）" : detail
        case .apiError(let code, _):
            "翻译接口错误 (\(code))"
        case .networkFailure:
            "网络请求失败或超时"
        case .invalidResponse:
            "翻译接口返回格式异常"
        }
    }
}
