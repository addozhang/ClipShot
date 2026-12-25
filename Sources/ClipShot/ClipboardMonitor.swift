import AppKit
import ClipShotCore

@MainActor
final class ClipboardMonitor {
    private let pasteboard = NSPasteboard.general
    private let settings: AppSettings
    private var timer: Timer?
    private var lastChangeCount: Int
    private var lastIgnoredChangeCount: Int = -1

    var onCapture: ((CaptureItem) -> Void)?

    init(settings: AppSettings) {
        self.settings = settings
        self.lastChangeCount = pasteboard.changeCount
    }

    func start() {
        guard timer == nil else { return }
        lastChangeCount = pasteboard.changeCount
        timer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.pollPasteboard()
            }
        }
        timer?.tolerance = 0.05
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func pollPasteboard() {
        guard settings.isMonitoringEnabled else {
            lastChangeCount = pasteboard.changeCount
            return
        }

        let currentCount = pasteboard.changeCount
        guard currentCount != lastChangeCount else { return }
        lastChangeCount = currentCount

        if currentCount == lastIgnoredChangeCount {
            return
        }

        let types = (pasteboard.types ?? []).map(\.rawValue)
        guard ClipboardClassifier.shouldAccept(types: types, smartPureImageFilter: settings.smartPureImageFilter) else {
            return
        }

        if let item = readCurrentClipboardImage() {
            onCapture?(item)
        }
    }

    /// Reads an image from the current clipboard on demand (ignores smart pure-image filter).
    func readCurrentClipboardImage() -> CaptureItem? {
        let preferredTypes: [NSPasteboard.PasteboardType] = [
            .png,
            .tiff,
            NSPasteboard.PasteboardType("public.jpeg"),
            NSPasteboard.PasteboardType("public.heic")
        ]

        let scale = Double(NSScreen.main?.backingScaleFactor ?? 2.0)

        for type in preferredTypes {
            if let data = pasteboard.data(forType: type),
               let capture = CaptureItem.make(from: data, source: .clipboard, backingScale: scale) {
                return capture
            }
        }

        if let objects = pasteboard.readObjects(forClasses: [NSImage.self], options: nil) as? [NSImage],
           let image = objects.first,
           let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            return CaptureItem.make(from: cgImage, source: .clipboard, backingScale: scale)
        }

        return nil
    }

    /// Writes rendered image data to the clipboard and marks it so ClipShot never re-triggers on its own output.
    func writeImageToClipboard(data: Data, format: ExportFormat, cgImage: CGImage) {
        pasteboard.clearContents()

        let item = NSPasteboardItem()
        let primaryType: NSPasteboard.PasteboardType = format == .jpeg
            ? NSPasteboard.PasteboardType("public.jpeg")
            : .png
        item.setData(data, forType: primaryType)

        // Provide PNG as secondary format for JPEG exports so picky apps (e.g., Slack/WeChat) paste smoothly.
        if format == .jpeg,
           let pngFallback = AnnotationRenderer.encode(cgImage: cgImage, format: .png, jpegQuality: 1.0, exportScale: .twoX) {
            item.setData(pngFallback, forType: .png)
        }

        // Self-marker prevents triggering a new overlay card.
        item.setData(Data("1".utf8), forType: NSPasteboard.PasteboardType(ClipboardSelfMarker.pasteboardType))

        pasteboard.writeObjects([item])
        lastIgnoredChangeCount = pasteboard.changeCount
        lastChangeCount = pasteboard.changeCount
    }
}
