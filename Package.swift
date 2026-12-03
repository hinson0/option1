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
    name: "option1",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "Option1Core", targets: ["Option1Core"]),
        .executable(name: "option1", targets: ["Option1App"])
    ],
    targets: [
        .target(
            name: "Option1Core"
        ),
        .executableTarget(
            name: "Option1App",
            dependencies: ["Option1Core"],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Carbon"),
                .linkedFramework("ApplicationServices")
            ]
        ),
        .testTarget(
            name: "Option1CoreTests",
            dependencies: ["Option1Core"],
            swiftSettings: testSwiftSettings
        )
    ]
)
