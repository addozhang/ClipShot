import AppKit
import SwiftUI
import Combine
import ClipShotCore

struct EditorCanvasView: NSViewRepresentable {
    @ObservedObject var document: EditorDocument
    @Binding var zoomLevel: CGFloat
    var onCopy: () -> Void
    var onSave: () -> Void
    var onClose: () -> Void

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = true
        scrollView.backgroundColor = NSColor.windowBackgroundColor
        scrollView.allowsMagnification = true
        scrollView.minMagnification = 0.25
        scrollView.maxMagnification = 4.0

        let canvas = AnnotationCanvasNSView(document: document)
        canvas.onZoomChange = { newZoom in
            DispatchQueue.main.async {
                zoomLevel = newZoom
            }
        }
        canvas.onCopy = onCopy
        canvas.onSave = onSave
        canvas.onClose = onClose

        let clipView = CenteredClipView()
        clipView.drawsBackground = false
        scrollView.contentView = clipView
        scrollView.documentView = canvas
        context.coordinator.canvas = canvas
        context.coordinator.scrollView = scrollView

        DispatchQueue.main.async {
            canvas.fitToScrollViewIfNeeded(scrollView)
            scrollView.window?.makeFirstResponder(canvas)
        }
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let canvas = context.coordinator.canvas else { return }
        canvas.onCopy = onCopy
        canvas.onSave = onSave
        canvas.onClose = onClose
        if abs(canvas.zoomScale - zoomLevel) > 0.005 {
            canvas.setZoom(zoomLevel)
        }
        canvas.needsDisplay = true
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    final class Coordinator {
        weak var canvas: AnnotationCanvasNSView?
        weak var scrollView: NSScrollView?
    }
}

/// Centers the document view inside the scroll view when smaller than the viewport.
final class CenteredClipView: NSClipView {
    override func constrainBoundsRect(_ proposedBounds: NSRect) -> NSRect {
        var rect = super.constrainBoundsRect(proposedBounds)
        guard let docView = documentView else { return rect }
        let docFrame = docView.frame
        if docFrame.width < rect.width {
            rect.origin.x = (docFrame.width - rect.width) * 0.5
        }
        if docFrame.height < rect.height {
            rect.origin.y = (docFrame.height - rect.height) * 0.5
        }
        return rect
    }
}

@MainActor
final class AnnotationCanvasNSView: NSView, NSTextViewDelegate {
    let document: EditorDocument
    private var cancellables: Set<AnyCancellable> = []

    var zoomScale: CGFloat = 1.0
    var onZoomChange: ((CGFloat) -> Void)?
    var onCopy: (() -> Void)?
    var onSave: (() -> Void)?
    var onClose: (() -> Void)?

    private let canvasPadding: CGFloat = 32
    private var hasPerformedInitialFit = false

    // Active drag state
    private enum DragMode {
        case none
        case creating(start: CGPoint, current: CGPoint)
        case freehand(points: [CGPoint])
        case movingAnnotation(id: UUID, initialOrigin: CGPoint, initialSnapshot: [AnnotationItem], initialItem: AnnotationItem)
        case resizingAnnotation(id: UUID, handle: ResizeHandle, initialSnapshot: [AnnotationItem], initialItem: AnnotationItem)
        case draggingCropNew(start: CGPoint)
        case movingCrop(start: CGPoint, initialRect: CGRect)
        case resizingCrop(handle: ResizeHandle, initialRect: CGRect)
    }

    private var dragMode: DragMode = .none
    private var previewItem: AnnotationItem?

