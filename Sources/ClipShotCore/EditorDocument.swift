import Foundation
import CoreGraphics

private struct DocumentSnapshot: Equatable {
    let annotations: [AnnotationItem]
    let cropRect: CGRect?
    let nextStepNumber: Int
}

@MainActor
public final class EditorDocument: ObservableObject {
    public let captureID: UUID?
    public let originalImage: CGImage
    private let settings: AppSettings?
    private var isSyncingSelection = false

    @Published public var annotations: [AnnotationItem] = []
    @Published public var cropRect: CGRect?
    @Published public var pendingCropRect: CGRect?
    @Published public var selectedAnnotationID: UUID?

    @Published public var activeTool: AnnotationTool = .arrow {
        didSet {
            guard !isSyncingSelection, activeTool != .crop else { return }
            settings?.lastActiveTool = activeTool
        }
    }
    @Published public var activeColor: AnnotationColor = .red {
        didSet {
            guard !isSyncingSelection else { return }
            settings?.lastActiveColor = activeColor
        }
    }
    @Published public var strokeWidth: CGFloat = 5.0 {
        didSet {
            guard !isSyncingSelection else { return }
            settings?.lastStrokeWidth = Double(strokeWidth)
        }
    }
    @Published public var redactionStyle: RedactionStyle = .pixelate {
        didSet {
            guard !isSyncingSelection else { return }
            settings?.lastRedactionStyle = redactionStyle
        }
    }
    @Published public var redactionIntensity: CGFloat = 0.55 {
        didSet {
            guard !isSyncingSelection else { return }
            settings?.lastRedactionIntensity = Double(redactionIntensity)
        }
    }
    @Published public var shapeFilled: Bool = false {
        didSet {
            guard !isSyncingSelection else { return }
            settings?.lastShapeFilled = shapeFilled
        }
    }
    @Published public var textFontSize: CGFloat = 28.0 {
        didSet {
            guard !isSyncingSelection else { return }
            settings?.lastTextFontSize = Double(textFontSize)
        }
    }
    @Published public var textHasBackground: Bool = true {
        didSet {
            guard !isSyncingSelection else { return }
            settings?.lastTextHasBackground = textHasBackground
        }
    }
    @Published public var spotlightDimOpacity: CGFloat = 0.6 {
        didSet {
            guard !isSyncingSelection else { return }
            settings?.lastSpotlightDimOpacity = Double(spotlightDimOpacity)
        }
    }
    @Published public var nextStepNumber: Int = 1

    @Published public var exportScale: ExportScale {
        didSet {
            guard !isSyncingSelection else { return }
            settings?.defaultExportScale = exportScale
        }
    }
    @Published public var exportFormat: ExportFormat {
        didSet {
            guard !isSyncingSelection else { return }
            settings?.defaultExportFormat = exportFormat
        }
    }
    @Published public var jpegQuality: Double

    @Published public private(set) var canUndo: Bool = false
    @Published public private(set) var canRedo: Bool = false

    private var undoStack: [DocumentSnapshot] = []
    private var redoStack: [DocumentSnapshot] = []
    private let maxUndoDepth = 80

    public init(
        originalImage: CGImage,
        captureID: UUID? = nil,
        settings: AppSettings? = nil,
        exportScale: ExportScale = .twoX,
        exportFormat: ExportFormat = .png,
        jpegQuality: Double = 0.9
    ) {
        self.originalImage = originalImage
        self.captureID = captureID
        self.settings = settings

        if let settings {
            self.activeTool = (settings.lastActiveTool == .crop) ? .arrow : settings.lastActiveTool
            self.activeColor = settings.lastActiveColor
            self.strokeWidth = CGFloat(settings.lastStrokeWidth)
            self.redactionStyle = settings.lastRedactionStyle
            self.redactionIntensity = CGFloat(settings.lastRedactionIntensity)
            self.shapeFilled = settings.lastShapeFilled
            self.textFontSize = CGFloat(settings.lastTextFontSize)
            self.textHasBackground = settings.lastTextHasBackground
            self.spotlightDimOpacity = CGFloat(settings.lastSpotlightDimOpacity)
            self.exportScale = settings.defaultExportScale
            self.exportFormat = settings.defaultExportFormat
            self.jpegQuality = settings.jpegQuality
        } else {
            self.exportScale = exportScale
            self.exportFormat = exportFormat
            self.jpegQuality = jpegQuality

            // Scale default stroke and font sensibly relative to image size.
            let minDim = CGFloat(min(originalImage.width, originalImage.height))
            if minDim > 0 {
                self.strokeWidth = max(3, min(8, round(minDim / 180)))
                self.textFontSize = max(18, min(42, round(minDim / 26)))
            }
        }
    }

