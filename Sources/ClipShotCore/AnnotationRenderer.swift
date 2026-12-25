import Foundation
import CoreGraphics
import CoreImage
import CoreText
import ImageIO
import UniformTypeIdentifiers
import AppKit

public enum AnnotationRenderer {
    private static let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    /// Renders the full annotated, cropped, and scaled `CGImage`.
    public static func render(
        image: CGImage,
        annotations: [AnnotationItem],
        cropRect: CGRect?,
        exportScale: ExportScale
    ) -> CGImage? {
        let width = image.width
        let height = image.height
        guard width > 0, height > 0 else { return nil }

        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        // Convert to top-left origin so drawing matches the live canvas exactly.
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: 1, y: -1)

        // Draw base image upright inside flipped context.
        ctx.saveGState()
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        ctx.restoreGState()

        renderAnnotationsLayer(in: ctx, baseImage: image, annotations: annotations)

        guard let composited = ctx.makeImage() else { return nil }

        // Apply crop if valid.
        let imageBounds = CGRect(x: 0, y: 0, width: width, height: height)
        let croppedImage: CGImage
        if let cropRect {
            let clamped = cropRect.standardized.integral.intersection(imageBounds)
            if !clamped.isNull, clamped.width >= 2, clamped.height >= 2,
               let sub = composited.cropping(to: clamped) {
                croppedImage = sub
            } else {
                croppedImage = composited
            }
        } else {
            croppedImage = composited
        }

        // Apply export scale (.twoX keeps native pixels, .oneX scales to 50%).
        let factor = exportScale.scaleFactor
        guard abs(factor - 1.0) > 0.001 else {
            return croppedImage
        }

        let targetW = max(1, Int(round(Double(croppedImage.width) * factor)))
        let targetH = max(1, Int(round(Double(croppedImage.height) * factor)))

