import Foundation

public final class LaunchAtLoginManager: Sendable {
    public let label: String
    public let legacyLabels: [String]
    public let launchAgentsDirectory: URL

    public static var defaultLaunchAgentsDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("LaunchAgents", isDirectory: true)
    }

    public init(
        label: String = "com.option1.app",
        legacyLabels: [String] = ["com.smart1.app"],
        launchAgentsDirectory: URL = LaunchAtLoginManager.defaultLaunchAgentsDirectory
    ) {
        self.label = label
        self.legacyLabels = legacyLabels
        self.launchAgentsDirectory = launchAgentsDirectory
    }

    public var plistURL: URL {
        launchAgentsDirectory.appendingPathComponent("\(label).plist", isDirectory: false)
    }

    public var isEnabled: Bool {
        FileManager.default.fileExists(atPath: plistURL.path)
    }

    public func renderPlistXML(executablePath: String) throws -> String {
        let payload: [String: Any] = [
            "Label": label,
            "ProgramArguments": [executablePath],
            "RunAtLoad": true,
            "KeepAlive": false
        ]
        let data = try PropertyListSerialization.data(
            fromPropertyList: payload,
            format: .xml,
            options: 0
        )
        return String(decoding: data, as: UTF8.self)
    }

    public func setEnabled(_ enabled: Bool, executablePath: String) throws {
        let fm = FileManager.default
        if enabled {
            if !fm.fileExists(atPath: launchAgentsDirectory.path) {
                try fm.createDirectory(at: launchAgentsDirectory, withIntermediateDirectories: true)
            }
            let xml = try renderPlistXML(executablePath: executablePath)
            try Data(xml.utf8).write(to: plistURL, options: [.atomic])
        } else if fm.fileExists(atPath: plistURL.path) {
            try fm.removeItem(at: plistURL)
        }
        for legacy in legacyLabels where legacy != label {
            let legacyURL = launchAgentsDirectory.appendingPathComponent("\(legacy).plist", isDirectory: false)
            if fm.fileExists(atPath: legacyURL.path) {
                try? fm.removeItem(at: legacyURL)
            }
        }
    }
}