    public func syncInspectorFromSelection(_ item: AnnotationItem) {
        isSyncingSelection = true
        defer { isSyncingSelection = false }

        activeColor = item.color
        switch item.kind {
        case let .redaction(_, style, intensity):
            redactionStyle = style
            redactionIntensity = intensity
        case let .rectangle(_, _, filled):
            shapeFilled = filled
        case let .ellipse(_, filled):
            shapeFilled = filled
        case let .text(_, _, fontSize, hasBG):
            textFontSize = fontSize
            textHasBackground = hasBG
        case let .spotlight(_, _, dimOpacity):
            spotlightDimOpacity = dimOpacity
        case .arrow, .line, .pen, .highlighter, .step:
            strokeWidth = item.strokeWidth
        }
    }

    public var imageSize: CGSize {
        CGSize(width: originalImage.width, height: originalImage.height)
    }

    public var activeCropBounds: CGRect {
        if let cropRect {
            let clamped = cropRect.intersection(CGRect(origin: .zero, size: imageSize))
            if !clamped.isNull && clamped.width >= 2 && clamped.height >= 2 {
                return clamped
            }
        }
        return CGRect(origin: .zero, size: imageSize)
    }

    public var exportPixelSize: CGSize {
        let base = activeCropBounds.size
        let factor = exportScale.scaleFactor
        return CGSize(
            width: max(1, round(base.width * factor)),
            height: max(1, round(base.height * factor))
        )
    }

    public var selectedAnnotation: AnnotationItem? {
        guard let selectedAnnotationID else { return nil }
        return annotations.first { $0.id == selectedAnnotationID }
    }

    // MARK: - Snapshot Undo / Redo

    private func currentSnapshot() -> DocumentSnapshot {
        DocumentSnapshot(annotations: annotations, cropRect: cropRect, nextStepNumber: nextStepNumber)
    }

    private func pushUndoSnapshot(_ snapshot: DocumentSnapshot? = nil) {
        let snap = snapshot ?? currentSnapshot()
        undoStack.append(snap)
        if undoStack.count > maxUndoDepth {
            undoStack.removeFirst(undoStack.count - maxUndoDepth)
        }
        redoStack.removeAll()
        syncUndoRedoFlags()
    }

    private func syncUndoRedoFlags() {
        canUndo = !undoStack.isEmpty
        canRedo = !redoStack.isEmpty
    }

