import Foundation

public struct SemanticVersion: Equatable, Hashable, Comparable, Sendable, CustomStringConvertible {
    public let major: Int
    public let minor: Int
    public let patch: Int
    public let prerelease: [String]

    public init(major: Int, minor: Int, patch: Int, prerelease: [String] = []) {
        self.major = major
        self.minor = minor
        self.patch = patch
        self.prerelease = prerelease
    }

    public init?(_ raw: String) {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if text.hasPrefix("v") || text.hasPrefix("V") {
            text.removeFirst()
        }
        guard !text.isEmpty else { return nil }

        // Strip build metadata (+...)
        if let plusIndex = text.firstIndex(of: "+") {
            text = String(text[..<plusIndex])
        }

        let coreString: String
        let prereleaseParts: [String]
        if let dashIndex = text.firstIndex(of: "-") {
            coreString = String(text[..<dashIndex])
            let preString = String(text[text.index(after: dashIndex)...])
            guard !preString.isEmpty else { return nil }
            let split = preString.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
            guard !split.contains(where: { $0.isEmpty }) else { return nil }
            prereleaseParts = split
        } else {
            coreString = text
            prereleaseParts = []
        }

        let numericParts = coreString.split(separator: ".", omittingEmptySubsequences: false)
        guard numericParts.count == 2 || numericParts.count == 3 else { return nil }

        var parsed: [Int] = []
        parsed.reserveCapacity(3)
        for part in numericParts {
            guard !part.isEmpty,
                  part.allSatisfy({ $0.isASCII && $0.isNumber }),
                  let value = Int(part),
                  value >= 0 else {
                return nil
            }
            parsed.append(value)
        }
        if parsed.count == 2 {
            parsed.append(0)
        }

        self.major = parsed[0]
        self.minor = parsed[1]
        self.patch = parsed[2]
        self.prerelease = prereleaseParts
    }

    public var description: String {
        let core = "\(major).\(minor).\(patch)"
        if prerelease.isEmpty {
            return core
        }
        return "\(core)-\(prerelease.joined(separator: "."))"
    }

    public var displayString: String {
        "v\(description)"
    }

    public static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        if lhs.patch != rhs.patch { return lhs.patch < rhs.patch }

        if lhs.prerelease.isEmpty && rhs.prerelease.isEmpty { return false }
        if lhs.prerelease.isEmpty { return false } // release > prerelease
        if rhs.prerelease.isEmpty { return true }  // prerelease < release

        for (left, right) in zip(lhs.prerelease, rhs.prerelease) {
            if left == right { continue }
            let leftInt = Int(left)
            let rightInt = Int(right)
            switch (leftInt, rightInt) {
            case let (l?, r?):
                return l < r
            case (_?, nil):
                return true  // numeric identifiers always have lower precedence than non-numeric
            case (nil, _?):
                return false
            case (nil, nil):
                return left < right
            }
        }
        return lhs.prerelease.count < rhs.prerelease.count
    }
}
