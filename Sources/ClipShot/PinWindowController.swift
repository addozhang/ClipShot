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
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.22
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            panel.animator().alphaValue = 1
        }
    }

    func close() {
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.16
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.panel.orderOut(nil)
                self.onClose(self.id)
            }
        })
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
    let onCopy: () -> Void
    let onEdit: () -> Void
    let onClose: () -> Void

    @State private var isHovered = false
    @State private var opacity: Double = 1.0
    @State private var showOpacitySlider = false
    @State private var showOpacityBadge = false
    @State private var opacityHideTask: DispatchWorkItem?
    @State private var didCopyFlash = false

    private let imageCornerRadius: CGFloat = 10

    var body: some View {
        ZStack {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fill)
                .clipShape(RoundedRectangle(cornerRadius: imageCornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: imageCornerRadius, style: .continuous)
                        .strokeBorder(Color.black.opacity(0.16), lineWidth: 0.5)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: imageCornerRadius, style: .continuous)
                        .inset(by: 0.5)
                        .strokeBorder(Color.white.opacity(isHovered ? 0.55 : 0.36), lineWidth: 0.9)
                )
                .opacity(opacity)

            ScrollCatcherView(
                onScroll: onZoom,
                onDoubleClick: onEdit,
                onCopy: handleCopyWithFeedback,
                onClose: onClose
            )

            // Centered transient opacity percentage badge when adjusting opacity
            if showOpacityBadge {
                HStack(spacing: 5) {
                    Image(systemName: "circle.lefthalf.filled")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text(verbatim: "\(Int(round(opacity * 100)))%")
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.primary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .modifier(PinGlassCapsuleModifier())
                .shadow(color: Color.black.opacity(0.22), radius: 10, y: 4)
                .transition(.scale(scale: 0.9).combined(with: .opacity))
                .allowsHitTesting(false)
            }

            // Floating glass toolbar pill in top-right on hover
            if isHovered {
                VStack(alignment: .trailing, spacing: 6) {
                    HStack(spacing: 3) {
                        PinToolbarButton(
                            icon: "circle.lefthalf.filled",
                            tooltip: L10n.opacity,
                            isActive: showOpacitySlider
                        ) {
                            withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                                showOpacitySlider.toggle()
                            }
                        }
                        PinToolbarButton(
                            icon: didCopyFlash ? "checkmark" : "doc.on.doc",
                            tooltip: L10n.copy,
                            activeTint: didCopyFlash ? .green : nil,
                            action: handleCopyWithFeedback
                        )
                        PinToolbarButton(icon: "pencil", tooltip: L10n.edit, action: onEdit)
                        PinToolbarButton(icon: "xmark", tooltip: L10n.close, destructiveHover: true, action: onClose)
                    }
                    .padding(.horizontal, 5)
                    .padding(.vertical, 4)
                    .modifier(PinGlassCapsuleModifier())
                    .shadow(color: Color.black.opacity(0.22), radius: 10, y: 4)

                    if showOpacitySlider {
                        HStack(spacing: 8) {
                            Slider(value: $opacity, in: 0.25...1.0)
                                .controlSize(.small)
                                .frame(width: 98)
                                .onChange(of: opacity) { _, _ in
                                    flashOpacityBadge()
                                }
                            Text(verbatim: "\(Int(round(opacity * 100)))%")
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.primary.opacity(0.88))
                                .frame(width: 34, alignment: .trailing)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .modifier(PinGlassCapsuleModifier())
                        .shadow(color: Color.black.opacity(0.20), radius: 8, y: 3)
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(8)
                .transition(.scale(scale: 0.94, anchor: .topTrailing).combined(with: .opacity))
            }
        }
        .onHover { hovering in
            withAnimation(.spring(response: 0.22, dampingFraction: 0.84)) {
                isHovered = hovering
                if !hovering {
                    showOpacitySlider = false
                }
            }
        }
    }

    private func handleCopyWithFeedback() {
        onCopy()
        withAnimation(.easeInOut(duration: 0.16)) {
            didCopyFlash = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
            withAnimation(.easeInOut(duration: 0.2)) {
                didCopyFlash = false
            }
        }
    }

    private func flashOpacityBadge() {
        opacityHideTask?.cancel()
        withAnimation(.easeOut(duration: 0.14)) {
            showOpacityBadge = true
        }
        let task = DispatchWorkItem {
            withAnimation(.easeInOut(duration: 0.28)) {
                showOpacityBadge = false
            }
        }
        opacityHideTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.85, execute: task)
    }
}

private struct PinGlassCapsuleModifier: ViewModifier {
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            content
                .glassEffect(.regular, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.52),
                                    Color.white.opacity(0.16)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.8
                        )
                        .allowsHitTesting(false)
                )
        } else {
            fallbackBody(content: content)
        }
        #else
        fallbackBody(content: content)
        #endif
    }

    private func fallbackBody(content: Content) -> some View {
        content
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.45),
                                Color.white.opacity(0.14)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.8
                    )
                    .allowsHitTesting(false)
            )
    }
}

private struct PinToolbarButton: View {
    let icon: String
    let tooltip: String
    var isActive: Bool = false
    var activeTint: Color? = nil
    var destructiveHover: Bool = false
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(foregroundColor)
                .frame(width: 24, height: 24)
                .background(backgroundColor, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(tooltip)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
    }

    private var foregroundColor: Color {
        if let activeTint { return activeTint }
        if isActive { return .accentColor }
        if isHovered && destructiveHover { return .red }
        return .primary.opacity(isHovered ? 1.0 : 0.88)
    }

    private var backgroundColor: Color {
        if isActive { return Color.accentColor.opacity(0.18) }
        if isHovered {
            return destructiveHover ? Color.red.opacity(0.16) : Color.primary.opacity(0.14)
        }
        return .clear
    }
}
