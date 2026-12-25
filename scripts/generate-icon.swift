#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

// Generates a crisp macOS squircle iconset for ClipShot and converts it to AppIcon.icns.
let outputICNS = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.icns"
let iconsetPath = NSTemporaryDirectory() + "ClipShot-\(UUID().uuidString).iconset"
let fm = FileManager.default

try fm.createDirectory(atPath: iconsetPath, withIntermediateDirectories: true)
defer { try? fm.removeItem(atPath: iconsetPath) }

func drawIcon(pixelSize: Int) -> Data? {
    let s = CGFloat(pixelSize)
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let ctx = CGContext(
        data: nil,
        width: pixelSize,
        height: pixelSize,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }

    // macOS standard icon inset (~10%)
    let inset = s * 0.095
    let bodyRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerRadius = bodyRect.width * 0.225
    let squircle = CGPath(roundedRect: bodyRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Subtle drop shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.02), blur: s * 0.04, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.28))
    ctx.addPath(squircle)
    ctx.setFillColor(CGColor(red: 0.11, green: 0.14, blue: 0.24, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    // Gradient background clipped to squircle
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()

    let bgColors = [
        CGColor(red: 0.08, green: 0.42, blue: 0.96, alpha: 1.0),
        CGColor(red: 0.16, green: 0.72, blue: 0.98, alpha: 1.0),
        CGColor(red: 0.36, green: 0.24, blue: 0.88, alpha: 1.0)
    ] as CFArray
    let grad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.55, 1.0])!
    ctx.drawLinearGradient(
        grad,
        start: CGPoint(x: bodyRect.minX, y: bodyRect.maxY),
        end: CGPoint(x: bodyRect.maxX, y: bodyRect.minY),
        options: []
    )

    // Subtle top sheen
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.14))
    ctx.fillEllipse(in: CGRect(x: bodyRect.minX - bodyRect.width * 0.2, y: bodyRect.midY, width: bodyRect.width * 1.4, height: bodyRect.height * 0.9))

    // Crop/viewfinder brackets (white)
    let frameInset = bodyRect.width * 0.22
    let frameRect = bodyRect.insetBy(dx: frameInset, dy: frameInset)
    let armLen = frameRect.width * 0.30
    let lineW = max(2.0, s * 0.058)

    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.95))
    ctx.setLineWidth(lineW)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)

    // Top-left bracket
    ctx.move(to: CGPoint(x: frameRect.minX, y: frameRect.maxY - armLen))
    ctx.addLine(to: CGPoint(x: frameRect.minX, y: frameRect.maxY))
    ctx.addLine(to: CGPoint(x: frameRect.minX + armLen, y: frameRect.maxY))
    // Bottom-right bracket
    ctx.move(to: CGPoint(x: frameRect.maxX - armLen, y: frameRect.minY))
    ctx.addLine(to: CGPoint(x: frameRect.maxX, y: frameRect.minY))
    ctx.addLine(to: CGPoint(x: frameRect.maxX, y: frameRect.minY + armLen))
    ctx.strokePath()

    // Inner floating annotation arrow (vibrant coral/red accent with white backing halo)
    let arrowStart = CGPoint(x: bodyRect.midX - bodyRect.width * 0.16, y: bodyRect.midY - bodyRect.height * 0.15)
    let arrowEnd = CGPoint(x: bodyRect.midX + bodyRect.width * 0.19, y: bodyRect.midY + bodyRect.height * 0.19)
    let angle = atan2(arrowEnd.y - arrowStart.y, arrowEnd.x - arrowStart.x)
    let headLen = bodyRect.width * 0.20
    let headW = headLen * 0.80

    let leftWing = CGPoint(
        x: arrowEnd.x - cos(angle) * headLen + sin(angle) * headW * 0.5,
        y: arrowEnd.y - sin(angle) * headLen - cos(angle) * headW * 0.5
    )
    let rightWing = CGPoint(
        x: arrowEnd.x - cos(angle) * headLen - sin(angle) * headW * 0.5,
        y: arrowEnd.y - sin(angle) * headLen + cos(angle) * headW * 0.5
    )
    let shaftEnd = CGPoint(
        x: arrowEnd.x - cos(angle) * headLen * 0.68,
        y: arrowEnd.y - sin(angle) * headLen * 0.68
    )

    // Shadow under arrow
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.015), blur: s * 0.03, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.32))
    let coral = CGColor(red: 1.0, green: 0.28, blue: 0.24, alpha: 1.0)
    ctx.setStrokeColor(coral)
    ctx.setFillColor(coral)
    ctx.setLineWidth(max(2.0, s * 0.068))
    ctx.move(to: arrowStart)
    ctx.addLine(to: shaftEnd)
    ctx.strokePath()

    ctx.move(to: arrowEnd)
    ctx.addLine(to: leftWing)
    ctx.addLine(to: shaftEnd)
    ctx.addLine(to: rightWing)
    ctx.closePath()
    ctx.fillPath()

    ctx.restoreGState()

    guard let cgImage = ctx.makeImage() else { return nil }
    let rep = NSBitmapImageRep(cgImage: cgImage)
    return rep.representation(using: .png, properties: [:])
}

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (filename, size) in specs {
    guard let png = drawIcon(pixelSize: size) else {
        fputs("Failed to generate \(filename)\n", stderr)
        exit(1)
    }
    let url = URL(fileURLWithPath: iconsetPath).appendingPathComponent(filename)
    try png.write(to: url)
}

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconsetPath, "-o", outputICNS]
try process.run()
process.waitUntilExit()

if process.terminationStatus != 0 {
    fputs("iconutil exited with status \(process.terminationStatus)\n", stderr)
    exit(process.terminationStatus)
}
print("Generated \(outputICNS)")
