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
            linkerSettings: [.linkedFramework("IOKit", .when(platforms: [.macOS])), .linkedFramework("CoreFoundation", .when(platforms: [.macOS]))]
        ),
        // Pure data layer: processes, ports, dev servers, memory, sensors, health. No UI.
        .target(
            name: "RailsideCore",
            dependencies: ["CRailsidePrivate"],
            linkerSettings: [.linkedFramework("IOKit", .when(platforms: [.macOS]))]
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
                .linkedFramework("Carbon", .when(platforms: [.macOS])), .linkedFramework("ServiceManagement", .when(platforms: [.macOS])),
                // Sparkle.framework is embedded in Railside.app/Contents/Frameworks by build-app.sh.
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"], .when(platforms: [.macOS])),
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

// MARK: - Linux
// The app and its UI are AppKit/SwiftUI and stay out of Linux builds (the Linux front end is the
// Quickshell panel in linux/quickshell); CryptoKit maps to swift-crypto.
#if os(Linux)
do {
    let appleOnlyTargets: Set<String> = ["Railside", "RailsideUI"]
    package.targets.removeAll { appleOnlyTargets.contains($0.name) }
    package.products.removeAll { ["Railside"].contains($0.name) }
    package.dependencies.removeAll { dependency in
        guard case .sourceControl(_, let location, _) = dependency.kind else { return false }
        return ["https://github.com/sparkle-project/Sparkle"].contains(location)
    }
    // CryptoKit → swift-crypto: API-compatible with CryptoKit (SHA256, Insecure.MD5, HMAC, AES.GCM, Curve25519...)
    package.dependencies.append(.package(url: "https://github.com/apple/swift-crypto.git", "3.0.0" ..< "5.0.0"))
    for target in package.targets where ["RailsideCore"].contains(target.name) {
        target.dependencies.append(.product(name: "Crypto", package: "swift-crypto"))
    }
}
#endif
