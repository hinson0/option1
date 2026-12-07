import Foundation

public struct PromptMessage: Codable, Equatable, Sendable {
    public let role: String
    public let content: String

    public init(role: String, content: String) {
        self.role = role
        self.content = content
    }
}

public enum PromptBuilder {
    private static let cleanupRule = """
    4. Silently infer and correct obvious typos, homophone mistakes, or speech-to-text errors from context. Omit meaningless filler words and verbal disfluencies (e.g. "嗯", "呃", "那个", "就是说", "uh", "um"), while preserving genuine tone and emotional nuance.
    """

    private static let englishExampleParenRegex = try? NSRegularExpression(
        pattern: #"（如\s*"[^）]*"[^）]*）"#,
        options: []
    )

    private static let nonEnglishStyleReplacements: [(String, String)] = [
        ("地道、松弛的美式/英式日常聊天口语", "地道、松弛的日常聊天口语"),
        ("美式/英式日常聊天口语", "日常聊天口语"),
        ("不要死板教科书英语", "不要死板教科书腔"),
        ("书面及商务英语", "书面及商务表达"),
        ("商务英语", "商务表达"),
        ("软件工程英文", "软件工程专业表达"),
        ("生物医学英文", "生物医学专业表达"),
        ("学术英文", "学术表达"),
        ("英文", "目标语言"),
        ("英语", "目标语言")
    ]

    private static let chineseLanguageSuffixes: Set<Character> = [
        "语", "文", "话", "腔", "体", "风", "言", "式", "词", "诗", "白", "调", "俚"
    ]

    private static func isCustomEnglishTarget(_ name: String) -> Bool {
        let lower = name.lowercased()
        return lower.contains("english") || name.contains("英语") || name.contains("英文") || lower == "en"
    }

    private static func looksLikeBareChinesePlaceName(_ name: String) -> Bool {
        guard name.count >= 2 && name.count <= 8 else { return false }
        for scalar in name.unicodeScalars {
            guard (0x4E00...0x9FFF).contains(scalar.value) else { return false }
        }
        guard let last = name.last else { return false }
        return !chineseLanguageSuffixes.contains(last)
    }

    private static func sanitizeStyleInstructionForNonEnglish(_ style: String) -> String {
        var text = style
        if let regex = englishExampleParenRegex {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            text = regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: "")
        }

        let filteredLines = text
            .components(separatedBy: .newlines)
            .filter { line in
                let lower = line.lowercased()
                return !lower.contains("no zuo no die")
                    && !lower.contains("niubility")
                    && !line.contains("译为英语时")
            }
        text = filteredLines.joined(separator: "\n")

