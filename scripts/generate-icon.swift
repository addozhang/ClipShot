#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation
import SwiftUI

// Generates a flagship macOS 26 Tahoe Liquid Glass squircle iconset for ClipShot
// and converts it to AppIcon.icns via /usr/bin/iconutil.
let outputICNS = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.icns"
let iconsetPath = NSTemporaryDirectory() + "ClipShot-\(UUID().uuidString).iconset"
let fm = FileManager.default

try fm.createDirectory(atPath: iconsetPath, withIntermediateDirectories: true)
defer { try? fm.removeItem(atPath: iconsetPath) }

/// Returns Apple's exact native G2-continuous macOS squircle CGPath inside `rect`.
func makeSquirclePath(in rect: CGRect, cornerRatio: CGFloat = 0.2237) -> CGPath {
    let radius = min(rect.width, rect.height) * cornerRatio
    return RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: rect).cgPath
}

func makeGradient(_ space: CGColorSpace, _ colors: [(CGFloat, CGFloat, CGFloat, CGFloat)], _ locations: [CGFloat]) -> CGGradient {
    let cgColors = colors.map { CGColor(colorSpace: space, components: [$0.0, $0.1, $0.2, $0.3])! } as CFArray
    return CGGradient(colorsSpace: space, colors: cgColors, locations: locations)!
}

/// Builds a sleek tapered precision vector arrow polygon (graceful stem + swept dart head
/// with a refined concave inner notch) oriented from `start` to `end`.
func makePrecisionArrowPath(
    start: CGPoint,
    end: CGPoint,
    tailWidth: CGFloat,
    neckWidth: CGFloat,
    headLength: CGFloat,
    headWidth: CGFloat,
    notchInset: CGFloat
) -> CGPath {
    let dx = end.x - start.x
    let dy = end.y - start.y
    let len = hypot(dx, dy)
    let ux = dx / len
    let uy = dy / len
    let nx = -uy
    let ny = ux

    let notchCenter = CGPoint(x: end.x - ux * (headLength - notchInset), y: end.y - uy * (headLength - notchInset))
    let headBaseLeft = CGPoint(x: end.x - ux * headLength + nx * headWidth * 0.5, y: end.y - uy * headLength + ny * headWidth * 0.5)
    let headBaseRight = CGPoint(x: end.x - ux * headLength - nx * headWidth * 0.5, y: end.y - uy * headLength - ny * headWidth * 0.5)

    let neckLeft = CGPoint(x: notchCenter.x + nx * neckWidth * 0.5, y: notchCenter.y + ny * neckWidth * 0.5)
    let neckRight = CGPoint(x: notchCenter.x - nx * neckWidth * 0.5, y: notchCenter.y - ny * neckWidth * 0.5)
    let tailLeft = CGPoint(x: start.x + nx * tailWidth * 0.5, y: start.y + ny * tailWidth * 0.5)
    let tailRight = CGPoint(x: start.x - nx * tailWidth * 0.5, y: start.y - ny * tailWidth * 0.5)
    let tailCapCtrl = CGPoint(x: start.x - ux * tailWidth * 0.55, y: start.y - uy * tailWidth * 0.55)

    let path = CGMutablePath()
    path.move(to: end)
    path.addLine(to: headBaseLeft)
    path.addLine(to: neckLeft)
    path.addLine(to: tailLeft)
    path.addQuadCurve(to: tailRight, control: tailCapCtrl)
    path.addLine(to: neckRight)
    path.addLine(to: headBaseRight)
    path.closeSubpath()
    return path
}