        guard let scaledCtx = CGContext(
            data: nil,
            width: targetW,
            height: targetH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return croppedImage
        }
        scaledCtx.interpolationQuality = .high
        scaledCtx.draw(croppedImage, in: CGRect(x: 0, y: 0, width: targetW, height: targetH))
        return scaledCtx.makeImage() ?? croppedImage
    }

    /// Renders all annotation layers onto an already-flipped (top-left origin) `CGContext`.
    /// Call this from both offscreen export rendering and the live canvas for 100% WYSIWYG parity.
    public static func renderAnnotationsLayer(
        in ctx: CGContext,
        baseImage: CGImage,
        annotations: [AnnotationItem]
    ) {
        let imageSize = CGSize(width: baseImage.width, height: baseImage.height)

        // 1. Redactions (pixelate, blur, solid)
        let redactions = annotations.filter {
            if case .redaction = $0.kind { return true }
            return false
        }
        for item in redactions {
            drawRedaction(item, in: ctx, baseImage: baseImage)
        }

        // 2. Spotlights (single even-odd scrim so multiple spotlights never double-darken)
        let spotlights = annotations.compactMap { item -> (CGRect, CGFloat, CGFloat)? in
            if case let .spotlight(rect, radius, dimOpacity) = item.kind {
                return (rect.standardized, radius, dimOpacity)
            }
            return nil
        }
        if !spotlights.isEmpty {
            let maxDim = spotlights.map(\.2).max() ?? 0.6
            ctx.saveGState()
            let path = CGMutablePath()
            path.addRect(CGRect(origin: .zero, size: imageSize))
            for (rect, radius, _) in spotlights {
                let clampedRadius = min(radius, min(rect.width, rect.height) / 2)
                if clampedRadius > 0 {
                    path.addRoundedRect(in: rect, cornerWidth: clampedRadius, cornerHeight: clampedRadius)
                } else {
                    path.addRect(rect)
                }
            }
            ctx.addPath(path)
            ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: maxDim))
            ctx.fillPath(using: .evenOdd)

            // Crisp subtle border around highlighted regions
            ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.35))
            ctx.setLineWidth(1.5)
            for (rect, radius, _) in spotlights {
                let clampedRadius = min(radius, min(rect.width, rect.height) / 2)
                let borderPath = CGPath(roundedRect: rect, cornerWidth: clampedRadius, cornerHeight: clampedRadius, transform: nil)
                ctx.addPath(borderPath)
                ctx.strokePath()
            }
            ctx.restoreGState()
        }

        // 3. Highlighters (multiply blend mode, soft alpha)
        for item in annotations {
            if case let .highlighter(points) = item.kind {
                drawHighlighter(points: points, color: item.color, strokeWidth: item.strokeWidth, in: ctx)
            }
        }

        // 4. Shapes, Lines, Pen, Arrows
        for item in annotations {
            switch item.kind {
            case let .rectangle(rect, radius, filled):
                drawRectangle(rect: rect, cornerRadius: radius, filled: filled, color: item.color, strokeWidth: item.strokeWidth, in: ctx)
            case let .ellipse(rect, filled):
                drawEllipse(rect: rect, filled: filled, color: item.color, strokeWidth: item.strokeWidth, in: ctx)
            case let .line(start, end):
                drawLine(from: start, to: end, color: item.color, strokeWidth: item.strokeWidth, in: ctx)
            case let .pen(points):
                drawPen(points: points, color: item.color, strokeWidth: item.strokeWidth, in: ctx)
            case let .arrow(start, end):
                drawArrow(from: start, to: end, color: item.color, strokeWidth: item.strokeWidth, in: ctx)
            default:
                break
            }
        }

        // 5. Text annotations
        for item in annotations {
            if case let .text(origin, content, fontSize, hasBackground) = item.kind {
                drawText(origin: origin, content: content, fontSize: fontSize, hasBackground: hasBackground, color: item.color, in: ctx)
            }
        }

        // 6. Step counter badges
        for item in annotations {
            if case let .step(center, number, radius) = item.kind {
                drawStep(center: center, number: number, radius: radius, color: item.color, in: ctx)
            }
        }
    }

    // MARK: - Individual Drawing Primitives

    private static func drawRedaction(_ item: AnnotationItem, in ctx: CGContext, baseImage: CGImage) {
        guard case let .redaction(rawRect, style, intensity) = item.kind else { return }
        let imageBounds = CGRect(x: 0, y: 0, width: baseImage.width, height: baseImage.height)
        let rect = rawRect.standardized.intersection(imageBounds)
        guard !rect.isNull, rect.width >= 2, rect.height >= 2 else { return }

        ctx.saveGState()
        let cornerRadius = min(4.0, min(rect.width, rect.height) * 0.15)
        let clipPath = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
        ctx.addPath(clipPath)
        ctx.clip()

        switch style {
        case .solid:
            ctx.setFillColor(item.color.cgColor)
            ctx.fill(rect)

        case .pixelate, .blur:
            // Convert top-left origin rect to CoreImage bottom-left origin coordinates.
            let ciRect = CGRect(
                x: rect.minX,
                y: CGFloat(baseImage.height) - rect.maxY,
                width: rect.width,
                height: rect.height
            )
            let ciImage = CIImage(cgImage: baseImage)
            let filtered: CIImage?

            if style == .pixelate {
                let blockSize = max(5.0, min(24.0, 5.0 + intensity * 17.0))
                let filter = CIFilter(name: "CIPixellate")
                filter?.setValue(ciImage.clampedToExtent(), forKey: kCIInputImageKey)
                filter?.setValue(blockSize, forKey: kCIInputScaleKey)
                filter?.setValue(CIVector(x: ciRect.midX, y: ciRect.midY), forKey: kCIInputCenterKey)
                filtered = filter?.outputImage?.cropped(to: ciRect)
            } else {
                let blurRadius = max(4.0, min(28.0, 4.0 + intensity * 20.0))
                let filter = CIFilter(name: "CIGaussianBlur")
                filter?.setValue(ciImage.clampedToExtent(), forKey: kCIInputImageKey)
                filter?.setValue(blurRadius, forKey: kCIInputRadiusKey)
                filtered = filter?.outputImage?.cropped(to: ciRect)
            }

            if let filtered, let patch = ciContext.createCGImage(filtered, from: ciRect) {
                // Draw patch upright inside flipped context.
                ctx.translateBy(x: rect.minX, y: rect.maxY)
                ctx.scaleBy(x: 1, y: -1)
                ctx.draw(patch, in: CGRect(origin: .zero, size: rect.size))
            } else {
                ctx.setFillColor(item.color.cgColor)
                ctx.fill(rect)
            }
        }

        ctx.restoreGState()
    }

    private static func drawHighlighter(points: [CGPoint], color: AnnotationColor, strokeWidth: CGFloat, in ctx: CGContext) {
        guard !points.isEmpty else { return }
        ctx.saveGState()
        ctx.setBlendMode(.multiply)
        ctx.setStrokeColor(color.withAlpha(0.38).cgColor)
        ctx.setLineWidth(max(12, strokeWidth * 4.2))
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        addSmoothPath(points: points, in: ctx)
        ctx.strokePath()
        ctx.restoreGState()
    }

    private static func drawPen(points: [CGPoint], color: AnnotationColor, strokeWidth: CGFloat, in ctx: CGContext) {
        guard !points.isEmpty else { return }
        ctx.saveGState()
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(strokeWidth)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        addSmoothPath(points: points, in: ctx)
        ctx.strokePath()
        ctx.restoreGState()
    }

    private static func addSmoothPath(points: [CGPoint], in ctx: CGContext) {
        guard let first = points.first else { return }
        ctx.beginPath()
        if points.count == 1 {
            ctx.move(to: first)
            ctx.addLine(to: CGPoint(x: first.x + 0.1, y: first.y + 0.1))
            return
        }
        ctx.move(to: first)
        if points.count == 2 {
            ctx.addLine(to: points[1])
            return
        }
        for i in 1..<(points.count - 1) {
            let current = points[i]
            let next = points[i + 1]
            let mid = CGPoint(x: (current.x + next.x) * 0.5, y: (current.y + next.y) * 0.5)
            ctx.addQuadCurve(to: mid, control: current)
        }
        if let last = points.last {
            ctx.addLine(to: last)
        }
    }

    private static func drawLine(from start: CGPoint, to end: CGPoint, color: AnnotationColor, strokeWidth: CGFloat, in ctx: CGContext) {
        ctx.saveGState()
        applySubtleShadow(in: ctx, strength: 0.22)
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(strokeWidth)
        ctx.setLineCap(.round)
        ctx.beginPath()
        ctx.move(to: start)
        ctx.addLine(to: end)
        ctx.strokePath()
        ctx.restoreGState()
    }

    private static func drawArrow(from start: CGPoint, to end: CGPoint, color: AnnotationColor, strokeWidth: CGFloat, in ctx: CGContext) {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let length = hypot(dx, dy)
        guard length >= 2 else { return }

        let angle = atan2(dy, dx)
        let headLength = min(length * 0.65, max(16.0, strokeWidth * 3.8))
        let headWidth = headLength * 0.78
        let shaftEnd = CGPoint(
            x: end.x - cos(angle) * headLength * 0.72,
            y: end.y - sin(angle) * headLength * 0.72
        )

        let leftWing = CGPoint(
            x: end.x - cos(angle) * headLength + sin(angle) * headWidth * 0.5,
            y: end.y - sin(angle) * headLength - cos(angle) * headWidth * 0.5
        )
        let rightWing = CGPoint(
            x: end.x - cos(angle) * headLength - sin(angle) * headWidth * 0.5,
            y: end.y - sin(angle) * headLength + cos(angle) * headWidth * 0.5
        )

        ctx.saveGState()
        applySubtleShadow(in: ctx, strength: 0.26)
        ctx.setStrokeColor(color.cgColor)
        ctx.setFillColor(color.cgColor)
        ctx.setLineWidth(strokeWidth)
        ctx.setLineCap(.round)

        // Tapered CleanShot-like feel: start slightly narrower, meet head cleanly.
        ctx.beginPath()
        ctx.move(to: start)
        ctx.addLine(to: shaftEnd)
        ctx.strokePath()

        ctx.beginPath()
        ctx.move(to: end)
        ctx.addLine(to: leftWing)
        ctx.addLine(to: shaftEnd)
        ctx.addLine(to: rightWing)
        ctx.closePath()
        ctx.fillPath()
        ctx.restoreGState()
    }

    private static func drawRectangle(rect: CGRect, cornerRadius: CGFloat, filled: Bool, color: AnnotationColor, strokeWidth: CGFloat, in ctx: CGContext) {
        let r = rect.standardized
        guard r.width >= 1, r.height >= 1 else { return }
        let radius = min(cornerRadius, min(r.width, r.height) * 0.5)
        let path = CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)

        ctx.saveGState()
        applySubtleShadow(in: ctx, strength: 0.2)
        ctx.addPath(path)
        if filled {
            ctx.setFillColor(color.cgColor)
            ctx.fillPath()
        } else {
            ctx.setStrokeColor(color.cgColor)
            ctx.setLineWidth(strokeWidth)
            ctx.setLineJoin(.round)
            ctx.strokePath()
        }
        ctx.restoreGState()
    }

    private static func drawEllipse(rect: CGRect, filled: Bool, color: AnnotationColor, strokeWidth: CGFloat, in ctx: CGContext) {
        let r = rect.standardized
        guard r.width >= 1, r.height >= 1 else { return }

        ctx.saveGState()
        applySubtleShadow(in: ctx, strength: 0.2)
        ctx.addEllipse(in: r)
        if filled {
            ctx.setFillColor(color.cgColor)
            ctx.fillPath()
        } else {
            ctx.setStrokeColor(color.cgColor)
            ctx.setLineWidth(strokeWidth)
            ctx.strokePath()
        }
        ctx.restoreGState()
    }

    private static func drawText(origin: CGPoint, content: String, fontSize: CGFloat, hasBackground: Bool, color: AnnotationColor, in ctx: CGContext) {
        guard !content.isEmpty else { return }

        let font = NSFont.systemFont(ofSize: fontSize, weight: .semibold)
        let textColor: NSColor
        if hasBackground {
            textColor = color.luminance > 0.72 ? NSColor(red: 0.08, green: 0.08, blue: 0.09, alpha: 1.0) : .white
        } else {
            textColor = NSColor(cgColor: color.cgColor) ?? .white
        }

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = fontSize * 0.1

        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor,
            .paragraphStyle: paragraph
        ]
        let attrString = NSAttributedString(string: content, attributes: attributes)
        let measured = attrString.boundingRect(
            with: CGSize(width: 4000, height: 4000),
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        )

        let padX: CGFloat = hasBackground ? fontSize * 0.45 : 0
        let padY: CGFloat = hasBackground ? fontSize * 0.24 : 0
        let pillRect = CGRect(
            x: origin.x,
            y: origin.y,
            width: ceil(measured.width) + padX * 2,
            height: ceil(measured.height) + padY * 2
        )

        ctx.saveGState()
        if hasBackground {
            applySubtleShadow(in: ctx, strength: 0.28)
            let radius = min(fontSize * 0.32, pillRect.height * 0.35)
            let path = CGPath(roundedRect: pillRect, cornerWidth: radius, cornerHeight: radius, transform: nil)
            ctx.addPath(path)
            ctx.setFillColor(color.cgColor)
            ctx.fillPath()
        } else {
            applySubtleShadow(in: ctx, strength: 0.45)
        }

        // Draw NSAttributedString using a flipped graphics context so text renders upright.
        let nsContext = NSGraphicsContext(cgContext: ctx, flipped: true)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsContext
        let drawRect = CGRect(
            x: origin.x + padX,
            y: origin.y + padY,
            width: ceil(measured.width) + 2,
            height: ceil(measured.height) + 2
        )
        attrString.draw(in: drawRect)
        NSGraphicsContext.restoreGraphicsState()
        ctx.restoreGState()
    }

    private static func drawStep(center: CGPoint, number: Int, radius: CGFloat, color: AnnotationColor, in ctx: CGContext) {
        let circleRect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)

        ctx.saveGState()
        applySubtleShadow(in: ctx, strength: 0.35)

        // Outer filled badge
        ctx.setFillColor(color.cgColor)
        ctx.fillEllipse(in: circleRect)

        // White border ring
        ctx.setShadow(offset: .zero, blur: 0, color: nil)
        ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.95))
        ctx.setLineWidth(max(2.0, radius * 0.14))
        ctx.strokeEllipse(in: circleRect.insetBy(dx: radius * 0.07, dy: radius * 0.07))

        // Number centered inside badge
        let label = "\(number)"
        let fontScale: CGFloat = label.count >= 2 ? 0.95 : 1.15
        let font = NSFont.systemFont(ofSize: radius * fontScale, weight: .bold)
        let textColor: NSColor = color.luminance > 0.72 ? NSColor(red: 0.08, green: 0.08, blue: 0.09, alpha: 1.0) : .white
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor
        ]
        let attrStr = NSAttributedString(string: label, attributes: attrs)
        let size = attrStr.size()
        let textRect = CGRect(
            x: center.x - size.width * 0.5,
            y: center.y - size.height * 0.5,
            width: size.width,
            height: size.height
        )

        let nsContext = NSGraphicsContext(cgContext: ctx, flipped: true)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsContext
        attrStr.draw(in: textRect)
        NSGraphicsContext.restoreGraphicsState()

        ctx.restoreGState()
    }

    private static func applySubtleShadow(in ctx: CGContext, strength: CGFloat) {
        ctx.setShadow(
            offset: CGSize(width: 0, height: 2),
            blur: 5,
            color: CGColor(red: 0, green: 0, blue: 0, alpha: strength)
        )
    }

    // MARK: - Encoding

    public static func encode(
        cgImage: CGImage,
        format: ExportFormat,
        jpegQuality: Double,
        exportScale: ExportScale
    ) -> Data? {
        let data = NSMutableData()
        let utType: UTType = (format == .png) ? .png : .jpeg
        guard let destination = CGImageDestinationCreateWithData(data, utType.identifier as CFString, 1, nil) else {
            return nil
        }

        let dpi = exportScale.dpi
        var properties: [CFString: Any] = [
            kCGImagePropertyDPIWidth: dpi,
            kCGImagePropertyDPIHeight: dpi
        ]
        if format == .jpeg {
            properties[kCGImageDestinationLossyCompressionQuality] = min(max(jpegQuality, 0.3), 1.0)
        }

        CGImageDestinationAddImage(destination, cgImage, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            return nil
        }
        return data as Data
    }
}
