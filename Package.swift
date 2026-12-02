// swift-tools-version: 6.0
import Foundation
import PackageDescription

let cltTestingPluginPath = "/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing"
let hasXcodeApp = FileManager.default.fileExists(atPath: "/Applications/Xcode.app")
let useCLTTestingPlugin = !hasXcodeApp && FileManager.default.fileExists(atPath: cltTestingPluginPath)

let testSwiftSettings: [SwiftSetting] = useCLTTestingPlugin
    ? [.unsafeFlags(["-plugin-path", cltTestingPluginPath])]
    : []

let package = Package(
    name: "smart1",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "Smart1Core", targets: ["Smart1Core"]),
        .executable(name: "smart1", targets: ["Smart1App"])
    ],
    targets: [
        .target(
            name: "Smart1Core"
        ),
        .executableTarget(
            name: "Smart1App",
            dependencies: ["Smart1Core"],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Carbon"),
                .linkedFramework("ApplicationServices")
            ]
        ),
        .testTarget(
            name: "Smart1CoreTests",
            dependencies: ["Smart1Core"],
            swiftSettings: testSwiftSettings
        )
    ]
)
