import Foundation
import Testing
@testable import Smart1Core

@Suite("LaunchAtLoginTests")
struct LaunchAtLoginTests {
    @Test("Renders valid LaunchAgent XML plist with Label, ProgramArguments, RunAtLoad, and KeepAlive")
    func rendersValidPlist() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("smart1-la-\(UUID().uuidString)")
        let manager = LaunchAtLoginManager(launchAgentsDirectory: tempDir)
        let xml = try manager.renderPlistXML(executablePath: "/Users/test/Applications/smart1.app/Contents/MacOS/smart1")

        let data = Data(xml.utf8)
        let parsed = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
        let dict = try #require(parsed as? [String: Any])

        #expect(dict["Label"] as? String == "com.smart1.app")
        #expect(dict["ProgramArguments"] as? [String] == ["/Users/test/Applications/smart1.app/Contents/MacOS/smart1"])
        #expect(dict["RunAtLoad"] as? Bool == true)
        #expect(dict["KeepAlive"] as? Bool == false)
    }

    @Test("Enabling and disabling writes and removes plist idempotently in isolated directory")
    func enableDisableIdempotency() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("smart1-la-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let manager = LaunchAtLoginManager(launchAgentsDirectory: tempDir)
        let execPath = "/Users/test/Applications/smart1.app/Contents/MacOS/smart1"

        #expect(manager.isEnabled == false)

        // Enable twice (idempotent)
        try manager.setEnabled(true, executablePath: execPath)
        #expect(manager.isEnabled == true)
        #expect(FileManager.default.fileExists(atPath: manager.plistURL.path))

        try manager.setEnabled(true, executablePath: execPath)
        #expect(manager.isEnabled == true)

        // Disable twice (idempotent)
        try manager.setEnabled(false, executablePath: execPath)
        #expect(manager.isEnabled == false)
        #expect(!FileManager.default.fileExists(atPath: manager.plistURL.path))

        try manager.setEnabled(false, executablePath: execPath)
        #expect(manager.isEnabled == false)
    }

    @Test("Default plist path points to ~/Library/LaunchAgents/com.smart1.app.plist")
    func defaultPlistLocation() {
        let manager = LaunchAtLoginManager()
        let expected = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/com.smart1.app.plist")
        #expect(manager.plistURL == expected)
    }
}
