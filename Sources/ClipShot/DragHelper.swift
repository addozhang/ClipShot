import AppKit
import SwiftUI
import ClipShotCore

enum DragTempStorage {
    static var directoryURL: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("ClipShotDrag", isDirectory: true)
    }

    static func writeTemporaryImage(data: Data, fileExtension: String, prefix: String = "ClipShot") -> URL? {
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyyMMdd-HHmmss-SSS"
            let name = "\(prefix)-\(formatter.string(from: Date())).\(fileExtension)"
            let fileURL = directoryURL.appendingPathComponent(name)
            try data.write(to: fileURL, options: .atomic)
            return fileURL
        } catch {
            return nil
        }
    }

    static func cleanup() {
        try? FileManager.default.removeItem(at: directoryURL)
    }
}

/// AppKit view that supports both clicking and dragging an image with BOTH
/// `public.file-url` and `public.png` pasteboard representations so Slack, WeChat,
/// Feishu, Notion, Chrome, and Finder all accept the drop.
final class DraggableImageNSView: NSView, NSDraggingSource {
    var imageProvider: (() -> (image: NSImage, data: Data, fileExtension: String)?)?
    var onClick: (() -> Void)?
    var displayImage: NSImage? {
        didSet { needsDisplay = true }
    }
    var cornerRadius: CGFloat = 6
    var contentMode: ContentMode = .aspectFill
    var placeholderIcon: String?
    var showsBorder: Bool = false

    enum ContentMode {
        case aspectFill
        case aspectFit
    }

    private var mouseDownPoint: NSPoint?
    private var didStartDrag = false
    private var isHovered = false
    private var isDraggingActive = false
    private var trackingArea: NSTrackingArea?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let path = NSBezierPath(roundedRect: bounds, xRadius: cornerRadius, yRadius: cornerRadius)
        path.addClip()

        if let image = displayImage, image.size.width > 0, image.size.height > 0 {
            let viewSize = bounds.size
            let imgSize = image.size
            let scaleX = viewSize.width / imgSize.width
            let scaleY = viewSize.height / imgSize.height
            let scale = (contentMode == .aspectFill) ? max(scaleX, scaleY) : min(scaleX, scaleY)
            let drawW = imgSize.width * scale
            let drawH = imgSize.height * scale
            let drawRect = NSRect(
                x: (viewSize.width - drawW) * 0.5,
                y: (viewSize.height - drawH) * 0.5,
                width: drawW,
                height: drawH
            )
            image.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
        } else if let iconName = placeholderIcon,
                  let symbol = NSImage(systemSymbolName: iconName, accessibilityDescription: nil) {
            if isHovered || isDraggingActive {
                NSColor.labelColor.withAlphaComponent(isDraggingActive ? 0.14 : 0.08).setFill()
                path.fill()
            }
            let config = NSImage.SymbolConfiguration(pointSize: min(bounds.width, bounds.height) * 0.46, weight: .medium)
            let configured = symbol.withSymbolConfiguration(config) ?? symbol
            let symSize = configured.size
            let drawRect = NSRect(
                x: (bounds.width - symSize.width) * 0.5,
                y: (bounds.height - symSize.height) * 0.5,
                width: symSize.width,
                height: symSize.height
            )
            let tint = isHovered ? NSColor.labelColor : NSColor.labelColor.withAlphaComponent(0.82)
            tint.setFill()
            if let tinted = symbolTinted(configured, color: tint) {
                tinted.draw(in: drawRect)
            } else {
                configured.draw(in: drawRect)
            }
        }

