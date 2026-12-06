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
            地道、松弛的日常聊天口语——像母语者跟朋友、伴侣、熟人发消息一样自然（不要死板教科书腔）。
            - 多用自然简短的日常表达与语气词，优先口语流畅度和人味。
            - 译为英语时，遇到已被英文词典或主流网络文化收录的中式热词/梗（如 no zuo no die、niubility、add oil、long time no see、people mountain people sea、you can you up、guanxi、tuhao），在符合语境和幽默感时直接自然使用，不要强行翻成干巴巴的书面语。
            """
        case .formal:
            return "正式、得体的书面及商务表达。措辞清晰礼貌、结构严谨，避免俚语和过于随意的口语缩写，适合邮件、公告与正式沟通。"
        case .computerScience:
            return "精准、简练的计算机与软件工程专业表达，使用地道的技术术语（架构、系统、算法、协议、代码评审），适合技术文档、PR、Issue 和开发沟通。"
        case .medical:
            return "准确、专业的临床与生物医学表达，使用规范的医学术语，表述客观严谨、清晰无歧义。"
        case .academic:
            return "严谨、达到论文发表水准的学术表达，措辞客观克制、逻辑清晰、术语规范，适合科研论文、摘要与学术交流。"
        }
    }
}

public enum TranslationLanguage: String, CaseIterable, Codable, Identifiable, Equatable, Hashable, Sendable {
    case english
    case japanese
    case korean
    case cantonese
    case traditionalChinese
    case french
    case german
    case spanish
    case russian
    case simplifiedChinese

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .english: "英语"
        case .japanese: "日语"
        case .korean: "韩语"
        case .cantonese: "粤语"
        case .traditionalChinese: "繁体中文"
        case .french: "法语"
        case .german: "德语"
        case .spanish: "西班牙语"
        case .russian: "俄语"
        case .simplifiedChinese: "简体中文"
        }
    }

    public var shortLabel: String {
        switch self {
        case .english: "EN"
        case .japanese: "日"
        case .korean: "韩"
        case .cantonese: "粤"
        case .traditionalChinese: "繁"
        case .french: "FR"
        case .german: "DE"
        case .spanish: "ES"
        case .russian: "RU"
        case .simplifiedChinese: "简"
        }
    }

    public var promptName: String {
        switch self {
        case .english:
            "English"
        case .japanese:
            "Japanese"
        case .korean:
            "Korean"
        case .cantonese:
            "Cantonese (idiomatic spoken Hong Kong / Guangdong Cantonese using authentic vernacular Cantonese characters such as 唔、咗、喺、畀、咩、啲、嘢)"
        case .traditionalChinese:
            "Traditional Chinese"
        case .french:
            "French"
        case .german:
            "German"
        case .spanish:
            "Spanish"
        case .russian:
            "Russian"
        case .simplifiedChinese:
            "Simplified Chinese"
        }
    }

    public var isQuickDefault: Bool {
        switch self {
        case .english, .japanese, .korean, .cantonese:
            true
        default:
            false
        }
    }

    public var isChineseStandard: Bool {
        self == .simplifiedChinese || self == .traditionalChinese
    }

    public static func fallbackTarget(avoiding native: TranslationLanguage) -> TranslationLanguage {
        native == .english ? .simplifiedChinese : .english
    }
}

public enum TargetLanguageChoice: Codable, Equatable, Hashable, Sendable, Identifiable {
    case preset(TranslationLanguage)
    case custom

    public var id: String { rawStringValue }

    public var rawStringValue: String {
        switch self {
        case .preset(let language):
            return language.rawValue
        case .custom:
            return "custom"
        }
    }

    public init?(rawStringValue: String) {
        if rawStringValue == "custom" {
            self = .custom
        } else if let language = TranslationLanguage(rawValue: rawStringValue) {
            self = .preset(language)
        } else {
            return nil
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = TargetLanguageChoice(rawStringValue: raw) ?? .preset(.english)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawStringValue)
    }
}

public struct ResolvedTargetLanguage: Equatable, Hashable, Sendable {
    public let choice: TargetLanguageChoice
    public let preset: TranslationLanguage?
    public let displayName: String
    public let shortLabel: String
    public let promptName: String
    public let isCustomFallback: Bool

    public init(
        choice: TargetLanguageChoice,
        preset: TranslationLanguage?,
        displayName: String,
        shortLabel: String,
        promptName: String,
        isCustomFallback: Bool = false
    ) {
        self.choice = choice
        self.preset = preset
        self.displayName = displayName
        self.shortLabel = shortLabel
        self.promptName = promptName
        self.isCustomFallback = isCustomFallback
    }

    public var isEnglish: Bool {
        preset == .english
    }

    public var isCantonese: Bool {
        preset == .cantonese
    }

    public static let english = ResolvedTargetLanguage(
        choice: .preset(.english),
        preset: .english,
        displayName: TranslationLanguage.english.displayName,
        shortLabel: TranslationLanguage.english.shortLabel,
        promptName: TranslationLanguage.english.promptName
    )

    public static func sanitizeCustomName(_ value: String, preservingTrailingSpace: Bool = false) -> String {
        var cleaned = ""
        var pendingSpace = false
        for scalar in value.unicodeScalars {
            if scalar.properties.isWhitespace {
                pendingSpace = !cleaned.isEmpty
            } else if scalar.properties.generalCategory != .control {
                if pendingSpace { cleaned.append(" ") }
                cleaned.unicodeScalars.append(scalar)
                pendingSpace = false
            }
        }
        // A live text field needs to keep a separator while the next word is being typed.
        if preservingTrailingSpace && pendingSpace { cleaned.append(" ") }
        let limited = String(cleaned.prefix(20))
        return preservingTrailingSpace ? limited : limited.trimmingCharacters(in: .whitespaces)
    }

    public static func resolve(
        choice: TargetLanguageChoice,
        customName: String,
        nativeLanguage: TranslationLanguage
    ) -> ResolvedTargetLanguage {
        switch choice {
        case .preset(let lang):
            let effective = (lang == nativeLanguage)
                ? TranslationLanguage.fallbackTarget(avoiding: nativeLanguage)
                : lang
            return ResolvedTargetLanguage(
                choice: .preset(effective),
                preset: effective,
                displayName: effective.displayName,
                shortLabel: effective.shortLabel,
                promptName: effective.promptName
            )
        case .custom:
            let trimmed = sanitizeCustomName(customName)
            guard !trimmed.isEmpty else {
                let fallback = TranslationLanguage.fallbackTarget(avoiding: nativeLanguage)
                return ResolvedTargetLanguage(
                    choice: .custom,
                    preset: fallback,
                    displayName: fallback.displayName,
                    shortLabel: fallback.shortLabel,
                    promptName: fallback.promptName,
                    isCustomFallback: true
                )
            }
            return ResolvedTargetLanguage(
                choice: .custom,
                preset: nil,
                displayName: trimmed,
                shortLabel: makeCustomShortLabel(from: trimmed),
                promptName: trimmed
            )
        }
    }

    public static func makeCustomShortLabel(from name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "EN" }
        let isPureASCII = trimmed.unicodeScalars.allSatisfy { $0.isASCII }
        if isPureASCII {
            let letters = trimmed.filter { $0.isLetter || $0.isNumber }
            let base = letters.isEmpty ? trimmed : letters
            return String(base.prefix(2)).uppercased()
        }
        return String(trimmed.prefix(2))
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
