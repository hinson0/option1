import Foundation

public struct HotkeyModifiers: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    public static let command = HotkeyModifiers(rawValue: 1 << 0)
    public static let option  = HotkeyModifiers(rawValue: 1 << 1)
    public static let control = HotkeyModifiers(rawValue: 1 << 2)
    public static let shift   = HotkeyModifiers(rawValue: 1 << 3)

    /// Carbon HIToolbox modifier bitmask (avoids importing Carbon in Option1Core).
    public var carbonFlags: UInt32 {
        var flags: UInt32 = 0
        if contains(.command) { flags |= 1 << 8 }   // cmdKey
        if contains(.shift)   { flags |= 1 << 9 }   // shiftKey
        if contains(.option)  { flags |= 1 << 11 }  // optionKey
        if contains(.control) { flags |= 1 << 12 }  // controlKey
        return flags
    }

    /// Canonical macOS symbol order: Control, Option, Shift, Command.
    public var displaySymbols: String {
        var result = ""
        if contains(.control) { result += "⌃" }
        if contains(.option)  { result += "⌥" }
        if contains(.shift)   { result += "⇧" }
        if contains(.command) { result += "⌘" }
        return result
    }
}

public struct HotkeyBinding: Codable, Equatable, Hashable, Sendable {
    public var keyCode: UInt32
    public var modifiers: HotkeyModifiers

    public init(keyCode: UInt32, modifiers: HotkeyModifiers) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// Option+1 (`kVK_ANSI_1` = 18)
    public static let defaultInPlace = HotkeyBinding(keyCode: 18, modifiers: [.option])

    /// Option+2 (`kVK_ANSI_2` = 19)
    public static let defaultPopup = HotkeyBinding(keyCode: 19, modifiers: [.option])

    public enum ValidationError: Error, Equatable, Sendable {
        case missingModifier
        case modifierOnlyKey
        case duplicateSlot

        public var message: String {
            switch self {
            case .missingModifier:
                "快捷键必须包含至少一个修饰键（⌘/⌥/⌃/⇧）"
            case .modifierOnlyKey:
                "请按下修饰键 + 一个主键"
            case .duplicateSlot:
                "快捷键与其他槽位重复"
            }
        }
    }

    private static let modifierKeyCodes: Set<UInt32> = [54, 55, 56, 57, 58, 59, 60, 61, 62, 63]

    public func validate(against other: HotkeyBinding? = nil) -> ValidationError? {
        validate(against: other.map { [$0] } ?? [])
    }

    public func validate(against others: [HotkeyBinding]) -> ValidationError? {
        if modifiers.isEmpty {
            return .missingModifier
        }
        if Self.modifierKeyCodes.contains(keyCode) {
            return .modifierOnlyKey
        }
        if others.contains(self) {
            return .duplicateSlot
        }
        return nil
    }

    public var displayString: String {
        "\(modifiers.displaySymbols)\(Self.keyDisplayName(for: keyCode))"
    }

    public static func keyDisplayName(for keyCode: UInt32) -> String {
        keyNames[keyCode] ?? "Key\(keyCode)"
    }

    private static let keyNames: [UInt32: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X",
        8: "C", 9: "V", 11: "B", 12: "Q", 13: "W", 14: "E", 15: "R",
        16: "Y", 17: "T", 18: "1", 19: "2", 20: "3", 21: "4", 22: "6",
        23: "5", 24: "=", 25: "9", 26: "7", 27: "-", 28: "8", 29: "0",
        30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P", 36: "↩",
        37: "L", 38: "J", 39: "'", 40: "K", 41: ";", 42: "\\", 43: ",",
        44: "/", 45: "N", 46: "M", 47: ".", 48: "⇥", 49: "Space", 50: "`",
        51: "⌫", 53: "⎋",
        96: "F5", 97: "F6", 98: "F7", 99: "F3", 100: "F8", 101: "F9",
        103: "F11", 109: "F10", 111: "F12", 118: "F4", 120: "F2", 122: "F1",
        123: "←", 124: "→", 125: "↓", 126: "↑"
    ]
}

public struct HotkeyConfig: Codable, Equatable, Sendable {
    public var inPlace: HotkeyBinding
    public var popup: HotkeyBinding

    public init(
        inPlace: HotkeyBinding = .defaultInPlace,
        popup: HotkeyBinding = .defaultPopup
    ) {
        self.inPlace = inPlace
        self.popup = popup
    }

    private enum CodingKeys: String, CodingKey {
        case inPlace
        case colloquial
        case persona
        case popup
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        func decodeBinding(forKey key: CodingKeys, fallback: HotkeyBinding) -> HotkeyBinding {
            guard let binding = try? container.decode(HotkeyBinding.self, forKey: key),
                  binding.validate() == nil else { return fallback }
            return binding
        }

        // Legacy popup was the third slot. Only read it when the new schema is present.
        let isNewSchema = container.contains(.inPlace)
        self.init(
            inPlace: decodeBinding(forKey: isNewSchema ? .inPlace : .colloquial, fallback: .defaultInPlace),
            popup: decodeBinding(forKey: isNewSchema ? .popup : .persona, fallback: .defaultPopup)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(inPlace, forKey: .inPlace)
        try container.encode(popup, forKey: .popup)
    }

    public static let `default` = HotkeyConfig()

    public mutating func resetToDefaults() {
        self = .default
    }
}
