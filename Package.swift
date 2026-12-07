// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Railside",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Railside", targets: ["Railside"]),
        .executable(name: "railside-cli", targets: ["RailsideCLI"]),
        .library(name: "RailsideCore", targets: ["RailsideCore"]),
    ],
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
            dependencies: ["RailsideUI", "RailsideCore"],
            linkerSettings: [.linkedFramework("Carbon"), .linkedFramework("ServiceManagement")]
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
