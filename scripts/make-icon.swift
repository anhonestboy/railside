#!/usr/bin/env swift
// Renders the Railside app icon and packs it into Resources/AppIcon.icns.
//   swift scripts/make-icon.swift
// Design: soft wallpaper-like gradient squircle with the black side notch and three rings.
import AppKit

let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: alpha)
}

func render(size: Int) -> Data {
    let s = CGFloat(size)
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: s / 1024, y: s / 1024)

    // macOS icon grid: 824×824 squircle centered in 1024, with a soft drop shadow.
    let plate = CGRect(x: 100, y: 100, width: 824, height: 824)
    let platePath = CGPath(roundedRect: plate, cornerWidth: 186, cornerHeight: 186, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0x000000, 0.35))
    ctx.addPath(platePath)
    ctx.setFillColor(color(0xffffff))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(platePath)
    ctx.clip()
    // Wallpaper: icy blue top, blush middle, coral + deep blue bottom.
    let base = CGGradient(colorsSpace: space,
                          colors: [color(0xdff0f7), color(0xece6f1), color(0xf6d3dc)] as CFArray,
                          locations: [0, 0.55, 1])!
    ctx.drawLinearGradient(base, start: CGPoint(x: 0, y: 924), end: CGPoint(x: 0, y: 100), options: [])
    func blob(_ center: CGPoint, _ radius: CGFloat, _ hex: UInt32, _ alpha: CGFloat) {
        let g = CGGradient(colorsSpace: space, colors: [color(hex, alpha), color(hex, 0)] as CFArray, locations: [0, 1])!
        ctx.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
    }
    blob(CGPoint(x: 250, y: 180), 420, 0xff4a2e, 0.85)
    blob(CGPoint(x: 560, y: 90), 360, 0x1858a8, 0.8)
    blob(CGPoint(x: 160, y: 640), 380, 0x9fd6ee, 0.7)

    // The notch: same geometry as RailShape, glued to the right edge of the plate.
    let w: CGFloat = 220, h: CGFloat = 520, flare: CGFloat = 64, corner: CGFloat = 90, k: CGFloat = 0.5523
    let maxX = plate.maxX, top = plate.midY + h / 2, bottom = plate.midY - h / 2
    let x0 = maxX - w
    let notch = CGMutablePath()
    notch.move(to: CGPoint(x: maxX, y: top))
    notch.addCurve(to: CGPoint(x: maxX - flare, y: top - flare),
                   control1: CGPoint(x: maxX, y: top - flare * k), control2: CGPoint(x: maxX - flare * (1 - k), y: top - flare))
    notch.addLine(to: CGPoint(x: x0 + corner, y: top - flare))
    notch.addCurve(to: CGPoint(x: x0, y: top - flare - corner),
                   control1: CGPoint(x: x0 + corner * (1 - k), y: top - flare), control2: CGPoint(x: x0, y: top - flare - corner * (1 - k)))
    notch.addLine(to: CGPoint(x: x0, y: bottom + flare + corner))
    notch.addCurve(to: CGPoint(x: x0 + corner, y: bottom + flare),
                   control1: CGPoint(x: x0, y: bottom + flare + corner * (1 - k)), control2: CGPoint(x: x0 + corner * (1 - k), y: bottom + flare))
    notch.addLine(to: CGPoint(x: maxX - flare, y: bottom + flare))
    notch.addCurve(to: CGPoint(x: maxX, y: bottom),
                   control1: CGPoint(x: maxX - flare * (1 - k), y: bottom + flare), control2: CGPoint(x: maxX, y: bottom + flare * k))
    notch.closeSubpath()
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: -10, height: 0), blur: 30, color: color(0x000000, 0.3))
    ctx.addPath(notch)
    ctx.setFillColor(color(0x000000))
    ctx.fillPath()
    ctx.restoreGState()

    // Three rings: health (green), RAM (orange), temperature (yellow).
    let cx = x0 + w / 2 + 6
    let rings: [(CGFloat, UInt32, CGFloat)] = [(plate.midY + 122, 0x30d158, 0.78), (plate.midY, 0xff9f0a, 0.62), (plate.midY - 122, 0xffd60a, 0.45)]
    for (cy, hex, fraction) in rings {
        let r: CGFloat = 44
        ctx.setLineWidth(15)
        ctx.setLineCap(.round)
        ctx.setStrokeColor(color(0xffffff, 0.16))
        ctx.addArc(center: CGPoint(x: cx, y: cy), radius: r, startAngle: 0, endAngle: .pi * 2, clockwise: false)
        ctx.strokePath()
        ctx.setStrokeColor(color(hex))
        ctx.addArc(center: CGPoint(x: cx, y: cy), radius: r, startAngle: .pi / 2, endAngle: .pi / 2 - .pi * 2 * fraction, clockwise: true)
        ctx.strokePath()
        ctx.setFillColor(color(0xffffff, 0.92))
        ctx.fillEllipse(in: CGRect(x: cx - 8, y: cy - 8, width: 16, height: 16))
    }
    ctx.restoreGState()

    let image = ctx.makeImage()!
    return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
}

for (name, size) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128),
                     ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
    try render(size: size).write(to: iconset.appendingPathComponent("icon_\(name).png"))
}
try render(size: 1024).write(to: root.appendingPathComponent("Resources/AppIcon-1024.png"))

let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", iconset.path, "-o", root.appendingPathComponent("Resources/AppIcon.icns").path]
try task.run()
task.waitUntilExit()
print(task.terminationStatus == 0 ? "Resources/AppIcon.icns written" : "iconutil failed")