func drawIcon(pixelSize: Int) -> Data? {
    let s = CGFloat(pixelSize)
    let isTiny = pixelSize <= 32
    let isSmall = pixelSize <= 64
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

    ctx.interpolationQuality = .high
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // macOS standard icon grid inset (9.76% each side -> ~824px body on 1024px canvas)
    let inset = s * (isTiny ? 0.068 : 0.097)
    let bodyRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let w = bodyRect.width
    let squircle = makeSquirclePath(in: bodyRect, cornerRatio: 0.2237)

    // 1. Two-layer realistic grounded macOS ambient + contact shadow
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -s * 0.022),
        blur: s * 0.044,
        color: CGColor(colorSpace: colorSpace, components: [0.015, 0.025, 0.08, isTiny ? 0.22 : 0.28])!
    )
    ctx.addPath(squircle)
    ctx.setFillColor(CGColor(colorSpace: colorSpace, components: [0.035, 0.045, 0.10, 1.0])!)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -s * 0.007),
        blur: s * 0.015,
        color: CGColor(colorSpace: colorSpace, components: [0.01, 0.02, 0.06, 0.34])!
    )
    ctx.addPath(squircle)
    ctx.setFillColor(CGColor(colorSpace: colorSpace, components: [0.035, 0.045, 0.10, 1.0])!)
    ctx.fillPath()
    ctx.restoreGState()

    // 2. Clip inside the obsidian-to-indigo glass squircle
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()

    // Deep midnight obsidian -> twilight sapphire -> royal indigo base gradient
    let baseGrad = makeGradient(
        colorSpace,
        [
            (0.031, 0.043, 0.094, 1.0), // Obsidian midnight top
            (0.055, 0.078, 0.184, 1.0), // Deep sapphire navy mid
            (0.098, 0.106, 0.286, 1.0), // Rich twilight indigo
            (0.149, 0.118, 0.345, 1.0)  // Deep royal violet-indigo base
        ],
        [0.0, 0.36, 0.74, 1.0]
    )
    ctx.drawLinearGradient(
        baseGrad,
        start: CGPoint(x: bodyRect.midX - w * 0.10, y: bodyRect.maxY),
        end: CGPoint(x: bodyRect.midX + w * 0.10, y: bodyRect.minY),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )

    // Subsurface inner depth glow — rich sapphire-indigo pool in lower half
    let lowerGlow = makeGradient(
        colorSpace,
        [
            (0.26, 0.34, 0.90, 0.42),
            (0.17, 0.22, 0.68, 0.17),
            (0.07, 0.09, 0.26, 0.0)
        ],
        [0.0, 0.48, 1.0]
    )
    ctx.drawRadialGradient(
        lowerGlow,
        startCenter: CGPoint(x: bodyRect.midX - w * 0.06, y: bodyRect.minY + w * 0.16),
        startRadius: 0,
        endCenter: CGPoint(x: bodyRect.midX - w * 0.02, y: bodyRect.minY + w * 0.22),
        endRadius: w * 0.68,
        options: []
    )

    // Subtle cool azure caustic glow behind upper-right corner (balanced sapphire crystal depth)
    let upperCaustic = makeGradient(
        colorSpace,
        [
            (0.20, 0.60, 0.98, 0.24),
            (0.13, 0.38, 0.85, 0.08),
            (0.05, 0.11, 0.30, 0.0)
        ],
        [0.0, 0.50, 1.0]
    )
    ctx.drawRadialGradient(
        upperCaustic,
        startCenter: CGPoint(x: bodyRect.maxX - w * 0.16, y: bodyRect.maxY - w * 0.18),
        startRadius: 0,
        endCenter: CGPoint(x: bodyRect.maxX - w * 0.20, y: bodyRect.maxY - w * 0.22),
        endRadius: w * 0.56,
        options: []
    )

    // Soft warm jewel bounce glow echoed beneath the annotation arrow
    let warmBloom = makeGradient(
        colorSpace,
        [
            (1.0, 0.34, 0.36, 0.16),
            (0.95, 0.24, 0.40, 0.05),
            (0.30, 0.10, 0.32, 0.0)
        ],
        [0.0, 0.52, 1.0]
    )
    ctx.drawRadialGradient(
        warmBloom,
        startCenter: CGPoint(x: bodyRect.midX + w * 0.09, y: bodyRect.midY + w * 0.08),
        startRadius: 0,
        endCenter: CGPoint(x: bodyRect.midX + w * 0.05, y: bodyRect.midY + w * 0.04),
        endRadius: w * 0.42,
        options: []
    )

    // Subtle top curved lens dome highlight (Liquid Glass atmosphere)
    ctx.saveGState()
    let domePath = CGPath(
        ellipseIn: CGRect(
            x: bodyRect.minX - w * 0.20,
            y: bodyRect.midY + w * 0.06,
            width: w * 1.40,
            height: w * 0.72
        ),
        transform: nil
    )
    ctx.addPath(domePath)
    ctx.clip()
    let domeGrad = makeGradient(
        colorSpace,
        [
            (0.88, 0.94, 1.0, 0.11),
            (0.72, 0.82, 1.0, 0.025),
            (0.55, 0.68, 1.0, 0.0)
        ],
        [0.0, 0.60, 1.0]
    )
    ctx.drawLinearGradient(
        domeGrad,
        start: CGPoint(x: bodyRect.midX, y: bodyRect.maxY),
        end: CGPoint(x: bodyRect.midX, y: bodyRect.midY + w * 0.08),
        options: []
    )
    ctx.restoreGState()

    // 3. Layered Frosted Viewfinder Pane
    let paneW = w * (isTiny ? 0.60 : 0.56)
    let paneH = w * (isTiny ? 0.56 : 0.505)
    let paneRect = CGRect(
        x: bodyRect.midX - paneW * 0.5,
        y: bodyRect.midY - paneH * 0.5,
        width: paneW,
        height: paneH
    )
    let panePath = makeSquirclePath(in: paneRect, cornerRatio: 0.16)

    // Ambient elevation shadow behind frosted pane
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -w * 0.024),
        blur: w * 0.052,
        color: CGColor(colorSpace: colorSpace, components: [0.01, 0.02, 0.06, 0.60])!
    )
    ctx.addPath(panePath)
    ctx.setFillColor(CGColor(colorSpace: colorSpace, components: [0.08, 0.11, 0.24, 0.78])!)
    ctx.fillPath()
    ctx.restoreGState()

    // Frosted glass interior fill, precision micro-dots, and watch-crystal sheen
    ctx.saveGState()
    ctx.addPath(panePath)
    ctx.clip()

    let paneFillGrad = makeGradient(
        colorSpace,
        [
            (0.74, 0.84, 1.0, 0.22),
            (0.46, 0.57, 0.88, 0.10),
            (0.24, 0.30, 0.64, 0.12)
        ],
        [0.0, 0.50, 1.0]
    )
    ctx.drawLinearGradient(
        paneFillGrad,
        start: CGPoint(x: paneRect.minX, y: paneRect.maxY),
        end: CGPoint(x: paneRect.maxX, y: paneRect.minY),
        options: []
    )

    // Delicate precision dot matrix nested INSIDE the frosted viewfinder pane (128px+)
    if pixelSize >= 128 {
        let cols = 7
        let rows = 6
        let stepX = paneW / CGFloat(cols + 1)
        let stepY = paneH / CGFloat(rows + 1)
        let dotR = max(0.75, w * 0.0029)
        for r in 1...rows {
            for c in 1...cols {
                let px = paneRect.minX + CGFloat(c) * stepX
                let py = paneRect.minY + CGFloat(r) * stepY
                let dist = hypot((px - paneRect.midX) / (paneW * 0.55), (py - paneRect.midY) / (paneH * 0.55))
                let alpha = max(0.0, 1.0 - dist * 0.65) * 0.14
                ctx.setFillColor(CGColor(colorSpace: colorSpace, components: [0.85, 0.92, 1.0, alpha])!)
                ctx.fillEllipse(in: CGRect(x: px - dotR, y: py - dotR, width: dotR * 2, height: dotR * 2))
            }
        }
    }

    // Subtle glass refraction sheen diagonal across upper-left of frosted pane
    if !isTiny {
        let sheen = CGMutablePath()
        sheen.move(to: CGPoint(x: paneRect.minX - w * 0.05, y: paneRect.maxY + w * 0.03))
        sheen.addLine(to: CGPoint(x: paneRect.minX + paneW * 0.56, y: paneRect.maxY + w * 0.03))
        sheen.addLine(to: CGPoint(x: paneRect.minX + paneW * 0.14, y: paneRect.minY - w * 0.03))
        sheen.addLine(to: CGPoint(x: paneRect.minX - w * 0.05, y: paneRect.minY - w * 0.03))
        sheen.closeSubpath()
        ctx.addPath(sheen)
        ctx.clip()
        let sheenGrad = makeGradient(
            colorSpace,
            [
                (1.0, 1.0, 1.0, 0.12),
                (1.0, 1.0, 1.0, 0.025),
                (1.0, 1.0, 1.0, 0.0)
            ],
            [0.0, 0.55, 1.0]
        )
        ctx.drawLinearGradient(
            sheenGrad,
            start: CGPoint(x: paneRect.minX, y: paneRect.maxY),
            end: CGPoint(x: paneRect.midX, y: paneRect.midY),
            options: []
        )
    }
    ctx.restoreGState()

    // Crisp hairline frosted pane border with vertical light falloff
    ctx.saveGState()
    let borderStrokeW = max(isTiny ? 0.75 : 1.1, w * 0.0052)
    ctx.addPath(panePath)
    ctx.setLineWidth(borderStrokeW)
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    let paneBorderGrad = makeGradient(
        colorSpace,
        [
            (0.96, 0.99, 1.0, isTiny ? 0.36 : 0.48),
            (0.76, 0.85, 1.0, 0.16),
            (0.68, 0.78, 1.0, 0.24)
        ],
        [0.0, 0.52, 1.0]
    )
    ctx.drawLinearGradient(
        paneBorderGrad,
        start: CGPoint(x: paneRect.midX, y: paneRect.maxY),
        end: CGPoint(x: paneRect.midX, y: paneRect.minY),
        options: []
    )
    ctx.restoreGState()

    // 4. Crisp Thin Precision Corner Reticles (all 4 corners, sleek optical proportions)
    let retOffset = w * (isTiny ? 0.044 : 0.046)
    let retRect = paneRect.insetBy(dx: -retOffset, dy: -retOffset)
    let armLen = retRect.height * (isTiny ? 0.25 : 0.205)
    let retRadius = retRect.height * (isTiny ? 0.095 : 0.072)
    let retStroke = max(isTiny ? 1.25 : 1.8, w * (isTiny ? 0.036 : (isSmall ? 0.025 : 0.0175)))

    let reticlesPath = CGMutablePath()
    // Top-left reticle
    reticlesPath.move(to: CGPoint(x: retRect.minX, y: retRect.maxY - armLen))
    reticlesPath.addArc(
        tangent1End: CGPoint(x: retRect.minX, y: retRect.maxY),
        tangent2End: CGPoint(x: retRect.minX + armLen, y: retRect.maxY),
        radius: retRadius
    )
    reticlesPath.addLine(to: CGPoint(x: retRect.minX + armLen, y: retRect.maxY))

    // Top-right reticle
    reticlesPath.move(to: CGPoint(x: retRect.maxX - armLen, y: retRect.maxY))
    reticlesPath.addArc(
        tangent1End: CGPoint(x: retRect.maxX, y: retRect.maxY),
        tangent2End: CGPoint(x: retRect.maxX, y: retRect.maxY - armLen),
        radius: retRadius
    )
    reticlesPath.addLine(to: CGPoint(x: retRect.maxX, y: retRect.maxY - armLen))

    // Bottom-right reticle
    reticlesPath.move(to: CGPoint(x: retRect.maxX, y: retRect.minY + armLen))
    reticlesPath.addArc(
        tangent1End: CGPoint(x: retRect.maxX, y: retRect.minY),
        tangent2End: CGPoint(x: retRect.maxX - armLen, y: retRect.minY),
        radius: retRadius
    )
    reticlesPath.addLine(to: CGPoint(x: retRect.maxX - armLen, y: retRect.minY))

    // Bottom-left reticle
    reticlesPath.move(to: CGPoint(x: retRect.minX + armLen, y: retRect.minY))
    reticlesPath.addArc(
        tangent1End: CGPoint(x: retRect.minX, y: retRect.minY),
        tangent2End: CGPoint(x: retRect.minX, y: retRect.minY + armLen),
        radius: retRadius
    )
    reticlesPath.addLine(to: CGPoint(x: retRect.minX, y: retRect.minY + armLen))

    // Soft floating shadow behind reticles
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -w * 0.010),
        blur: w * 0.022,
        color: CGColor(colorSpace: colorSpace, components: [0.01, 0.02, 0.08, 0.56])!
    )
    ctx.addPath(reticlesPath)
    ctx.setLineWidth(retStroke)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.setStrokeColor(CGColor(colorSpace: colorSpace, components: [0.96, 0.98, 1.0, 0.96])!)
    ctx.strokePath()
    ctx.restoreGState()

    // Balanced silver-white optical gradient across all 4 reticles
    ctx.saveGState()
    ctx.addPath(reticlesPath)
    ctx.setLineWidth(retStroke)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    let reticleGrad = makeGradient(
        colorSpace,
        [
            (1.00, 1.00, 1.00, 0.98),
            (0.92, 0.95, 1.00, 0.92),
            (0.82, 0.88, 1.00, 0.88)
        ],
        [0.0, 0.55, 1.0]
    )
    ctx.drawLinearGradient(
        reticleGrad,
        start: CGPoint(x: retRect.midX, y: retRect.maxY),
        end: CGPoint(x: retRect.midX, y: retRect.minY),
        options: []
    )
    ctx.restoreGState()

    // 5. Sleek Luminous Precision Annotation Vector Arrow + Selection Anchor Dot
    // Spans diagonally from inside the lower-left pane and confidently breaks slightly past the
    // upper-right pane edge (inside the reticle) for layered floating depth.
    let anchorPt = CGPoint(x: bodyRect.midX - w * 0.165, y: bodyRect.midY - w * 0.132)
    let arrowStart = CGPoint(x: anchorPt.x + w * 0.026, y: anchorPt.y + w * 0.021)
    let arrowEnd = CGPoint(x: bodyRect.midX + w * 0.258, y: bodyRect.midY + w * 0.212)

    let tailW = w * (isTiny ? 0.044 : 0.024)
    let neckW = w * (isTiny ? 0.072 : 0.050)
    let headLen = w * (isTiny ? 0.195 : 0.172)
    let headW = w * (isTiny ? 0.195 : 0.162)
    let notch = headLen * 0.29

    let arrowPath = makePrecisionArrowPath(
        start: arrowStart,
        end: arrowEnd,
        tailWidth: tailW,
        neckWidth: neckW,
        headLength: headLen,
        headWidth: headW,
        notchInset: notch
    )

    // Floating elevation drop shadow under arrow
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -w * 0.022),
        blur: w * 0.050,
        color: CGColor(colorSpace: colorSpace, components: [0.02, 0.02, 0.08, 0.68])!
    )
    ctx.addPath(arrowPath)
    ctx.setFillColor(CGColor(colorSpace: colorSpace, components: [0.98, 0.36, 0.34, 1.0])!)
    ctx.fillPath()
    ctx.restoreGState()

    // Subtle luminous coral-amber aura radiating from arrow
    if !isTiny {
        ctx.saveGState()
        ctx.setShadow(
            offset: .zero,
            blur: w * 0.036,
            color: CGColor(colorSpace: colorSpace, components: [1.0, 0.38, 0.34, 0.40])!
        )
        ctx.addPath(arrowPath)
        ctx.setFillColor(CGColor(colorSpace: colorSpace, components: [1.0, 0.40, 0.34, 0.26])!)
        ctx.fillPath()
        ctx.restoreGState()
    }

    // Jewel-like gradient fill (deep ruby-rose -> vivid vermilion coral -> luminous amber-peach tip)
    ctx.saveGState()
    ctx.addPath(arrowPath)
    ctx.clip()
    let arrowGrad = makeGradient(
        colorSpace,
        [
            (0.90, 0.16, 0.35, 1.0), // Rich ruby-rose tail
            (1.00, 0.32, 0.28, 1.0), // Vivid vermilion coral
            (1.00, 0.56, 0.32, 1.0), // Luminous warm coral-amber
            (1.00, 0.80, 0.60, 1.0)  // Specular peach-gold tip
        ],
        [0.0, 0.36, 0.76, 1.0]
    )
    ctx.drawLinearGradient(
        arrowGrad,
        start: arrowStart,
        end: arrowEnd,
        options: []
    )

    // Upper-left specular glass bevel ridge inside arrow
    if !isTiny {
        let sheenGrad = makeGradient(
            colorSpace,
            [
                (1.0, 0.97, 0.93, 0.52),
                (1.0, 0.88, 0.80, 0.08),
                (1.0, 0.85, 0.75, 0.0)
            ],
            [0.0, 0.42, 1.0]
        )
        let dx = arrowEnd.x - arrowStart.x
        let dy = arrowEnd.y - arrowStart.y
        let len = hypot(dx, dy)
        let nx = -dy / len
        let ny = dx / len
        ctx.drawLinearGradient(
            sheenGrad,
            start: CGPoint(x: arrowEnd.x + nx * headW * 0.46, y: arrowEnd.y + ny * headW * 0.46),
            end: CGPoint(x: arrowStart.x - nx * headW * 0.14, y: arrowStart.y - ny * headW * 0.14),
            options: []
        )
    }
    ctx.restoreGState()

    // Crisp hairline specular inner rim around arrow
    if !isTiny {
        ctx.saveGState()
        ctx.addPath(arrowPath)
        ctx.clip()
        ctx.addPath(arrowPath)
        ctx.setLineWidth(max(1.0, w * 0.0068))
        ctx.setLineJoin(.round)
        ctx.setStrokeColor(CGColor(colorSpace: colorSpace, components: [1.0, 0.94, 0.88, 0.52])!)
        ctx.strokePath()
        ctx.restoreGState()
    }

    // Subtle crisp selection anchor dot (precision vector control handle)
    let outerDotR = w * (isTiny ? 0.064 : 0.039)
    let innerDotR = w * (isTiny ? 0.030 : 0.0185)
    let outerDotRect = CGRect(x: anchorPt.x - outerDotR, y: anchorPt.y - outerDotR, width: outerDotR * 2, height: outerDotR * 2)
    let innerDotRect = CGRect(x: anchorPt.x - innerDotR, y: anchorPt.y - innerDotR, width: innerDotR * 2, height: innerDotR * 2)

    if !isTiny {
        let haloR = outerDotR * 1.85
        let anchorHalo = makeGradient(
            colorSpace,
            [
                (1.0, 0.58, 0.52, 0.24),
                (1.0, 0.42, 0.46, 0.0)
            ],
            [0.0, 1.0]
        )
        ctx.drawRadialGradient(
            anchorHalo,
            startCenter: anchorPt,
            startRadius: outerDotR * 0.65,
            endCenter: anchorPt,
            endRadius: haloR,
            options: []
        )
    }

    // Crisp white vector anchor ring with subtle drop shadow
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -w * 0.010),
        blur: w * 0.022,
        color: CGColor(colorSpace: colorSpace, components: [0.01, 0.02, 0.08, 0.60])!
    )
    ctx.setFillColor(CGColor(colorSpace: colorSpace, components: [0.99, 0.99, 1.0, 0.98])!)
    ctx.fillEllipse(in: outerDotRect)
    ctx.restoreGState()

    // Coral jewel inner center dot
    ctx.saveGState()
    let coreGrad = makeGradient(
        colorSpace,
        [
            (1.00, 0.56, 0.40, 1.0),
            (0.92, 0.20, 0.36, 1.0)
        ],
        [0.0, 1.0]
    )
    ctx.addEllipse(in: innerDotRect)
    ctx.clip()
    ctx.drawLinearGradient(
        coreGrad,
        start: CGPoint(x: innerDotRect.minX, y: innerDotRect.maxY),
        end: CGPoint(x: innerDotRect.maxX, y: innerDotRect.minY),
        options: []
    )
    ctx.restoreGState()

    // 6. Liquid Glass Inner Specular Bevel & Crisp Top Rim Highlight
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.setLineWidth(max(1.5, w * 0.024))
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    let innerBevelGrad = makeGradient(
        colorSpace,
        [
            (0.90, 0.95, 1.0, 0.14),
            (0.50, 0.62, 1.0, 0.025),
            (0.45, 0.54, 1.0, 0.09)
        ],
        [0.0, 0.50, 1.0]
    )
    ctx.drawLinearGradient(
        innerBevelGrad,
        start: CGPoint(x: bodyRect.midX, y: bodyRect.maxY),
        end: CGPoint(x: bodyRect.midX, y: bodyRect.minY),
        options: []
    )
    ctx.restoreGState()

    // Razor-crisp top specular catchlight rim (signature macOS 26 Tahoe glass edge)
    ctx.saveGState()
    let rimW = max(isTiny ? 1.0 : 1.5, w * 0.0080)
    ctx.addPath(squircle)
    ctx.setLineWidth(rimW)
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    let rimGrad = makeGradient(
        colorSpace,
        [
            (0.96, 0.99, 1.0, 0.64),  // Crisp specular top catchlight
            (0.72, 0.82, 1.0, 0.22),  // Soft cool shoulder
            (0.42, 0.52, 0.90, 0.08), // Quiet side edge
            (0.58, 0.66, 1.0, 0.24)   // Subtle bottom glass bounce
        ],
        [0.0, 0.22, 0.68, 1.0]
    )
    ctx.drawLinearGradient(
        rimGrad,
        start: CGPoint(x: bodyRect.midX, y: bodyRect.maxY),
        end: CGPoint(x: bodyRect.midX, y: bodyRect.minY),
        options: []
    )
    ctx.restoreGState()

    // Unclip for delicate outer hairline edge anchor (keeps silhouette crisp on pure white backdrops)
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.setLineWidth(max(0.5, w * 0.0028))
    ctx.setStrokeColor(CGColor(colorSpace: colorSpace, components: [0.02, 0.03, 0.08, isTiny ? 0.26 : 0.20])!)
    ctx.strokePath()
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
