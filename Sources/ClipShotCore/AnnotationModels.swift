import Foundation
import CoreGraphics
import AppKit

// MARK: - Tools & Styles

public enum AnnotationTool: String, CaseIterable, Identifiable, Codable, Sendable {
    case select
    case arrow
    case rectangle
    case ellipse
    case line
    case pen
    case highlighter
    case text
    case redact
    case step
    case spotlight
    case crop

    public var id: String { rawValue }

    public var shortcutKey: Character {
        switch self {
        case .select: return "v"
        case .arrow: return "a"
        case .rectangle: return "r"
        case .ellipse: return "o"
        case .line: return "l"
        case .pen: return "p"
        case .highlighter: return "h"
        case .text: return "t"
        case .redact: return "b"
        case .step: return "n"
        case .spotlight: return "s"
        case .crop: return "c"
        }
    }

    public var systemImage: String {
        switch self {
        case .select: return "cursorarrow"
        case .arrow: return "arrow.up.right"
        case .rectangle: return "rectangle"
        case .ellipse: return "circle"
        case .line: return "line.diagonal"
        case .pen: return "pencil.tip"
        case .highlighter: return "highlighter"
        case .text: return "textformat"
        case .redact: return "checkerboard.rectangle"
        case .step: return "1.circle.fill"
        case .spotlight: return "flashlight.on.fill"
        case .crop: return "crop"
        }
    }

    public var tooltip: String {
        switch self {
        case .select: return L10n.toolSelect
        case .arrow: return L10n.toolArrow
        case .rectangle: return L10n.toolRectangle
        case .ellipse: return L10n.toolEllipse
        case .line: return L10n.toolLine
        case .pen: return L10n.toolPen
        case .highlighter: return L10n.toolHighlighter
        case .text: return L10n.toolText
        case .redact: return L10n.toolRedact
        case .step: return L10n.toolStep
        case .spotlight: return L10n.toolSpotlight
        case .crop: return L10n.toolCrop
        }
    }

    public static func fromShortcut(_ character: Character) -> AnnotationTool? {
        let lower = Character(character.lowercased())
        return allCases.first { $0.shortcutKey == lower }
    }
}

public enum RedactionStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case pixelate
    case blur
    case solid

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .pixelate: return L10n.pixelate
        case .blur: return L10n.blur
        case .solid: return L10n.solid
        }
    }

    public var systemImage: String {
        switch self {
        case .pixelate: return "checkerboard.rectangle"
        case .blur: return "drop.halffull"
        case .solid: return "rectangle.fill"
        }
    }
}

public struct AnnotationColor: Codable, Equatable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double
    public var alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1.0) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    public var cgColor: CGColor {
        CGColor(red: red, green: green, blue: blue, alpha: alpha)
    }

    public func withAlpha(_ newAlpha: Double) -> AnnotationColor {
        AnnotationColor(red: red, green: green, blue: blue, alpha: newAlpha)
    }

    public static let red = AnnotationColor(red: 1.0, green: 0.231, blue: 0.188)
    public static let orange = AnnotationColor(red: 1.0, green: 0.584, blue: 0.0)
    public static let yellow = AnnotationColor(red: 1.0, green: 0.8, blue: 0.0)
    public static let green = AnnotationColor(red: 0.204, green: 0.78, blue: 0.349)
    public static let blue = AnnotationColor(red: 0.0, green: 0.478, blue: 1.0)
    public static let purple = AnnotationColor(red: 0.686, green: 0.322, blue: 0.871)
    public static let white = AnnotationColor(red: 1.0, green: 1.0, blue: 1.0)
    public static let black = AnnotationColor(red: 0.08, green: 0.08, blue: 0.09)

    public static let palette: [AnnotationColor] = [
        .red, .orange, .yellow, .green, .blue, .purple, .white, .black
    ]

    public var luminance: Double {
        0.299 * red + 0.587 * green + 0.114 * blue
    }
}

public enum ResizeHandle: String, CaseIterable, Equatable, Sendable {
    case topLeft
    case top
    case topRight
    case right
    case bottomRight
    case bottom
    case bottomLeft
    case left
    case startPoint
    case endPoint
}

public struct AnnotationHandle: Equatable, Sendable {
    public let handle: ResizeHandle
    public let position: CGPoint

