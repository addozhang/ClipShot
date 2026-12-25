import AppKit
import SwiftUI
import UniformTypeIdentifiers
import ClipShotCore

@MainActor
final class EditorUIState: ObservableObject {
    @Published var showCopiedToast: Bool = false
    @Published var toolbarHeight: CGFloat = 46
    @Published var trafficLightLeadingInset: CGFloat = 80

    private var hideToastWorkItem: DispatchWorkItem?

    func triggerCopiedToast() {
        hideToastWorkItem?.cancel()
        withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
            showCopiedToast = true
        }
        let work = DispatchWorkItem { [weak self] in
            withAnimation(.easeOut(duration: 0.22)) {
                self?.showCopiedToast = false
            }
        }
        hideToastWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.45, execute: work)
    }
}

@MainActor
final class EditorWindowController: NSWindowController, NSWindowDelegate {
    let editorDocument: EditorDocument
    private let settings: AppSettings
    private let clipboardMonitor: ClipboardMonitor
    private let onPinImage: (CGImage, Data) -> Void
    private let onCloseCallback: (UUID?, EditorWindowController) -> Void
    private let uiState = EditorUIState()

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
        let idealW = max(1060, min(screenFrame.width * 0.86, CGFloat(document.originalImage.width) * 0.72 + 180))
        let idealH = max(640, min(screenFrame.height * 0.86, CGFloat(document.originalImage.height) * 0.72 + 190))

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: idealW, height: idealH),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = L10n.editorTitle
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.isMovableByWindowBackground = false
        let toolbar = NSToolbar(identifier: "ClipShotEditorToolbar")
        toolbar.showsBaselineSeparator = false
        window.toolbar = toolbar
        window.toolbarStyle = .unifiedCompact
        window.minSize = NSSize(width: 960, height: 540)
        window.isReleasedWhenClosed = false
        window.center()

        super.init(window: window)
        window.delegate = self

        let rootView = EditorView(
            document: document,
            uiState: uiState,
            onCopy: { [weak self] in self?.handleCopy() },
            onSave: { [weak self] in self?.handleSave() },
            onPin: { [weak self] in self?.handlePin() },
            onClose: { [weak self] in self?.closeEditor() }
        )
        window.contentView = NSHostingView(rootView: rootView)
        syncTitlebarMetrics()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func present() {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        syncTitlebarMetrics()
        DispatchQueue.main.async { [weak self] in
            self?.syncTitlebarMetrics()
        }
    }

    func windowDidResize(_ notification: Notification) {
        syncTitlebarMetrics()
    }

    private func syncTitlebarMetrics() {
        guard let window else { return }
        if let closeButton = window.standardWindowButton(.closeButton),
           let zoomButton = window.standardWindowButton(.zoomButton) {
            let closeInWindow = closeButton.convert(closeButton.bounds, to: nil)
            let zoomInWindow = zoomButton.convert(zoomButton.bounds, to: nil)
            let topToCenter = window.frame.height - closeInWindow.midY
            let measuredHeight = max(40, min(56, round(topToCenter * 2)))
            let measuredLeading = max(76, ceil(zoomInWindow.maxX + 14))
            if abs(uiState.toolbarHeight - measuredHeight) > 0.5 {
                uiState.toolbarHeight = measuredHeight
            }
            if abs(uiState.trafficLightLeadingInset - measuredLeading) > 0.5 {
                uiState.trafficLightLeadingInset = measuredLeading
            }
        }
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
        } else {
            uiState.triggerCopiedToast()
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
