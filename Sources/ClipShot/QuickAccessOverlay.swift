import AppKit
import SwiftUI
import ClipShotCore

final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
private final class OverlayEntry {
    let capture: CaptureItem
    let panel: OverlayPanel
    let thumbnail: NSImage
    var remainingSeconds: Double
    var isHovered: Bool = false

    init(capture: CaptureItem, panel: OverlayPanel, thumbnail: NSImage, duration: Double) {
        self.capture = capture
        self.panel = panel
        self.thumbnail = thumbnail
        self.remainingSeconds = duration
    }
}

@MainActor
final class OverlayManager {
    static let cardWidth: CGFloat = 248
    static let cardHeight: CGFloat = 186
    static let cardSpacing: CGFloat = 10
    static let edgeMargin: CGFloat = 18
    static let maxStackedCards: Int = 4

    private let settings: AppSettings
    private var entries: [OverlayEntry] = []
    private var tickTimer: Timer?

    var onEdit: ((CaptureItem) -> Void)?
    var onSave: ((CaptureItem) -> Void)?
    var onPin: ((CaptureItem) -> Void)?

    init(settings: AppSettings) {
        self.settings = settings
    }

    func show(capture: CaptureItem) {
        guard let image = NSImage.from(data: capture.imageData) else { return }

        // Remove oldest if stack is full.
        if entries.count >= Self.maxStackedCards, let oldest = entries.first {
            dismiss(id: oldest.capture.id, animated: false)
        }

        let panel = OverlayPanel(
            contentRect: NSRect(x: 0, y: 0, width: Self.cardWidth, height: Self.cardHeight),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.ignoresMouseEvents = false

        let duration = settings.overlayAutoDismissSeconds
        let entry = OverlayEntry(capture: capture, panel: panel, thumbnail: image, duration: duration)

        let cardView = OverlayCardView(
            capture: capture,
            thumbnail: image,
            onHoverChanged: { [weak self] hovered in
                self?.setHovered(id: capture.id, hovered: hovered)
            },
            onEdit: { [weak self] in
                self?.onEdit?(capture)
            },
            onSave: { [weak self] in
                self?.onSave?(capture)
            },
            onPin: { [weak self] in
                self?.onPin?(capture)
                self?.dismiss(id: capture.id)
            },
            onClose: { [weak self] in
                self?.dismiss(id: capture.id)
            }
        )

        let hosting = NSHostingView(rootView: cardView)
        hosting.frame = NSRect(x: 0, y: 0, width: Self.cardWidth, height: Self.cardHeight)
        panel.contentView = hosting

        entries.append(entry)
        layoutPanels(animated: true, newlyAddedID: capture.id)
        ensureTimerRunning()
    }

    func dismiss(id: UUID, animated: Bool = true) {
        guard let index = entries.firstIndex(where: { $0.capture.id == id }) else { return }
        let entry = entries.remove(at: index)

        if animated {
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.18
                entry.panel.animator().alphaValue = 0
            }, completionHandler: {
                Task { @MainActor in
                    entry.panel.orderOut(nil)
                }
            })
        } else {
            entry.panel.orderOut(nil)
        }

