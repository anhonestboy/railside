#!/usr/bin/env swift
// Regenerates the README screenshots: launches dist/Railside.app in a given state, captures
// only Railside's own windows (with transparency) and composites them on a neutral gradient,
// so no personal desktop, wallpaper or apps end up in the images.
//
//   scripts/build-app.sh && swift scripts/screenshots.swift docs/screenshots
//
// Needs Screen Recording permission for the terminal. Uses NSArgumentDomain overrides
// (`-language en`…), so the user's own preferences are never modified.
import AppKit
import CoreGraphics
import Foundation

let outputDir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "docs/screenshots")
let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let app = root.appendingPathComponent("dist/Railside.app/Contents/MacOS/Railside").path
try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("railside-shots", isDirectory: true)
try? FileManager.default.removeItem(at: scratch)
try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)

struct Shot {
    let name: String
    var env: [String: String] = [:]
    var settingsWindow = false
}

let shots = [
    Shot(name: "health", env: ["RAILSIDE_OPEN": "health"]),
    Shot(name: "dev", env: ["RAILSIDE_OPEN": "dev"]),
    Shot(name: "sensors", env: ["RAILSIDE_OPEN": "sensors"]),
    Shot(name: "tools", env: ["RAILSIDE_OPEN": "tools"]),
    Shot(name: "shelf", env: ["RAILSIDE_OPEN": "shelf"]),
    Shot(name: "rail", env: ["RAILSIDE_HOVER": "gauge-cpu-ram"]),
    Shot(name: "settings", env: ["RAILSIDE_SETTINGS": "sections"], settingsWindow: true),
]

// Demo shelf content: files of this repository.
let shelfPaths = ["README.md", "Package.swift", "Resources/AppIcon-1024.png", "Sources"].map { root.appendingPathComponent($0).path }
let shelfJSON = try JSONSerialization.data(withJSONObject: shelfPaths.map {
    ["id": UUID().uuidString, "path": $0, "added": Date().timeIntervalSinceReferenceDate] as [String: Any]
})
let shelfArgument = "<" + shelfJSON.map { String(format: "%02x", $0) }.joined() + ">"

func run(_ path: String, _ arguments: [String]) {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = arguments
    try? process.run()
    process.waitUntilExit()
}

func windows(of pid: pid_t) -> [(id: CGWindowID, frame: CGRect, layer: Int)] {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    return list.compactMap { info in
        guard (info[kCGWindowOwnerPID as String] as? pid_t) == pid,
              let id = info[kCGWindowNumber as String] as? CGWindowID,
              let bounds = info[kCGWindowBounds as String] as? [String: CGFloat] else { return nil }
        let frame = CGRect(x: bounds["X"] ?? 0, y: bounds["Y"] ?? 0, width: bounds["Width"] ?? 0, height: bounds["Height"] ?? 0)
        guard frame.minY > 30, frame.height > 20 else { return nil } // skip the menu bar status item
        return (id, frame, info[kCGWindowLayer as String] as? Int ?? 0)
    }
}

func loadImage(_ url: URL) -> CGImage? {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
    return CGImageSourceCreateImageAtIndex(source, 0, nil)
}

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: alpha)
}

/// Soft, original "wallpaper" so the black notch reads well.
func drawBackground(_ ctx: CGContext, size: CGSize) {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let base = CGGradient(colorsSpace: space, colors: [color(0xe4eff6), color(0xebe7f2), color(0xf4dde5)] as CFArray, locations: [0, 0.55, 1])!
    ctx.drawLinearGradient(base, start: CGPoint(x: 0, y: size.height), end: CGPoint(x: size.width * 0.3, y: 0),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    func blob(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ hex: UInt32, _ alpha: CGFloat) {
        let gradient = CGGradient(colorsSpace: space, colors: [color(hex, alpha), color(hex, 0)] as CFArray, locations: [0, 1])!
        let center = CGPoint(x: size.width * x, y: size.height * y)
        ctx.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius * max(size.width, size.height), options: [])
    }
    blob(0.05, 0.08, 0.55, 0xff5a3c, 0.55)
    blob(0.45, -0.05, 0.45, 0x1e5fae, 0.45)
    blob(0.0, 0.75, 0.5, 0x9fd6ee, 0.6)
    blob(0.9, 0.95, 0.35, 0xc8b6ff, 0.35)
}

for shot in shots {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: app)
    process.arguments = ["-language", "en", "-autoHide", "NO", "-showOtherPorts", "NO", "-shelfItems", shelfArgument]
    process.environment = ProcessInfo.processInfo.environment.merging(shot.env) { $1 }
    try process.run()
    Thread.sleep(forTimeInterval: 4.5)

    var found = windows(of: process.processIdentifier)
    if shot.settingsWindow { found = found.filter { $0.layer == 0 } } else { found = found.filter { $0.layer > 0 } }
    guard !found.isEmpty else {
        print("✗ \(shot.name): no windows")
        process.terminate()
        continue
    }

    // Capture each window on its own (transparent background, no system shadow).
    var layers: [(CGImage, CGRect)] = []
    for window in found {
        let file = scratch.appendingPathComponent("\(shot.name)-\(window.id).png")
        run("/usr/sbin/screencapture", ["-x", "-o", "-l\(window.id)", file.path])
        if let image = loadImage(file) { layers.append((image, window.frame)) }
    }
    process.terminate()
    process.waitUntilExit()

    // Canvas: around the windows; for the rail, flush with the screen's right edge.
    let union = found.map(\.frame).reduce(CGRect.null) { $0.union($1) }
    let screenWidth = NSScreen.screens.first?.frame.width ?? union.maxX
    let margin: CGFloat = shot.settingsWindow ? 56 : 64
    let crop = CGRect(x: union.minX - margin, y: union.minY - margin,
                      width: (shot.settingsWindow ? union.maxX + margin : screenWidth) - (union.minX - margin),
                      height: union.height + margin * 2)
    let scale = CGFloat(layers.first.map { CGFloat($0.0.width) / $0.1.width } ?? 2)
    let size = CGSize(width: crop.width * scale, height: crop.height * scale)
    let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    drawBackground(ctx, size: size)
    for (image, frame) in layers {
        let rect = CGRect(x: (frame.minX - crop.minX) * scale,
                          y: size.height - (frame.maxY - crop.minY) * scale,
                          width: frame.width * scale, height: frame.height * scale)
        ctx.saveGState()
        if shot.settingsWindow { ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 60, color: color(0x000000, 0.35)) }
        ctx.draw(image, in: rect)
        ctx.restoreGState()
    }
    let output = outputDir.appendingPathComponent("\(shot.name).png")
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    try rep.representation(using: .png, properties: [:])!.write(to: output)
    print("✓ \(output.path)  \(Int(size.width))×\(Int(size.height))")
}