    // Inline text editing state
    private var textEditor: NSTextView?
    private var editingTextID: UUID?
    private var editingTextOrigin: CGPoint = .zero
    private var isCreatingNewText = false

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    init(document: EditorDocument) {
        self.document = document
        super.init(frame: .zero)
        wantsLayer = true
        updateFrameSize()

        document.objectWillChange
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    self?.needsDisplay = true
                }
            }
            .store(in: &cancellables)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func fitToScrollViewIfNeeded(_ scrollView: NSScrollView) {
        guard !hasPerformedInitialFit else { return }
        hasPerformedInitialFit = true
        let availW = max(200, scrollView.contentSize.width - canvasPadding * 2)
        let availH = max(200, scrollView.contentSize.height - canvasPadding * 2)
        let imgSize = document.imageSize
        let fit = min(availW / max(imgSize.width, 1), availH / max(imgSize.height, 1), 1.0)
        setZoom(max(0.25, min(fit, 1.0)))
    }

    func setZoom(_ newZoom: CGFloat) {
        let clamped = max(0.25, min(newZoom, 4.0))
        zoomScale = clamped
        updateFrameSize()
        needsDisplay = true
        onZoomChange?(clamped)
    }

    private func updateFrameSize() {
        let imgSize = document.imageSize
        let w = ceil(imgSize.width * zoomScale + canvasPadding * 2)
        let h = ceil(imgSize.height * zoomScale + canvasPadding * 2)
        setFrameSize(NSSize(width: w, height: h))
    }

    private func imageOriginInView() -> CGPoint {
        CGPoint(x: canvasPadding, y: canvasPadding)
    }

    private func viewToImage(_ point: CGPoint) -> CGPoint {
        let origin = imageOriginInView()
        return CGPoint(
            x: (point.x - origin.x) / zoomScale,
            y: (point.y - origin.y) / zoomScale
        )
    }

    private func imageToView(_ point: CGPoint) -> CGPoint {
        let origin = imageOriginInView()
        return CGPoint(
            x: origin.x + point.x * zoomScale,
            y: origin.y + point.y * zoomScale
        )
    }

    private func imageRectToView(_ rect: CGRect) -> CGRect {
        let origin = imageToView(rect.origin)
        return CGRect(x: origin.x, y: origin.y, width: rect.width * zoomScale, height: rect.height * zoomScale)
    }

    private func clampedImagePoint(_ pt: CGPoint) -> CGPoint {
        CGPoint(
            x: max(0, min(pt.x, document.imageSize.width)),
            y: max(0, min(pt.y, document.imageSize.height))
        )
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        // Background
        NSColor.windowBackgroundColor.setFill()
        ctx.fill(bounds)

        let imgSize = document.imageSize
        let imageViewRect = imageRectToView(CGRect(origin: .zero, size: imgSize))

        // Subtle checkerboard + drop shadow under image
        ctx.saveGState()
        ctx.setShadow(
            offset: CGSize(width: 0, height: 6),
            blur: 20,
            color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.28)
        )
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fill(imageViewRect)
        ctx.restoreGState()

        // Transform into canonical top-left-origin image pixel space for WYSIWYG rendering.
        ctx.saveGState()
        ctx.translateBy(x: imageViewRect.minX, y: imageViewRect.minY)
        ctx.scaleBy(x: zoomScale, y: zoomScale)
        ctx.clip(to: CGRect(origin: .zero, size: imgSize))

        // Draw base image upright inside flipped context.
        ctx.saveGState()
        ctx.translateBy(x: 0, y: imgSize.height)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(document.originalImage, in: CGRect(origin: .zero, size: imgSize))
        ctx.restoreGState()

        // Annotations (hide the text annotation currently being edited inline)
        var renderList = document.annotations.filter { $0.id != editingTextID }
        if let previewItem {
            renderList.append(previewItem)
        }
        AnnotationRenderer.renderAnnotationsLayer(
            in: ctx,
            baseImage: document.originalImage,
            annotations: renderList
        )

        ctx.restoreGState()

        // Crop dim & handles
        if document.activeTool == .crop {
            let activeCrop = document.pendingCropRect ?? document.cropRect ?? CGRect(origin: .zero, size: imgSize)
            drawCropOverlay(cropRect: activeCrop, in: ctx)
        } else if let appliedCrop = document.cropRect {
            // Dim outside already-applied crop so the user immediately sees export bounds.
            let cropViewRect = imageRectToView(appliedCrop)
            ctx.saveGState()
            let path = CGMutablePath()
            path.addRect(imageViewRect)
            path.addRect(cropViewRect)
            ctx.addPath(path)
            ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.45))
            ctx.fillPath(using: .evenOdd)
            ctx.restoreGState()
        }

        // Selection box & resize handles
        if document.activeTool != .crop,
           editingTextID == nil,
           let selected = document.selectedAnnotation {
            drawSelectionOverlay(for: selected, in: ctx)
        }
    }

    private func drawSelectionOverlay(for item: AnnotationItem, in ctx: CGContext) {
        let box = imageRectToView(item.boundingBox)
        ctx.saveGState()

        ctx.setStrokeColor(NSColor.controlAccentColor.cgColor)
        ctx.setLineWidth(1.5)
        ctx.setLineDash(phase: 0, lengths: [4, 3])
        ctx.stroke(box.insetBy(dx: -2, dy: -2))
        ctx.setLineDash(phase: 0, lengths: [])

        for h in item.handles {
            let p = imageToView(h.position)
            let handleRect = CGRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10)
            ctx.setFillColor(NSColor.white.cgColor)
            ctx.fillEllipse(in: handleRect)
            ctx.setStrokeColor(NSColor.controlAccentColor.cgColor)
            ctx.setLineWidth(1.5)
            ctx.strokeEllipse(in: handleRect)
        }

        ctx.restoreGState()
    }

    private func drawCropOverlay(cropRect: CGRect, in ctx: CGContext) {
        let imageViewRect = imageRectToView(CGRect(origin: .zero, size: document.imageSize))
        let cropViewRect = imageRectToView(cropRect.standardized)

        ctx.saveGState()
        let scrim = CGMutablePath()
        scrim.addRect(imageViewRect)
        scrim.addRect(cropViewRect)
        ctx.addPath(scrim)
        ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.55))
        ctx.fillPath(using: .evenOdd)

        // Rule of thirds
        ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.45))
        ctx.setLineWidth(1)
        for i in 1...2 {
            let x = cropViewRect.minX + cropViewRect.width * CGFloat(i) / 3.0
            let y = cropViewRect.minY + cropViewRect.height * CGFloat(i) / 3.0
            ctx.move(to: CGPoint(x: x, y: cropViewRect.minY))
            ctx.addLine(to: CGPoint(x: x, y: cropViewRect.maxY))
            ctx.move(to: CGPoint(x: cropViewRect.minX, y: y))
            ctx.addLine(to: CGPoint(x: cropViewRect.maxX, y: y))
        }
        ctx.strokePath()

        // Crop border
        ctx.setStrokeColor(NSColor.white.cgColor)
        ctx.setLineWidth(2)
        ctx.stroke(cropViewRect)

        // 8 Handles
        for h in AnnotationItem.rectHandles(for: cropRect) {
            let p = imageToView(h.position)
            let hr = CGRect(x: p.x - 5.5, y: p.y - 5.5, width: 11, height: 11)
            ctx.setFillColor(NSColor.white.cgColor)
            ctx.fillEllipse(in: hr)
            ctx.setStrokeColor(NSColor.controlAccentColor.cgColor)
            ctx.setLineWidth(1.5)
            ctx.strokeEllipse(in: hr)
        }

        // Dimensions badge
        let dims = "\(Int(round(cropRect.width))) × \(Int(round(cropRect.height)))"
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .semibold),
            .foregroundColor: NSColor.white
        ]
        let str = NSAttributedString(string: dims, attributes: attrs)
        let sz = str.size()
        let badgeRect = CGRect(
            x: cropViewRect.midX - sz.width * 0.5 - 7,
            y: max(imageViewRect.minY + 4, cropViewRect.minY - sz.height - 12),
            width: sz.width + 14,
            height: sz.height + 6
        )
        ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.7))
        ctx.addPath(CGPath(roundedRect: badgeRect, cornerWidth: 5, cornerHeight: 5, transform: nil))
        ctx.fillPath()
        str.draw(at: CGPoint(x: badgeRect.minX + 7, y: badgeRect.minY + 3))

        ctx.restoreGState()
    }

    // MARK: - Mouse Interaction

    override func mouseDown(with event: NSEvent) {
        if textEditor != nil {
            commitInlineTextEditor()
        }
        window?.makeFirstResponder(self)

        let viewPoint = convert(event.locationInWindow, from: nil)
        let rawImagePoint = viewToImage(viewPoint)
        let imagePoint = clampedImagePoint(rawImagePoint)
        let hitTolerance = 10.0 / max(zoomScale, 0.25)

        // Crop tool interaction
        if document.activeTool == .crop {
            let currentCrop = document.pendingCropRect ?? document.cropRect ?? CGRect(origin: .zero, size: document.imageSize)
            if let handle = hitHandle(AnnotationItem.rectHandles(for: currentCrop), at: rawImagePoint, tolerance: hitTolerance) {
                dragMode = .resizingCrop(handle: handle, initialRect: currentCrop)
            } else if currentCrop.contains(rawImagePoint) {
                dragMode = .movingCrop(start: imagePoint, initialRect: currentCrop)
            } else {
                dragMode = .draggingCropNew(start: imagePoint)
                document.pendingCropRect = CGRect(origin: imagePoint, size: .zero)
            }
            needsDisplay = true
            return
        }

        // Double-click on a text annotation enters inline edit mode regardless of tool.
        if event.clickCount == 2,
           let textItem = hitAnnotation(at: rawImagePoint, tolerance: hitTolerance),
           case let .text(origin, content, fontSize, hasBG) = textItem.kind {
            document.selectedAnnotationID = textItem.id
            beginInlineTextEditor(
                id: textItem.id,
                origin: origin,
                initialText: content,
                color: textItem.color,
                fontSize: fontSize,
                hasBackground: hasBG,
                isNew: false
            )
            return
        }

        // First check resize handles of currently selected annotation.
        if let selected = document.selectedAnnotation,
           let handle = hitHandle(selected.handles, at: rawImagePoint, tolerance: hitTolerance) {
            dragMode = .resizingAnnotation(
                id: selected.id,
                handle: handle,
                initialSnapshot: document.annotations,
                initialItem: selected
            )
            return
        }

        // Selection tool behavior
        if document.activeTool == .select {
            if let hit = hitAnnotation(at: rawImagePoint, tolerance: hitTolerance) {
                document.selectedAnnotationID = hit.id
                syncInspectorFromItem(hit)
                dragMode = .movingAnnotation(
                    id: hit.id,
                    initialOrigin: imagePoint,
                    initialSnapshot: document.annotations,
                    initialItem: hit
                )
            } else {
                document.selectedAnnotationID = nil
                dragMode = .none
            }
            needsDisplay = true
            return
        }

        // Step counter places immediately on click.
        if document.activeTool == .step {
            let minDim = CGFloat(min(document.imageSize.width, document.imageSize.height))
            let radius = max(14, min(28, round(minDim / 42)))
            let step = AnnotationItem(
                kind: .step(center: imagePoint, number: document.nextStepNumber, radius: radius),
                color: document.activeColor,
                strokeWidth: document.strokeWidth
            )
            document.addAnnotation(step)
            dragMode = .none
            needsDisplay = true
            return
        }

        // Text tool starts inline text editor immediately.
        if document.activeTool == .text {
            beginInlineTextEditor(
                id: nil,
                origin: imagePoint,
                initialText: "",
                color: document.activeColor,
                fontSize: document.textFontSize,
                hasBackground: document.textHasBackground,
                isNew: true
            )
            dragMode = .none
            return
        }

        // Freehand tools
        if document.activeTool == .pen || document.activeTool == .highlighter {
            dragMode = .freehand(points: [imagePoint])
            previewItem = makePreviewItem(for: document.activeTool, start: imagePoint, current: imagePoint, points: [imagePoint])
            needsDisplay = true
            return
        }

        // Drag-to-create tools (arrow, line, rectangle, ellipse, redact, spotlight)
        dragMode = .creating(start: imagePoint, current: imagePoint)
        previewItem = nil
    }

    override func mouseDragged(with event: NSEvent) {
        let viewPoint = convert(event.locationInWindow, from: nil)
        let imagePoint = clampedImagePoint(viewToImage(viewPoint))

        switch dragMode {
        case .none:
            break

        case let .creating(start, _):
            let end = constrainIfShift(start: start, end: imagePoint, shift: event.modifierFlags.contains(.shift), tool: document.activeTool)
            dragMode = .creating(start: start, current: end)
            previewItem = makePreviewItem(for: document.activeTool, start: start, current: end, points: [])
            needsDisplay = true

        case var .freehand(points):
            if let last = points.last, hypot(imagePoint.x - last.x, imagePoint.y - last.y) >= 2.0 {
                points.append(imagePoint)
                dragMode = .freehand(points: points)
                previewItem = makePreviewItem(for: document.activeTool, start: points[0], current: imagePoint, points: points)
                needsDisplay = true
            }

        case let .movingAnnotation(_, initialOrigin, _, initialItem):
            let delta = CGSize(width: imagePoint.x - initialOrigin.x, height: imagePoint.y - initialOrigin.y)
            document.replaceAnnotation(initialItem.translated(by: delta))
            needsDisplay = true

        case let .resizingAnnotation(_, handle, _, initialItem):
            document.replaceAnnotation(initialItem.resized(handle: handle, to: imagePoint))
            needsDisplay = true

        case let .draggingCropNew(start):
            document.pendingCropRect = AnnotationItem.normalizedRect(from: start, to: imagePoint)
            needsDisplay = true

        case let .movingCrop(start, initialRect):
            let dx = imagePoint.x - start.x
            let dy = imagePoint.y - start.y
            var rect = initialRect.offsetBy(dx: dx, dy: dy)
            rect.origin.x = max(0, min(rect.origin.x, document.imageSize.width - rect.width))
            rect.origin.y = max(0, min(rect.origin.y, document.imageSize.height - rect.height))
            document.pendingCropRect = rect
            needsDisplay = true

        case let .resizingCrop(handle, initialRect):
            let resized = AnnotationItem.resizeRect(initialRect, handle: handle, to: imagePoint)
            let bounds = CGRect(origin: .zero, size: document.imageSize)
            document.pendingCropRect = resized.intersection(bounds)
            needsDisplay = true
        }
    }

    override func mouseUp(with event: NSEvent) {
        switch dragMode {
        case let .creating(start, current):
            let dist = hypot(current.x - start.x, current.y - start.y)
            if dist >= 6, let item = makePreviewItem(for: document.activeTool, start: start, current: current, points: []) {
                document.addAnnotation(item)
            }
            previewItem = nil

        case let .freehand(points):
            if points.count >= 2, let item = makePreviewItem(for: document.activeTool, start: points[0], current: points.last!, points: points) {
                document.addAnnotation(item)
            }
            previewItem = nil

        case let .movingAnnotation(_, _, initialSnapshot, _),
             let .resizingAnnotation(_, _, initialSnapshot, _):
            document.commitTransform(from: initialSnapshot)

        case .draggingCropNew, .movingCrop, .resizingCrop, .none:
            break
        }

        dragMode = .none
        needsDisplay = true
    }

    private func constrainIfShift(start: CGPoint, end: CGPoint, shift: Bool, tool: AnnotationTool) -> CGPoint {
        guard shift else { return end }
        let dx = end.x - start.x
        let dy = end.y - start.y

        switch tool {
        case .rectangle, .ellipse, .redact, .spotlight:
            let side = max(abs(dx), abs(dy))
            return CGPoint(x: start.x + (dx >= 0 ? side : -side), y: start.y + (dy >= 0 ? side : -side))
        case .arrow, .line:
            let angle = round(atan2(dy, dx) / (.pi / 4)) * (.pi / 4)
            let length = hypot(dx, dy)
            return CGPoint(x: start.x + cos(angle) * length, y: start.y + sin(angle) * length)
        default:
            return end
        }
    }

    private func makePreviewItem(for tool: AnnotationTool, start: CGPoint, current: CGPoint, points: [CGPoint]) -> AnnotationItem? {
        let rect = AnnotationItem.normalizedRect(from: start, to: current)
        switch tool {
        case .arrow:
            return AnnotationItem(kind: .arrow(start: start, end: current), color: document.activeColor, strokeWidth: document.strokeWidth)
        case .line:
            return AnnotationItem(kind: .line(start: start, end: current), color: document.activeColor, strokeWidth: document.strokeWidth)
        case .rectangle:
            return AnnotationItem(kind: .rectangle(rect: rect, cornerRadius: 4, filled: document.shapeFilled), color: document.activeColor, strokeWidth: document.strokeWidth)
        case .ellipse:
            return AnnotationItem(kind: .ellipse(rect: rect, filled: document.shapeFilled), color: document.activeColor, strokeWidth: document.strokeWidth)
        case .pen:
            return AnnotationItem(kind: .pen(points: points), color: document.activeColor, strokeWidth: document.strokeWidth)
        case .highlighter:
            return AnnotationItem(kind: .highlighter(points: points), color: document.activeColor, strokeWidth: document.strokeWidth)
        case .redact:
            return AnnotationItem(
                kind: .redaction(rect: rect, style: document.redactionStyle, intensity: document.redactionIntensity),
                color: document.activeColor,
                strokeWidth: 1
            )
        case .spotlight:
            return AnnotationItem(
                kind: .spotlight(rect: rect, cornerRadius: 8, dimOpacity: document.spotlightDimOpacity),
                color: .white,
                strokeWidth: 1
            )
        case .select, .text, .step, .crop:
            return nil
        }
    }

    private func hitAnnotation(at imagePoint: CGPoint, tolerance: CGFloat) -> AnnotationItem? {
        for item in document.annotations.reversed() {
            if item.hitTest(point: imagePoint, tolerance: tolerance) {
                return item
            }
        }
        return nil
    }

    private func hitHandle(_ handles: [AnnotationHandle], at imagePoint: CGPoint, tolerance: CGFloat) -> ResizeHandle? {
        for h in handles {
            if hypot(imagePoint.x - h.position.x, imagePoint.y - h.position.y) <= tolerance {
                return h.handle
            }
        }
        return nil
    }

    private func syncInspectorFromItem(_ item: AnnotationItem) {
        document.syncInspectorFromSelection(item)
    }

    // MARK: - Inline Text Editor

    private func beginInlineTextEditor(
        id: UUID?,
        origin: CGPoint,
        initialText: String,
        color: AnnotationColor,
        fontSize: CGFloat,
        hasBackground: Bool,
        isNew: Bool
    ) {
        commitInlineTextEditor()

        let viewOrigin = imageToView(origin)
        let scaledFontSize = max(12, fontSize * zoomScale)
        let textView = NSTextView(frame: NSRect(x: viewOrigin.x, y: viewOrigin.y, width: max(180, scaledFontSize * 8), height: scaledFontSize * 2))
        textView.string = initialText
        textView.font = NSFont.systemFont(ofSize: scaledFontSize, weight: .semibold)
        textView.isRichText = false
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = true
        textView.textContainerInset = NSSize(width: 6, height: 4)
        textView.wantsLayer = true
        textView.layer?.cornerRadius = 6
        textView.layer?.borderWidth = 1.5
        textView.layer?.borderColor = NSColor.controlAccentColor.cgColor

        if hasBackground {
            textView.backgroundColor = NSColor(cgColor: color.cgColor) ?? .systemRed
            textView.textColor = color.luminance > 0.72 ? .black : .white
        } else {
            textView.backgroundColor = NSColor.black.withAlphaComponent(0.35)
            textView.textColor = NSColor(cgColor: color.cgColor) ?? .white
        }
        textView.insertionPointColor = textView.textColor ?? .white
        textView.delegate = self

        addSubview(textView)
        window?.makeFirstResponder(textView)
        textView.selectAll(nil)

        self.textEditor = textView
        self.editingTextID = id
        self.editingTextOrigin = origin
        self.isCreatingNewText = isNew
        resizeTextEditorToFit(textView)
        needsDisplay = true
    }

    private func resizeTextEditorToFit(_ tv: NSTextView) {
        guard let lm = tv.layoutManager, let tc = tv.textContainer else { return }
        lm.ensureLayout(for: tc)
        let used = lm.usedRect(for: tc)
        let minW: CGFloat = 140
        let newW = max(minW, min(600, ceil(used.width) + 28))
        let newH = max(tv.font?.pointSize ?? 20, ceil(used.height) + 14)
        tv.setFrameSize(NSSize(width: newW, height: newH))
    }

    func textDidChange(_ notification: Notification) {
        if let tv = textEditor {
            resizeTextEditorToFit(tv)
        }
    }

    func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(cancelOperation(_:)) {
            cancelInlineTextEditor()
            return true
        }
        if commandSelector == #selector(insertNewline(_:)),
           let event = NSApp.currentEvent,
           event.modifierFlags.contains(.command) {
            commitInlineTextEditor()
            return true
        }
        return false
    }

    func textDidEndEditing(_ notification: Notification) {
        commitInlineTextEditor()
    }

    private func commitInlineTextEditor() {
        guard let tv = textEditor else { return }
        let content = tv.string
        let id = editingTextID
        let origin = editingTextOrigin
        let isNew = isCreatingNewText

        self.textEditor = nil
        self.editingTextID = nil
        self.isCreatingNewText = false
        tv.removeFromSuperview()

        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        if isNew {
            if !trimmed.isEmpty {
                let item = AnnotationItem(
                    kind: .text(origin: origin, content: content, fontSize: document.textFontSize, hasBackground: document.textHasBackground),
                    color: document.activeColor,
                    strokeWidth: document.strokeWidth
                )
                document.addAnnotation(item)
            }
        } else if let id {
            document.updateSelectedTextContent(id: id, newContent: content)
        }

        window?.makeFirstResponder(self)
        needsDisplay = true
    }

    private func cancelInlineTextEditor() {
        guard let tv = textEditor else { return }
        self.textEditor = nil
        self.editingTextID = nil
        self.isCreatingNewText = false
        tv.removeFromSuperview()
        window?.makeFirstResponder(self)
        needsDisplay = true
    }

    // MARK: - Keyboard Shortcuts

    override func keyDown(with event: NSEvent) {
        // When inline text editor is active, let NSTextView own keyboard input.
        if textEditor != nil {
            super.keyDown(with: event)
            return
        }

        let mods = event.modifierFlags.intersection([.command, .shift, .option, .control])

        // Command shortcuts
        if mods.contains(.command) {
            let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
            if key == "z" {
                if mods.contains(.shift) {
                    document.redo()
                } else {
                    document.undo()
                }
                return
            }
            if key == "c" && !mods.contains(.shift) {
                onCopy?()
                return
            }
            if key == "s" {
                onSave?()
                return
            }
            if key == "w" {
                onClose?()
                return
            }
            if event.keyCode == 36 || event.keyCode == 76 { // ⌘ + Return / Enter
                onCopy?()
                return
            }
            if key == "=" || key == "+" {
                setZoom(zoomScale * 1.2)
                return
            }
            if key == "-" {
                setZoom(zoomScale / 1.2)
                return
            }
            if key == "0" {
                if let scroll = enclosingScrollView {
                    hasPerformedInitialFit = false
                    fitToScrollViewIfNeeded(scroll)
                }
                return
            }
            super.keyDown(with: event)
            return
        }

        // Non-command keys
        if event.keyCode == 51 || event.keyCode == 117 { // Delete / Forward Delete
            document.deleteSelected()
            return
        }
        if event.keyCode == 53 { // Escape
            if document.activeTool == .crop {
                document.pendingCropRect = nil
                document.activeTool = .select
                return
            }
            if document.selectedAnnotationID != nil {
                document.selectedAnnotationID = nil
                return
            }
            onClose?()
            return
        }
        if (event.keyCode == 36 || event.keyCode == 76), document.activeTool == .crop {
            if let rect = document.pendingCropRect {
                document.applyCrop(rect)
            }
            return
        }

        if mods.isEmpty || mods == .shift,
           let chars = event.charactersIgnoringModifiers,
           let first = chars.first,
           let tool = AnnotationTool.fromShortcut(first) {
            document.activeTool = tool
            if tool == .crop && document.pendingCropRect == nil {
                document.pendingCropRect = document.cropRect ?? CGRect(origin: .zero, size: document.imageSize)
            }
            needsDisplay = true
            return
        }

        super.keyDown(with: event)
    }

    override func resetCursorRects() {
        let cursor: NSCursor
        switch document.activeTool {
        case .select: cursor = .arrow
        case .text: cursor = .iBeam
        default: cursor = .crosshair
        }
        addCursorRect(bounds, cursor: cursor)
    }
}
