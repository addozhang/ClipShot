import AppKit
import SwiftUI
import ClipShotCore

final class PinPanel: NSPanel {
    var onEscape: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        onEscape?()
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Esc
            onEscape?()
        } else {
            super.keyDown(with: event)
        }
    }
}

@MainActor
final class PinWindowController {
    let id = UUID()
    let panel: PinPanel
    private let baseImageSize: NSSize
    private var currentScale: CGFloat = 1.0
    private let cgImage: CGImage
    private let pngData: Data
    private let onEdit: (CGImage) -> Void
    private let onCopy: (CGImage, Data) -> Void
    private let onClose: (UUID) -> Void

    init(
        cgImage: CGImage,
        pngData: Data,
        initialScaleFactor: CGFloat = 2.0,
        onEdit: @escaping (CGImage) -> Void,
        onCopy: @escaping (CGImage, Data) -> Void,
        onClose: @escaping (UUID) -> Void
    ) {
        self.cgImage = cgImage
        self.pngData = pngData
        self.onEdit = onEdit
        self.onCopy = onCopy
        self.onClose = onClose

        let logicalW = max(120, CGFloat(cgImage.width) / max(initialScaleFactor, 1.0))
        let logicalH = max(80, CGFloat(cgImage.height) / max(initialScaleFactor, 1.0))
        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let fitRatio = min(
            (screenFrame.width * 0.55) / logicalW,
            (screenFrame.height * 0.55) / logicalH,
            1.0
        )
        let initialSize = NSSize(width: round(logicalW * fitRatio), height: round(logicalH * fitRatio))
        self.baseImageSize = initialSize

        let initialOrigin = NSPoint(
            x: screenFrame.midX - initialSize.width * 0.5,
            y: screenFrame.midY - initialSize.height * 0.5
        )
        let panel = PinPanel(
            contentRect: NSRect(origin: initialOrigin, size: initialSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        self.panel = panel

        let contentView = PinContentView(
            image: NSImage.from(cgImage: cgImage),
            onZoom: { [weak self] delta in self?.adjustZoom(delta: delta) },
            onOpacityChange: { [weak self] alpha in self?.panel.alphaValue = alpha },
            onCopy: { [weak self] in
                guard let self else { return }
                self.onCopy(self.cgImage, self.pngData)
            },
            onEdit: { [weak self] in
                guard let self else { return }
                self.onEdit(self.cgImage)
            },
            onClose: { [weak self] in self?.close() }
        )

        let hosting = NSHostingView(rootView: contentView)
        hosting.frame = NSRect(origin: .zero, size: initialSize)
        panel.contentView = hosting
        panel.onEscape = { [weak self] in self?.close() }
    }

    func show() {
        panel.orderFrontRegardless()
    }

    func close() {
        panel.orderOut(nil)
        onClose(id)
    }

    private func adjustZoom(delta: CGFloat) {
        let factor: CGFloat = delta > 0 ? 1.08 : 0.92
        let newScale = min(max(currentScale * factor, 0.25), 4.0)
        guard abs(newScale - currentScale) > 0.001 else { return }
        currentScale = newScale

        let oldFrame = panel.frame
        let center = NSPoint(x: oldFrame.midX, y: oldFrame.midY)
        let newSize = NSSize(
            width: max(80, round(baseImageSize.width * currentScale)),
            height: max(60, round(baseImageSize.height * currentScale))
        )
        let newFrame = NSRect(
            x: center.x - newSize.width * 0.5,
            y: center.y - newSize.height * 0.5,
            width: newSize.width,
            height: newSize.height
        )
        panel.setFrame(newFrame, display: true)
    }
}

@MainActor
final class PinWindowManager {
    private var controllers: [UUID: PinWindowController] = [:]

    func pin(
        cgImage: CGImage,
        pngData: Data,
        backingScale: Double = 2.0,
        onEdit: @escaping (CGImage) -> Void,
        onCopy: @escaping (CGImage, Data) -> Void
    ) {
        let controller = PinWindowController(
            cgImage: cgImage,
            pngData: pngData,
            initialScaleFactor: CGFloat(backingScale),
            onEdit: onEdit,
            onCopy: onCopy,
            onClose: { [weak self] id in
                self?.controllers.removeValue(forKey: id)
            }
        )
        controllers[controller.id] = controller
        controller.show()
    }

    func closeAll() {
        let all = Array(controllers.values)
        controllers.removeAll()
        for c in all {
            c.panel.orderOut(nil)
        }
    }
}

private struct ScrollCatcherView: NSViewRepresentable {
    let onScroll: (CGFloat) -> Void
    let onDoubleClick: () -> Void
    let onCopy: () -> Void
    let onClose: () -> Void

    func makeNSView(context: Context) -> PinInteractionNSView {
        let view = PinInteractionNSView()
        view.onScroll = onScroll
        view.onDoubleClick = onDoubleClick
        view.onCopy = onCopy
        view.onClose = onClose
        return view
    }

    func updateNSView(_ nsView: PinInteractionNSView, context: Context) {
        nsView.onScroll = onScroll
        nsView.onDoubleClick = onDoubleClick
        nsView.onCopy = onCopy
        nsView.onClose = onClose
    }
}

private final class PinInteractionNSView: NSView {
    var onScroll: ((CGFloat) -> Void)?
    var onDoubleClick: (() -> Void)?
    var onCopy: (() -> Void)?
    var onClose: (() -> Void)?

    override func scrollWheel(with event: NSEvent) {
        if abs(event.scrollingDeltaY) > 0.1 {
            onScroll?(event.scrollingDeltaY)
        }
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            onDoubleClick?()
        } else {
            super.mouseDown(with: event)
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        let menu = NSMenu()
        let copyItem = NSMenuItem(title: L10n.copy, action: #selector(handleCopy), keyEquivalent: "")
        copyItem.target = self
        menu.addItem(copyItem)

        let editItem = NSMenuItem(title: L10n.editInClipShot, action: #selector(handleEdit), keyEquivalent: "")
        editItem.target = self
        menu.addItem(editItem)

        menu.addItem(.separator())

        let closeItem = NSMenuItem(title: L10n.close, action: #selector(handleClose), keyEquivalent: "")
        closeItem.target = self
        menu.addItem(closeItem)

        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    @objc private func handleCopy() { onCopy?() }
    @objc private func handleEdit() { onDoubleClick?() }
    @objc private func handleClose() { onClose?() }
}

private struct PinContentView: View {
    let image: NSImage
    let onZoom: (CGFloat) -> Void
    let onOpacityChange: (CGFloat) -> Void
    let onCopy: () -> Void
    let onEdit: () -> Void
    let onClose: () -> Void

    @State private var isHovered = false
    @State private var opacity: Double = 1.0
    @State private var showOpacitySlider = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fill)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.35), lineWidth: 1)
                )

            ScrollCatcherView(
                onScroll: onZoom,
                onDoubleClick: onEdit,
                onCopy: onCopy,
                onClose: onClose
            )

            if isHovered {
                VStack(alignment: .trailing, spacing: 6) {
                    HStack(spacing: 4) {
                        pinButton(icon: "circle.lefthalf.filled", tooltip: L10n.opacity) {
                            showOpacitySlider.toggle()
                        }
                        pinButton(icon: "doc.on.doc", tooltip: L10n.copy, action: onCopy)
                        pinButton(icon: "pencil", tooltip: L10n.edit, action: onEdit)
                        pinButton(icon: "xmark", tooltip: L10n.close, action: onClose)
                    }
                    .padding(4)
                    .background(.ultraThinMaterial, in: Capsule())

                    if showOpacitySlider {
                        Slider(value: $opacity, in: 0.25...1.0)
                            .frame(width: 110)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(.ultraThinMaterial, in: Capsule())
                            .onChange(of: opacity) { _, newValue in
                                onOpacityChange(CGFloat(newValue))
                            }
                    }
                }
                .padding(8)
                .transition(.opacity)
            }
        }
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovered = hovering
                if !hovering { showOpacitySlider = false }
            }
        }
    }

    private func pinButton(icon: String, tooltip: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 22, height: 22)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(tooltip)
    }
}