    public func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(currentSnapshot())
        annotations = previous.annotations
        cropRect = previous.cropRect
        nextStepNumber = previous.nextStepNumber
        if let id = selectedAnnotationID, !annotations.contains(where: { $0.id == id }) {
            selectedAnnotationID = nil
        }
        syncUndoRedoFlags()
    }

    public func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(currentSnapshot())
        annotations = next.annotations
        cropRect = next.cropRect
        nextStepNumber = next.nextStepNumber
        if let id = selectedAnnotationID, !annotations.contains(where: { $0.id == id }) {
            selectedAnnotationID = nil
        }
        syncUndoRedoFlags()
    }

    // MARK: - Mutations

    public func addAnnotation(_ item: AnnotationItem) {
        pushUndoSnapshot()
        annotations.append(item)
        if case let .step(_, number, _) = item.kind {
            nextStepNumber = max(nextStepNumber, number + 1)
        }
        selectedAnnotationID = item.id
    }

    /// Updates an annotation in-place without creating an undo step (use `commitTransform` when drag ends).
    public func replaceAnnotation(_ item: AnnotationItem) {
        guard let idx = annotations.firstIndex(where: { $0.id == item.id }) else { return }
        annotations[idx] = item
    }

    /// Commits a multi-frame drag/resize operation as a single undo entry.
    public func commitTransform(from previousAnnotations: [AnnotationItem]) {
        guard previousAnnotations != annotations else { return }
        pushUndoSnapshot(DocumentSnapshot(annotations: previousAnnotations, cropRect: cropRect, nextStepNumber: nextStepNumber))
    }

    public func deleteSelected() {
        guard let id = selectedAnnotationID,
              let idx = annotations.firstIndex(where: { $0.id == id }) else { return }
        pushUndoSnapshot()
        annotations.remove(at: idx)
        selectedAnnotationID = nil
    }

    public func updateSelectedColor(_ color: AnnotationColor) {
        activeColor = color
        guard let id = selectedAnnotationID,
              let idx = annotations.firstIndex(where: { $0.id == id }) else { return }
        guard annotations[idx].color != color else { return }
        pushUndoSnapshot()
        annotations[idx].color = color
    }

    public func updateSelectedStrokeWidth(_ width: CGFloat) {
        strokeWidth = width
        guard let id = selectedAnnotationID,
              let idx = annotations.firstIndex(where: { $0.id == id }) else { return }
        guard annotations[idx].strokeWidth != width else { return }
        pushUndoSnapshot()
        annotations[idx].strokeWidth = width
    }

    public func updateSelectedRedactionStyle(_ style: RedactionStyle) {
        redactionStyle = style
        guard let id = selectedAnnotationID,
              let idx = annotations.firstIndex(where: { $0.id == id }),
              case let .redaction(rect, oldStyle, intensity) = annotations[idx].kind,
              oldStyle != style else { return }
        pushUndoSnapshot()
        annotations[idx].kind = .redaction(rect: rect, style: style, intensity: intensity)
    }

    public func updateSelectedRedactionIntensity(_ intensity: CGFloat) {
        redactionIntensity = intensity
        guard let id = selectedAnnotationID,
              let idx = annotations.firstIndex(where: { $0.id == id }),
              case let .redaction(rect, style, oldIntensity) = annotations[idx].kind,
              abs(oldIntensity - intensity) > 0.001 else { return }
        pushUndoSnapshot()
        annotations[idx].kind = .redaction(rect: rect, style: style, intensity: intensity)
    }

    public func updateSelectedFilled(_ filled: Bool) {
        shapeFilled = filled
        guard let id = selectedAnnotationID,
              let idx = annotations.firstIndex(where: { $0.id == id }) else { return }
        switch annotations[idx].kind {
        case let .rectangle(rect, radius, oldFilled) where oldFilled != filled:
            pushUndoSnapshot()
            annotations[idx].kind = .rectangle(rect: rect, cornerRadius: radius, filled: filled)
        case let .ellipse(rect, oldFilled) where oldFilled != filled:
            pushUndoSnapshot()
            annotations[idx].kind = .ellipse(rect: rect, filled: filled)
        default:
            break
        }
    }

    public func updateSelectedTextBackground(_ hasBackground: Bool) {
        textHasBackground = hasBackground
        guard let id = selectedAnnotationID,
              let idx = annotations.firstIndex(where: { $0.id == id }),
              case let .text(origin, content, fontSize, oldBG) = annotations[idx].kind,
              oldBG != hasBackground else { return }
        pushUndoSnapshot()
        annotations[idx].kind = .text(origin: origin, content: content, fontSize: fontSize, hasBackground: hasBackground)
    }

    public func updateSelectedTextFontSize(_ size: CGFloat) {
        textFontSize = size
        guard let id = selectedAnnotationID,
              let idx = annotations.firstIndex(where: { $0.id == id }),
              case let .text(origin, content, oldSize, hasBG) = annotations[idx].kind,
              abs(oldSize - size) > 0.1 else { return }
        pushUndoSnapshot()
        annotations[idx].kind = .text(origin: origin, content: content, fontSize: size, hasBackground: hasBG)
    }

    public func updateSelectedTextContent(id: UUID, newContent: String) {
        guard let idx = annotations.firstIndex(where: { $0.id == id }),
              case let .text(origin, oldContent, fontSize, hasBG) = annotations[idx].kind else { return }
        let trimmed = newContent.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            pushUndoSnapshot()
            annotations.remove(at: idx)
            if selectedAnnotationID == id {
                selectedAnnotationID = nil
            }
            return
        }
        guard oldContent != newContent else { return }
        pushUndoSnapshot()
        annotations[idx].kind = .text(origin: origin, content: newContent, fontSize: fontSize, hasBackground: hasBG)
    }

    public func updateSelectedSpotlightOpacity(_ opacity: CGFloat) {
        spotlightDimOpacity = opacity
        guard let id = selectedAnnotationID,
              let idx = annotations.firstIndex(where: { $0.id == id }),
              case let .spotlight(rect, radius, oldOpacity) = annotations[idx].kind,
              abs(oldOpacity - opacity) > 0.001 else { return }
        pushUndoSnapshot()
        annotations[idx].kind = .spotlight(rect: rect, cornerRadius: radius, dimOpacity: opacity)
    }

    public func resetStepCounter() {
        nextStepNumber = 1
    }

    public func applyCrop(_ rect: CGRect) {
        let imageBounds = CGRect(origin: .zero, size: imageSize)
        let clamped = rect.standardized.intersection(imageBounds)
        guard !clamped.isNull, clamped.width >= 8, clamped.height >= 8 else { return }
        pushUndoSnapshot()
        cropRect = clamped
        pendingCropRect = nil
        if activeTool == .crop {
            activeTool = .select
        }
    }

    public func resetCrop() {
        guard cropRect != nil || pendingCropRect != nil else { return }
        pushUndoSnapshot()
        cropRect = nil
        pendingCropRect = nil
    }

    public func renderFinalImage() -> CGImage? {
        AnnotationRenderer.render(
            image: originalImage,
            annotations: annotations,
            cropRect: cropRect,
            exportScale: exportScale
        )
    }

    public func exportEncodedData() -> (data: Data, cgImage: CGImage)? {
        guard let rendered = renderFinalImage(),
              let data = AnnotationRenderer.encode(
                  cgImage: rendered,
                  format: exportFormat,
                  jpegQuality: jpegQuality,
                  exportScale: exportScale
              ) else {
            return nil
        }
        return (data, rendered)
    }
}