        layoutPanels(animated: true, newlyAddedID: nil)
        if entries.isEmpty {
            tickTimer?.invalidate()
            tickTimer = nil
        }
    }

    func dismissAll() {
        let copy = entries
        entries.removeAll()
        tickTimer?.invalidate()
        tickTimer = nil
        for entry in copy {
            entry.panel.orderOut(nil)
        }
    }

    private func setHovered(id: UUID, hovered: Bool) {
        guard let entry = entries.first(where: { $0.capture.id == id }) else { return }
        entry.isHovered = hovered
        if hovered {
            // Give the user breathing room after unhovering.
            let configured = settings.overlayAutoDismissSeconds
            if configured > 0 {
                entry.remainingSeconds = max(entry.remainingSeconds, min(configured, 3.0))
            }
        }
    }

    private func ensureTimerRunning() {
        guard tickTimer == nil else { return }
        tickTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tickTimers()
            }
        }
    }

    private func tickTimers() {
        let configured = settings.overlayAutoDismissSeconds
        guard configured > 0 else { return }

        var toDismiss: [UUID] = []
        for entry in entries where !entry.isHovered {
            entry.remainingSeconds -= 0.25
            if entry.remainingSeconds <= 0 {
                toDismiss.append(entry.capture.id)
            }
        }
        for id in toDismiss {
            dismiss(id: id)
        }
    }

    private func layoutPanels(animated: Bool, newlyAddedID: UUID?) {
        let screen = NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let corner = settings.overlayCorner

        for (index, entry) in entries.reversed().enumerated() {
            let x: CGFloat
            switch corner {
            case .bottomLeft, .topLeft:
                x = visible.minX + Self.edgeMargin
            case .bottomRight, .topRight:
                x = visible.maxX - Self.cardWidth - Self.edgeMargin
            }

            let y: CGFloat
            switch corner {
            case .bottomLeft, .bottomRight:
                y = visible.minY + Self.edgeMargin + CGFloat(index) * (Self.cardHeight + Self.cardSpacing)
            case .topLeft, .topRight:
                y = visible.maxY - Self.cardHeight - Self.edgeMargin - CGFloat(index) * (Self.cardHeight + Self.cardSpacing)
            }

            let targetFrame = NSRect(x: x, y: y, width: Self.cardWidth, height: Self.cardHeight)

            if entry.capture.id == newlyAddedID {
                let offsetX: CGFloat = (corner == .bottomLeft || corner == .topLeft) ? -28 : 28
                entry.panel.setFrame(targetFrame.offsetBy(dx: offsetX, dy: 0), display: false)
                entry.panel.alphaValue = 0
                entry.panel.orderFrontRegardless()
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.22
                    ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    entry.panel.animator().setFrame(targetFrame, display: true)
                    entry.panel.animator().alphaValue = 1
                }
            } else if animated {
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.18
                    ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                    entry.panel.animator().setFrame(targetFrame, display: true)
                }
            } else {
                entry.panel.setFrame(targetFrame, display: true)
            }
        }
    }
}

private struct OverlayCardView: View {
    let capture: CaptureItem
    let thumbnail: NSImage
    let onHoverChanged: (Bool) -> Void
    let onEdit: () -> Void
    let onSave: () -> Void
    let onPin: () -> Void
    let onClose: () -> Void

    @State private var isHovered = false

    var body: some View {
        VStack(spacing: 8) {
            ZStack(alignment: .bottomTrailing) {
                DraggableThumbnailRepresentable(
                    image: thumbnail,
                    cornerRadius: 8,
                    imageProvider: {
                        (image: thumbnail, data: capture.imageData, fileExtension: "png")
                    },
                    onClick: onEdit
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                Text(capture.dimensionsText)
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.black.opacity(0.55), in: Capsule())
                    .padding(6)
                    .allowsHitTesting(false)
            }
            .frame(height: 132)

            HStack(spacing: 6) {
                overlayActionButton(icon: "pencil", label: L10n.edit, primary: true, action: onEdit)
                overlayIconButton(icon: "square.and.arrow.down", tooltip: L10n.save, action: onSave)
                overlayIconButton(icon: "pin", tooltip: L10n.pin, action: onPin)
                overlayIconButton(icon: "xmark", tooltip: L10n.close, action: onClose)
            }
        }
        .padding(10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(isHovered ? 0.35 : 0.2), lineWidth: 1)
        )
        .onHover { hovering in
            isHovered = hovering
            onHoverChanged(hovering)
        }
    }

    private func overlayActionButton(icon: String, label: String, primary: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                Text(label)
                    .font(.system(size: 11, weight: .semibold))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 26)
            .foregroundStyle(primary ? .white : .primary)
            .background(
                primary ? Color.accentColor : Color.primary.opacity(0.08),
                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
            )
        }
        .buttonStyle(.plain)
    }

    private func overlayIconButton(icon: String, tooltip: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 28, height: 26)
                .foregroundStyle(.primary)
                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(tooltip)
    }
}
