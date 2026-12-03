import Foundation
import Testing
@testable import Option1Core

@Suite("LaunchAtLoginTests")
struct LaunchAtLoginTests {
    @Test("Renders valid LaunchAgent XML plist with Label, ProgramArguments, RunAtLoad, and KeepAlive")
    func rendersValidPlist() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("option1-la-\(UUID().uuidString)")
        let manager = LaunchAtLoginManager(launchAgentsDirectory: tempDir)
        let xml = try manager.renderPlistXML(executablePath: "/Users/test/Applications/option1.app/Contents/MacOS/option1")

        let data = Data(xml.utf8)
        let parsed = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
        let dict = try #require(parsed as? [String: Any])

        #expect(dict["Label"] as? String == "com.option1.app")
        #expect(dict["ProgramArguments"] as? [String] == ["/Users/test/Applications/option1.app/Contents/MacOS/option1"])
        #expect(dict["RunAtLoad"] as? Bool == true)
        #expect(dict["KeepAlive"] as? Bool == false)
    }

    @Test("Enabling and disabling writes and removes plist idempotently in isolated directory")
    func enableDisableIdempotency() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("option1-la-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let manager = LaunchAtLoginManager(launchAgentsDirectory: tempDir)
        let execPath = "/Users/test/Applications/option1.app/Contents/MacOS/option1"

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

    @Test("Default plist path points to ~/Library/LaunchAgents/com.option1.app.plist")
    func defaultPlistLocation() {
        let manager = LaunchAtLoginManager()
        let expected = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/com.option1.app.plist")
        #expect(manager.plistURL == expected)
    }

    @Test("Enabling option1 launch agent removes leftover legacy com.smart1.app.plist")
    func enablingCleansLegacyPlist() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("option1-la-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let legacyPlist = tempDir.appendingPathComponent("com.smart1.app.plist")
        try Data("<plist/>".utf8).write(to: legacyPlist)
        #expect(FileManager.default.fileExists(atPath: legacyPlist.path))

        let manager = LaunchAtLoginManager(launchAgentsDirectory: tempDir)
        try manager.setEnabled(true, executablePath: "/Users/test/Applications/option1.app/Contents/MacOS/option1")
        #expect(manager.isEnabled == true)
        #expect(!FileManager.default.fileExists(atPath: legacyPlist.path))
    }
}