        if showsBorder {
            NSColor.separatorColor.withAlphaComponent(isHovered ? 0.7 : 0.45).setStroke()
            path.lineWidth = 1
            path.stroke()
        }
    }

    private func symbolTinted(_ image: NSImage, color: NSColor) -> NSImage? {
        let copy = NSImage(size: image.size)
        copy.lockFocus()
        let rect = NSRect(origin: .zero, size: image.size)
        image.draw(in: rect)
        color.set()
        rect.fill(using: .sourceAtop)
        copy.unlockFocus()
        return copy
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: isDraggingActive ? .closedHand : .openHand)
    }

    override func mouseDown(with event: NSEvent) {
        mouseDownPoint = convert(event.locationInWindow, from: nil)
        didStartDrag = false
        isDraggingActive = true
        window?.invalidateCursorRects(for: self)
        NSCursor.closedHand.set()
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard !didStartDrag, let start = mouseDownPoint else { return }
        let current = convert(event.locationInWindow, from: nil)
        if hypot(current.x - start.x, current.y - start.y) < 4 {
            return
        }
        guard let payload = imageProvider?() else { return }
        didStartDrag = true

        let item = NSPasteboardItem()
        if let fileURL = DragTempStorage.writeTemporaryImage(data: payload.data, fileExtension: payload.fileExtension) {
            item.setString(fileURL.absoluteString, forType: .fileURL)
        }
        let imgType: NSPasteboard.PasteboardType = payload.fileExtension == "jpg"
            ? NSPasteboard.PasteboardType("public.jpeg")
            : .png
        item.setData(payload.data, forType: imgType)
        if payload.fileExtension != "png", let pngData = payload.image.pngData {
            item.setData(pngData, forType: .png)
        }

        let draggingItem = NSDraggingItem(pasteboardWriter: item)
        let maxPreview: CGFloat = 140
        let imgSize = payload.image.size
        let scale = min(maxPreview / max(imgSize.width, 1), maxPreview / max(imgSize.height, 1), 1.0)
        let previewSize = NSSize(width: max(24, imgSize.width * scale), height: max(24, imgSize.height * scale))
        let previewOrigin = NSPoint(x: current.x - previewSize.width * 0.5, y: current.y - previewSize.height * 0.5)
        draggingItem.setDraggingFrame(NSRect(origin: previewOrigin, size: previewSize), contents: payload.image)

        beginDraggingSession(with: [draggingItem], event: event, source: self)
    }

    override func mouseUp(with event: NSEvent) {
        if !didStartDrag {
            onClick?()
        }
        mouseDownPoint = nil
        didStartDrag = false
        isDraggingActive = false
        window?.invalidateCursorRects(for: self)
        needsDisplay = true
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        isDraggingActive = false
        window?.invalidateCursorRects(for: self)
        needsDisplay = true
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        return .copy
    }
}

struct DraggableThumbnailRepresentable: NSViewRepresentable {
    let image: NSImage
    let cornerRadius: CGFloat
    let imageProvider: () -> (image: NSImage, data: Data, fileExtension: String)?
    let onClick: () -> Void

    func makeNSView(context: Context) -> DraggableImageNSView {
        let view = DraggableImageNSView()
        view.contentMode = .aspectFill
        view.showsBorder = true
        return view
    }

    func updateNSView(_ nsView: DraggableImageNSView, context: Context) {
        nsView.displayImage = image
        nsView.cornerRadius = cornerRadius
        nsView.imageProvider = imageProvider
        nsView.onClick = onClick
    }
}

struct DraggableHandleRepresentable: NSViewRepresentable {
    let systemImageName: String
    let imageProvider: () -> (image: NSImage, data: Data, fileExtension: String)?

    func makeNSView(context: Context) -> DraggableImageNSView {
        let view = DraggableImageNSView()
        view.cornerRadius = 6
        view.placeholderIcon = systemImageName
        view.toolTip = L10n.dragToShare
        return view
    }

    func updateNSView(_ nsView: DraggableImageNSView, context: Context) {
        nsView.placeholderIcon = systemImageName
        nsView.imageProvider = imageProvider
    }
}

extension NSImage {
    var pngData: Data? {
        guard let tiff = tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }

    static func from(cgImage: CGImage) -> NSImage {
        NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }

    static func from(data: Data) -> NSImage? {
        guard let cg = CaptureItem.decodeCGImage(from: data) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }
}
