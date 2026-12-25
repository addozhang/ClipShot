import AppKit
import SwiftUI
import UniformTypeIdentifiers
import ClipShotCore

@MainActor
final class EditorWindowController: NSWindowController, NSWindowDelegate {
    let editorDocument: EditorDocument
    private let settings: AppSettings
    private let clipboardMonitor: ClipboardMonitor
    private let onPinImage: (CGImage, Data) -> Void
    private let onCloseCallback: (UUID?, EditorWindowController) -> Void

    init(
        document: EditorDocument,
        settings: AppSettings,
        clipboardMonitor: ClipboardMonitor,
        onPinImage: @escaping (CGImage, Data) -> Void,
        onClose: @escaping (UUID?, EditorWindowController) -> Void
    ) {
        self.editorDocument = document
        self.settings = settings
        self.clipboardMonitor = clipboardMonitor
        self.onPinImage = onPinImage
        self.onCloseCallback = onClose

        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let idealW = max(920, min(screenFrame.width * 0.82, CGFloat(document.originalImage.width) * 0.65 + 160))
        let idealH = max(580, min(screenFrame.height * 0.82, CGFloat(document.originalImage.height) * 0.65 + 180))

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: idealW, height: idealH),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = L10n.editorTitle
        window.titlebarAppearsTransparent = true
        window.minSize = NSSize(width: 820, height: 500)
        window.isReleasedWhenClosed = false
        window.center()

        super.init(window: window)
        window.delegate = self

        let rootView = EditorView(
            document: document,
            onCopy: { [weak self] in self?.handleCopy() },
            onSave: { [weak self] in self?.handleSave() },
            onPin: { [weak self] in self?.handlePin() },
            onClose: { [weak self] in self?.closeEditor() }
        )
        window.contentView = NSHostingView(rootView: rootView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func present() {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    private func handleCopy() {
        guard let exported = editorDocument.exportEncodedData() else { return }
        clipboardMonitor.writeImageToClipboard(
            data: exported.data,
            format: editorDocument.exportFormat,
            cgImage: exported.cgImage
        )
        if settings.closeEditorAfterCopy {
            closeEditor(dismissOverlay: true)
        }
    }

    private func handleSave() {
        guard let exported = editorDocument.exportEncodedData() else { return }
        let panel = NSSavePanel()
        panel.title = L10n.saveImageTitle
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        panel.nameFieldStringValue = "ClipShot-\(formatter.string(from: Date())).\(editorDocument.exportFormat.fileExtension)"
        panel.allowedContentTypes = [editorDocument.exportFormat == .png ? .png : .jpeg]

        guard let window else { return }
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let url = panel.url else { return }
            try? exported.data.write(to: url, options: .atomic)
        }
    }

    private func handlePin() {
        guard let rendered = editorDocument.renderFinalImage(),
              let pngData = AnnotationRenderer.encode(cgImage: rendered, format: .png, jpegQuality: 1.0, exportScale: .twoX) else {
            return
        }
        onPinImage(rendered, pngData)
    }

    func closeEditor(dismissOverlay: Bool = false) {
        window?.close()
        if dismissOverlay {
            onCloseCallback(editorDocument.captureID, self)
        }
    }

    func windowWillClose(_ notification: Notification) {
        onCloseCallback(nil, self)
    }
}