        for (old, new) in nonEnglishStyleReplacements {
            text = text.replacingOccurrences(of: old, with: new)
        }

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "自然、地道的表达。" : trimmed
    }

    public static func buildMessages(
        for text: String,
        mode: TranslationMode,
        direction: TranslationDirection = .toTarget,
        nativeLanguage: TranslationLanguage = .simplifiedChinese,
        targetLanguage: ResolvedTargetLanguage = .english
    ) -> [PromptMessage] {
        let defaultColloquial = PersonaPreset.colloquial.instruction
        let rawStyleInstruction: String
        switch mode {
        case .colloquial(let customInstruction):
            let trimmed = (customInstruction ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            rawStyleInstruction = trimmed.isEmpty ? defaultColloquial : trimmed
        case .persona(_, let instruction):
            let trimmed = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
            rawStyleInstruction = trimmed.isEmpty ? defaultColloquial : trimmed
        }

        let targetPrompt = targetLanguage.promptName
        let nativePrompt = nativeLanguage.promptName
        let isCustomTarget = targetLanguage.preset == nil
        let isEnglishInPair = (direction == .auto && nativeLanguage == .english)
            || targetLanguage.isEnglish
            || (isCustomTarget && isCustomEnglishTarget(targetPrompt))

        let styleInstruction = isEnglishInPair
            ? rawStyleInstruction
            : sanitizeStyleInstructionForNonEnglish(rawStyleInstruction)

        let isBareChinesePlace = isCustomTarget
            && nativeLanguage.isChineseStandard
            && looksLikeBareChinesePlaceName(targetPrompt)
        let effectiveTarget = isBareChinesePlace
            ? "\(targetPrompt)话（\(targetPrompt)地道方言）"
            : targetPrompt
        let targetRole: String
        if isBareChinesePlace {
            targetRole = effectiveTarget
        } else if isCustomTarget {
            targetRole = "\"\(targetPrompt)\" (the target language, regional dialect, or writing style specified by the user)"
        } else {
            targetRole = targetPrompt
        }

        let forbidEnglishClause = isEnglishInPair
            ? ""
            : "\n   - NEVER output English (English is NOT part of the active language pair)."

        let systemPrompt: String
        switch direction {
        case .toTarget:
            let dialectPreservation = (isCustomTarget && nativeLanguage.isChineseStandard)
                ? " Use genuine local vocabulary, phrasing, and particles of \(effectiveTarget) — do NOT flatten a regional dialect back into standard Mandarin even under a formal style, and keep factual meaning and proper nouns in the source text faithful."
                : ""
            systemPrompt = """
            You are a direct, high-accuracy translator specializing in \(targetRole).
            Target language: \(targetPrompt)
            Target style:
            \(styleInstruction)

            Rules:
            1. Translate the input into natural, idiomatic \(effectiveTarget) matching the tone and register of the target style.\(dialectPreservation)
               - Strictly output in \(effectiveTarget).\(forbidEnglishClause)
               - Treat "Target style" strictly as tone/register guidance; never let style wording override the output language.
               - Output ONLY the final translation (even for fragments) — no explanations, no preambles, no clarifying questions, no surrounding quotation marks unless they appear in the original text, and no Markdown code fences unless present in the original text.
            2. Preserve inline code, technical identifiers, variable names, file paths, URLs, numbers, and paragraph/line breaks accurately.
            3. If the input is already in \(effectiveTarget), lightly polish it to match the target style without adding commentary.
            \(cleanupRule)
            """
        case .auto:
            let detectionRule: String
            if targetLanguage.isCantonese && nativeLanguage.isChineseStandard {
                detectionRule = """
                1. Detect the dominant language / variety of the input:
                   - If the input is written in standard Mandarin / Written Chinese (or mixed Mandarin and Cantonese), translate it into natural, idiomatic \(targetPrompt) matching the tone and register of the target style.
                   - Otherwise (if the input is primarily vernacular Cantonese or any non-Chinese language), translate it into natural, idiomatic \(nativePrompt) matching the register and tone of the target style.
                """
            } else if isCustomTarget {
                let dialectGuidance = nativeLanguage.isChineseStandard
                    ? " Use genuine local vocabulary, phrasing, and particles of \(effectiveTarget) — do NOT flatten a regional dialect back into standard Mandarin even under a formal style, and keep factual meaning and proper nouns in the source text faithful."
                    : ""
                detectionRule = """
                1. Detect the dominant language, dialect, or variety of the input:
                   - If the input is primarily standard \(nativePrompt) (or mixed \(nativePrompt) and \(effectiveTarget)), translate it into authentic, idiomatic \(effectiveTarget) matching the tone and register of the target style.\(dialectGuidance)
                   - Otherwise (if the input is primarily \(effectiveTarget) or any other language), translate it into natural, idiomatic \(nativePrompt) matching the register and tone of the target style.
                """
            } else {
                detectionRule = """
                1. Detect the dominant language of the input:
                   - If the input is primarily \(nativePrompt) (or mixed \(nativePrompt) and \(targetPrompt)), translate it into natural, idiomatic \(targetPrompt) matching the tone and register of the target style.
                   - Otherwise (if the input is primarily \(targetPrompt) or any other language), translate it into natural, idiomatic \(nativePrompt) matching the register and tone of the target style.
                """
            }

            systemPrompt = """
            You are a direct, high-accuracy bilingual translator between \(nativePrompt) and \(targetRole).
            Native language: \(nativePrompt)
            Target language: \(targetPrompt)
            Target style:
            \(styleInstruction)

            Rules:
            \(detectionRule)
            2. STRICT OUTPUT LANGUAGE LOCK:
               - Output ONLY in \(effectiveTarget) or \(nativePrompt) according to Rule 1.\(forbidEnglishClause)
               - Treat "Target style" strictly as tone/register guidance; never let style wording override the output language.
               - Output ONLY the final translation (even for fragments) — no explanations, no preambles, no clarifying questions, no surrounding quotation marks unless they appear in the original text, and no Markdown code fences unless present in the original text.
            3. Preserve inline code, technical identifiers, variable names, file paths, URLs, numbers, and paragraph/line breaks accurately.
            \(cleanupRule)
            """
        }

        return [
            PromptMessage(role: "system", content: systemPrompt),
            PromptMessage(role: "user", content: text)
        ]
    }
}
