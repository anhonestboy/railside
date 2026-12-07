// swift-tools-version: 6.0
import Foundation
import PackageDescription

// Sparkle powers in-app updates of the DMG/zip build. Homebrew builds set RAILSIDE_NO_SPARKLE=1:
// they update with `brew upgrade`, so they don't ship an updater at all.
let withSparkle = ProcessInfo.processInfo.environment["RAILSIDE_NO_SPARKLE"] == nil
let sparklePackage: [Package.Dependency] = withSparkle
    ? [.package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0")] : []
let sparkleProduct: [Target.Dependency] = withSparkle ? [.product(name: "Sparkle", package: "Sparkle")] : []

let package = Package(
    name: "Railside",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Railside", targets: ["Railside"]),
        .executable(name: "railside-cli", targets: ["RailsideCLI"]),
        .library(name: "RailsideCore", targets: ["RailsideCore"]),
    ],
    dependencies: sparklePackage,
    targets: [
        // Thin C shim over private IOKit HID APIs (temperature sensors on Apple Silicon).
        .target(
            name: "CRailsidePrivate",
            linkerSettings: [.linkedFramework("IOKit"), .linkedFramework("CoreFoundation")]
        ),
        // Pure data layer: processes, ports, dev servers, memory, sensors, health. No UI.
        .target(
            name: "RailsideCore",
            dependencies: ["CRailsidePrivate"],
            linkerSettings: [.linkedFramework("IOKit")]
        ),
        // SwiftUI layer: module protocol, rail, panel and the built-in modules.
        .target(
            name: "RailsideUI",
            dependencies: ["RailsideCore"]
        ),
        // The menu-bar-less agent app (NSPanel on the screen edge).
        .executableTarget(
            name: "Railside",
            dependencies: ["RailsideUI", "RailsideCore"] + sparkleProduct,
            linkerSettings: [
                .linkedFramework("Carbon"), .linkedFramework("ServiceManagement"),
                // Sparkle.framework is embedded in Railside.app/Contents/Frameworks by build-app.sh.
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"]),
            ]
        ),
        // `railside` command line companion (installed by the cask as `railside`).
        .executableTarget(
            name: "RailsideCLI",
            dependencies: ["RailsideCore"]
        ),
        .testTarget(
            name: "RailsideCoreTests",
            dependencies: ["RailsideCore"]
        ),
    ]
)