    public init(handle: ResizeHandle, position: CGPoint) {
        self.handle = handle
        self.position = position
    }
}

// MARK: - Annotation Geometry & Model

public enum AnnotationKind: Codable, Equatable, Sendable {
    case arrow(start: CGPoint, end: CGPoint)
    case line(start: CGPoint, end: CGPoint)
    case rectangle(rect: CGRect, cornerRadius: CGFloat, filled: Bool)
    case ellipse(rect: CGRect, filled: Bool)
    case pen(points: [CGPoint])
    case highlighter(points: [CGPoint])
    case text(origin: CGPoint, content: String, fontSize: CGFloat, hasBackground: Bool)
    case redaction(rect: CGRect, style: RedactionStyle, intensity: CGFloat)
    case step(center: CGPoint, number: Int, radius: CGFloat)
    case spotlight(rect: CGRect, cornerRadius: CGFloat, dimOpacity: CGFloat)
}

public struct AnnotationItem: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var kind: AnnotationKind
    public var color: AnnotationColor
    public var strokeWidth: CGFloat

    public init(
        id: UUID = UUID(),
        kind: AnnotationKind,
        color: AnnotationColor,
        strokeWidth: CGFloat
    ) {
        self.id = id
        self.kind = kind
        self.color = color
        self.strokeWidth = strokeWidth
    }

    public static func estimatedTextSize(content: String, fontSize: CGFloat, hasBackground: Bool) -> CGSize {
        let measureString = content.isEmpty ? " " : content
        let font = NSFont.systemFont(ofSize: fontSize, weight: .semibold)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = fontSize * 0.1
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .paragraphStyle: paragraph
        ]
        let attrString = NSAttributedString(string: measureString, attributes: attributes)
        let measured = attrString.boundingRect(
            with: CGSize(width: 4000, height: 4000),
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        )
        let padX: CGFloat = hasBackground ? fontSize * 0.45 : 0
        let padY: CGFloat = hasBackground ? fontSize * 0.24 : 0
        return CGSize(
            width: max(ceil(measured.width) + padX * 2, hasBackground ? fontSize * 0.9 : 4),
            height: max(ceil(measured.height) + padY * 2, ceil(fontSize * 1.2))
        )
    }

    public var boundingBox: CGRect {
        switch kind {
        case let .arrow(start, end), let .line(start, end):
            return Self.normalizedRect(from: start, to: end).insetBy(dx: -max(strokeWidth, 4), dy: -max(strokeWidth, 4))
        case let .rectangle(rect, _, _):
            return rect.standardized
        case let .ellipse(rect, _):
            return rect.standardized
        case let .pen(points), let .highlighter(points):
            guard let first = points.first else { return .zero }
            var minX = first.x, maxX = first.x, minY = first.y, maxY = first.y
            for p in points.dropFirst() {
                minX = min(minX, p.x)
                maxX = max(maxX, p.x)
                minY = min(minY, p.y)
                maxY = max(maxY, p.y)
            }
            return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
                .insetBy(dx: -strokeWidth, dy: -strokeWidth)
        case let .text(origin, content, fontSize, hasBackground):
            let size = Self.estimatedTextSize(content: content, fontSize: fontSize, hasBackground: hasBackground)
            return CGRect(origin: origin, size: size)
        case let .redaction(rect, _, _):
            return rect.standardized
        case let .step(center, _, radius):
            return CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        case let .spotlight(rect, _, _):
            return rect.standardized
        }
    }

    public var handles: [AnnotationHandle] {
        switch kind {
        case let .arrow(start, end), let .line(start, end):
            return [
                AnnotationHandle(handle: .startPoint, position: start),
                AnnotationHandle(handle: .endPoint, position: end)
            ]
        case .rectangle, .ellipse, .redaction, .spotlight:
            let r = boundingBox
            return Self.rectHandles(for: r)
        case .pen, .highlighter, .text, .step:
            return []
        }
    }

    public static func rectHandles(for rect: CGRect) -> [AnnotationHandle] {
        let r = rect.standardized
        return [
            AnnotationHandle(handle: .topLeft, position: CGPoint(x: r.minX, y: r.minY)),
            AnnotationHandle(handle: .top, position: CGPoint(x: r.midX, y: r.minY)),
            AnnotationHandle(handle: .topRight, position: CGPoint(x: r.maxX, y: r.minY)),
            AnnotationHandle(handle: .right, position: CGPoint(x: r.maxX, y: r.midY)),
            AnnotationHandle(handle: .bottomRight, position: CGPoint(x: r.maxX, y: r.maxY)),
            AnnotationHandle(handle: .bottom, position: CGPoint(x: r.midX, y: r.maxY)),
            AnnotationHandle(handle: .bottomLeft, position: CGPoint(x: r.minX, y: r.maxY)),
            AnnotationHandle(handle: .left, position: CGPoint(x: r.minX, y: r.midY))
        ]
    }

    public func hitTest(point: CGPoint, tolerance: CGFloat = 10) -> Bool {
        switch kind {
        case let .arrow(start, end), let .line(start, end):
            return Self.distance(from: point, toSegmentFrom: start, to: end) <= max(tolerance, strokeWidth * 0.75 + 6)
        case let .rectangle(rect, _, filled):
            let r = rect.standardized
            if filled {
                return r.insetBy(dx: -tolerance, dy: -tolerance).contains(point)
            }
            let outer = r.insetBy(dx: -tolerance, dy: -tolerance)
            let inner = r.insetBy(dx: tolerance, dy: tolerance)
            return outer.contains(point) && (inner.isNull || inner.isEmpty || !inner.contains(point))
        case let .ellipse(rect, filled):
            let r = rect.standardized
            guard r.width > 0, r.height > 0 else { return false }
            let rx = r.width / 2
            let ry = r.height / 2
            let dx = (point.x - r.midX)
            let dy = (point.y - r.midY)
            let normOuter = (dx * dx) / pow(rx + tolerance, 2) + (dy * dy) / pow(ry + tolerance, 2)
            if filled {
                return normOuter <= 1.0
            }
            let innerRX = max(rx - tolerance, 0.001)
            let innerRY = max(ry - tolerance, 0.001)
            let normInner = (dx * dx) / (innerRX * innerRX) + (dy * dy) / (innerRY * innerRY)
            return normOuter <= 1.0 && (rx <= tolerance || ry <= tolerance || normInner >= 1.0)
        case let .pen(points), let .highlighter(points):
            guard !points.isEmpty else { return false }
            let hitThreshold = max(tolerance, strokeWidth * 0.65 + 4)
            if points.count == 1 {
                return hypot(point.x - points[0].x, point.y - points[0].y) <= hitThreshold
            }
            for i in 0..<(points.count - 1) {
                if Self.distance(from: point, toSegmentFrom: points[i], to: points[i + 1]) <= hitThreshold {
                    return true
                }
            }
            return false
        case .text:
            return boundingBox.insetBy(dx: -tolerance * 0.6, dy: -tolerance * 0.6).contains(point)
        case let .redaction(rect, _, _), let .spotlight(rect, _, _):
            return rect.standardized.insetBy(dx: -tolerance * 0.5, dy: -tolerance * 0.5).contains(point)
        case let .step(center, _, radius):
            return hypot(point.x - center.x, point.y - center.y) <= radius + tolerance * 0.6
        }
    }

    public func translated(by delta: CGSize) -> AnnotationItem {
        var copy = self
        switch kind {
        case let .arrow(start, end):
            copy.kind = .arrow(
                start: CGPoint(x: start.x + delta.width, y: start.y + delta.height),
                end: CGPoint(x: end.x + delta.width, y: end.y + delta.height)
            )
        case let .line(start, end):
            copy.kind = .line(
                start: CGPoint(x: start.x + delta.width, y: start.y + delta.height),
                end: CGPoint(x: end.x + delta.width, y: end.y + delta.height)
            )
        case let .rectangle(rect, cornerRadius, filled):
            copy.kind = .rectangle(rect: rect.offsetBy(dx: delta.width, dy: delta.height), cornerRadius: cornerRadius, filled: filled)
        case let .ellipse(rect, filled):
            copy.kind = .ellipse(rect: rect.offsetBy(dx: delta.width, dy: delta.height), filled: filled)
        case let .pen(points):
            copy.kind = .pen(points: points.map { CGPoint(x: $0.x + delta.width, y: $0.y + delta.height) })
        case let .highlighter(points):
            copy.kind = .highlighter(points: points.map { CGPoint(x: $0.x + delta.width, y: $0.y + delta.height) })
        case let .text(origin, content, fontSize, hasBackground):
            copy.kind = .text(
                origin: CGPoint(x: origin.x + delta.width, y: origin.y + delta.height),
                content: content,
                fontSize: fontSize,
                hasBackground: hasBackground
            )
        case let .redaction(rect, style, intensity):
            copy.kind = .redaction(rect: rect.offsetBy(dx: delta.width, dy: delta.height), style: style, intensity: intensity)
        case let .step(center, number, radius):
            copy.kind = .step(center: CGPoint(x: center.x + delta.width, y: center.y + delta.height), number: number, radius: radius)
        case let .spotlight(rect, cornerRadius, dimOpacity):
            copy.kind = .spotlight(rect: rect.offsetBy(dx: delta.width, dy: delta.height), cornerRadius: cornerRadius, dimOpacity: dimOpacity)
        }
        return copy
    }

    public func resized(handle: ResizeHandle, to point: CGPoint) -> AnnotationItem {
        var copy = self
        switch kind {
        case let .arrow(start, end):
            if handle == .startPoint {
                copy.kind = .arrow(start: point, end: end)
            } else if handle == .endPoint {
                copy.kind = .arrow(start: start, end: point)
            }
        case let .line(start, end):
            if handle == .startPoint {
                copy.kind = .line(start: point, end: end)
            } else if handle == .endPoint {
                copy.kind = .line(start: start, end: point)
            }
        case let .rectangle(rect, cornerRadius, filled):
            copy.kind = .rectangle(rect: Self.resizeRect(rect, handle: handle, to: point), cornerRadius: cornerRadius, filled: filled)
        case let .ellipse(rect, filled):
            copy.kind = .ellipse(rect: Self.resizeRect(rect, handle: handle, to: point), filled: filled)
        case let .redaction(rect, style, intensity):
            copy.kind = .redaction(rect: Self.resizeRect(rect, handle: handle, to: point), style: style, intensity: intensity)
        case let .spotlight(rect, cornerRadius, dimOpacity):
            copy.kind = .spotlight(rect: Self.resizeRect(rect, handle: handle, to: point), cornerRadius: cornerRadius, dimOpacity: dimOpacity)
        case .pen, .highlighter, .text, .step:
            break
        }
        return copy
    }

    public static func resizeRect(_ rect: CGRect, handle: ResizeHandle, to point: CGPoint) -> CGRect {
        let r = rect.standardized
        var minX = r.minX
        var maxX = r.maxX
        var minY = r.minY
        var maxY = r.maxY

        switch handle {
        case .topLeft:
            minX = point.x; minY = point.y
        case .top:
            minY = point.y
        case .topRight:
            maxX = point.x; minY = point.y
        case .right:
            maxX = point.x
        case .bottomRight:
            maxX = point.x; maxY = point.y
        case .bottom:
            maxY = point.y
        case .bottomLeft:
            minX = point.x; maxY = point.y
        case .left:
            minX = point.x
        case .startPoint, .endPoint:
            return r
        }

        return CGRect(
            x: min(minX, maxX),
            y: min(minY, maxY),
            width: abs(maxX - minX),
            height: abs(maxY - minY)
        )
    }

    public static func normalizedRect(from p1: CGPoint, to p2: CGPoint) -> CGRect {
        CGRect(
            x: min(p1.x, p2.x),
            y: min(p1.y, p2.y),
            width: abs(p2.x - p1.x),
            height: abs(p2.y - p1.y)
        )
    }

    public static func distance(from p: CGPoint, toSegmentFrom a: CGPoint, to b: CGPoint) -> CGFloat {
        let abx = b.x - a.x
        let aby = b.y - a.y
        let lenSq = abx * abx + aby * aby
        if lenSq <= 0.0001 {
            return hypot(p.x - a.x, p.y - a.y)
        }
        let t = max(0, min(1, ((p.x - a.x) * abx + (p.y - a.y) * aby) / lenSq))
        let projX = a.x + t * abx
        let projY = a.y + t * aby
        return hypot(p.x - projX, p.y - projY)
    }
}
