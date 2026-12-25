import AppKit
import SwiftUI
import ClipShotCore

final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
private final class OverlayCardState: ObservableObject {
    @Published var progress: Double
    @Published var isHovered: Bool = false
    @Published var isPresented: Bool = false
    @Published var isDismissing: Bool = false
    @Published var showsCountdown: Bool

    init(progress: Double, showsCountdown: Bool) {
        self.progress = progress
        self.showsCountdown = showsCountdown
    }
}

@MainActor
private final class OverlayEntry {
    let capture: CaptureItem
    let panel: OverlayPanel
    let thumbnail: NSImage
    let state: OverlayCardState
    let isPreview: Bool
    var remainingSeconds: Double
    var totalSeconds: Double
    var isDismissing: Bool = false

    init(capture: CaptureItem, panel: OverlayPanel, thumbnail: NSImage, duration: Double, isPreview: Bool) {
        self.capture = capture
        self.panel = panel
        self.thumbnail = thumbnail
        self.isPreview = isPreview
        self.totalSeconds = duration
        self.remainingSeconds = duration
        self.state = OverlayCardState(
            progress: duration > 0 ? 1.0 : 0.0,
            showsCountdown: duration > 0
        )
    }
}

@MainActor
final class OverlayManager {
    static let cardWidth: CGFloat = 258
    static let cardHeight: CGFloat = 210
    static let shadowInset: CGFloat = 16
    static let cardSpacing: CGFloat = 8
    static let edgeMargin: CGFloat = 18
    static let maxStackedCards: Int = 4
    private static let tickInterval: TimeInterval = 0.05

    private let settings: AppSettings
    private var entries: [OverlayEntry] = []
    private var tickTimer: Timer?

    var onEdit: ((CaptureItem) -> Void)?
    var onSave: ((CaptureItem) -> Void)?
    var onPin: ((CaptureItem) -> Void)?

    init(settings: AppSettings) {
        self.settings = settings
    }

    func show(capture: CaptureItem, isPreview: Bool = false) {
        guard let image = NSImage.from(data: capture.imageData) else { return }

        // If previewing, replace any existing preview immediately so repeated clicks
        // cleanly showcase the card in the newly selected corner.
        if isPreview {
            let existingPreviews = entries.filter { $0.isPreview }.map(\.capture.id)
            for id in existingPreviews {
                dismiss(id: id, animated: false)
            }
        }

        // Remove oldest if stack is full.
        if entries.count >= Self.maxStackedCards, let oldest = entries.first {
            dismiss(id: oldest.capture.id, animated: false)
        }

        let panelSize = NSSize(
            width: Self.cardWidth + Self.shadowInset * 2,
            height: Self.cardHeight + Self.shadowInset * 2
        )
        let panel = OverlayPanel(
            contentRect: NSRect(origin: .zero, size: panelSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.ignoresMouseEvents = false

        let duration = settings.overlayAutoDismissSeconds
        let entry = OverlayEntry(capture: capture, panel: panel, thumbnail: image, duration: duration, isPreview: isPreview)
        let corner = settings.overlayCorner

        let cardView = OverlayCardView(
            capture: capture,
            thumbnail: image,
            isPreview: isPreview,
            entryFromLeft: corner == .bottomLeft || corner == .topLeft,
            state: entry.state,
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
        hosting.frame = NSRect(origin: .zero, size: panelSize)
        panel.contentView = hosting

        entries.append(entry)
        layoutPanels(animated: true, newlyAddedID: capture.id)
        ensureTimerRunning()
    }

    func dismiss(id: UUID, animated: Bool = true) {
        guard let index = entries.firstIndex(where: { $0.capture.id == id }) else { return }
        let entry = entries.remove(at: index)
        guard !entry.isDismissing else { return }
        entry.isDismissing = true

        if animated {
            withAnimation(.spring(response: 0.24, dampingFraction: 0.9)) {
                entry.state.isDismissing = true
                entry.state.isPresented = false
            }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.22
                ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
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
        withAnimation(.easeInOut(duration: 0.16)) {
            entry.state.isHovered = hovered
        }
        if !hovered {
            // Give the user comfortable breathing room after moving the cursor away.
            let configured = settings.overlayAutoDismissSeconds
            if configured > 0 {
                if entry.totalSeconds != configured {
                    entry.totalSeconds = configured
                }
                if entry.remainingSeconds < min(configured, 2.2) {
                    entry.remainingSeconds = min(configured, 2.2)
                    entry.state.progress = min(1.0, entry.remainingSeconds / max(entry.totalSeconds, 0.1))
                }
            }
        }
    }

    private func ensureTimerRunning() {
        guard tickTimer == nil else { return }
        tickTimer = Timer.scheduledTimer(withTimeInterval: Self.tickInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tickTimers()
            }
        }
    }

    private func tickTimers() {
        let configured = settings.overlayAutoDismissSeconds
        var toDismiss: [UUID] = []

        for entry in entries {
            if configured <= 0 {
                if entry.state.showsCountdown {
                    entry.state.showsCountdown = false
                }
                continue
            }

            if !entry.state.showsCountdown {
                entry.totalSeconds = configured
                entry.remainingSeconds = configured
                entry.state.progress = 1.0
                entry.state.showsCountdown = true
            } else if abs(entry.totalSeconds - configured) > 0.01 {
                let ratio = entry.totalSeconds > 0 ? (entry.remainingSeconds / entry.totalSeconds) : 1.0
                entry.totalSeconds = configured
                entry.remainingSeconds = max(0.5, configured * ratio)
            }

            if entry.state.isHovered {
                continue
            }

            entry.remainingSeconds = max(0, entry.remainingSeconds - Self.tickInterval)
            entry.state.progress = entry.totalSeconds > 0
                ? min(1.0, max(0.0, entry.remainingSeconds / entry.totalSeconds))
                : 0.0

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
        let panelW = Self.cardWidth + Self.shadowInset * 2
        let panelH = Self.cardHeight + Self.shadowInset * 2

        for (index, entry) in entries.reversed().enumerated() {
            let cardX: CGFloat
            switch corner {
            case .bottomLeft, .topLeft:
                cardX = visible.minX + Self.edgeMargin
            case .bottomRight, .topRight:
                cardX = visible.maxX - Self.cardWidth - Self.edgeMargin
            }

            let cardY: CGFloat
            switch corner {
            case .bottomLeft, .bottomRight:
                cardY = visible.minY + Self.edgeMargin + CGFloat(index) * (Self.cardHeight + Self.cardSpacing)
            case .topLeft, .topRight:
                cardY = visible.maxY - Self.cardHeight - Self.edgeMargin - CGFloat(index) * (Self.cardHeight + Self.cardSpacing)
            }

            let targetFrame = NSRect(
                x: cardX - Self.shadowInset,
                y: cardY - Self.shadowInset,
                width: panelW,
                height: panelH
            )

            if entry.capture.id == newlyAddedID {
                let offsetX: CGFloat = (corner == .bottomLeft || corner == .topLeft) ? -22 : 22
                entry.panel.setFrame(targetFrame.offsetBy(dx: offsetX, dy: 0), display: false)
                entry.panel.alphaValue = 0
                entry.panel.orderFrontRegardless()
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.30
                    ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                    entry.panel.animator().setFrame(targetFrame, display: true)
                    entry.panel.animator().alphaValue = 1
                }
                DispatchQueue.main.async {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                        entry.state.isPresented = true
                    }
                }
            } else if animated {
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.24
                    ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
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
    let isPreview: Bool
    let entryFromLeft: Bool
    @ObservedObject var state: OverlayCardState
    let onHoverChanged: (Bool) -> Void
    let onEdit: () -> Void
    let onSave: () -> Void
    let onPin: () -> Void
    let onClose: () -> Void

    private let cornerRadius: CGFloat = 18

    var body: some View {
        cardContent
            .scaleEffect(cardScale)
            .offset(x: cardOffsetX, y: state.isHovered ? -1.5 : 0)
            .padding(OverlayManager.shadowInset)
            .frame(
                width: OverlayManager.cardWidth + OverlayManager.shadowInset * 2,
                height: OverlayManager.cardHeight + OverlayManager.shadowInset * 2
            )
    }

    private var cardScale: CGFloat {
        if state.isDismissing { return 0.94 }
        if !state.isPresented { return 0.93 }
        return state.isHovered ? 1.016 : 1.0
    }

    private var cardOffsetX: CGFloat {
        if state.isDismissing { return entryFromLeft ? -14 : 14 }
        return 0
    }

    private var cardContent: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 8) {
                thumbnailSection
                actionRow
            }
            .padding(.horizontal, 10)
            .padding(.top, 10)
            .padding(.bottom, 12)

            if state.showsCountdown {
                countdownHairline
                    .padding(.horizontal, 14)
                    .padding(.bottom, 4.5)
            }
        }
        .frame(width: OverlayManager.cardWidth, height: OverlayManager.cardHeight)
        .modifier(OverlayGlassSurfaceModifier(cornerRadius: cornerRadius, isHovered: state.isHovered))
        .shadow(
            color: Color.black.opacity(state.isHovered ? 0.28 : 0.18),
            radius: state.isHovered ? 16 : 11,
            x: 0,
            y: state.isHovered ? 8 : 5
        )
        .shadow(
            color: Color.black.opacity(state.isHovered ? 0.10 : 0.06),
            radius: 2,
            x: 0,
            y: 1
        )
        .onHover { hovering in
            onHoverChanged(hovering)
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.8), value: state.isHovered)
    }

    private var thumbnailSection: some View {
        ZStack {
            DraggableThumbnailRepresentable(
                image: thumbnail,
                cornerRadius: 10,
                imageProvider: {
                    (image: thumbnail, data: capture.imageData, fileExtension: "png")
                },
                onClick: onEdit
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75)
                    .allowsHitTesting(false)
            )

            // Top-left preview tag when triggered from Preferences
            if isPreview {
                VStack {
                    HStack {
                        Text(L10n.previewBadge)
                            .font(.system(size: 8.5, weight: .bold, design: .rounded))
                            .tracking(0.6)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2.5)
                            .background(Color.accentColor.opacity(0.92), in: Capsule())
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.32), lineWidth: 0.5))
                        Spacer()
                    }
                    Spacer()
                }
                .padding(7)
                .allowsHitTesting(false)
            }

            // Bottom-right dimensions pill + subtle pause indicator when hovered
            VStack {
                Spacer()
                HStack(spacing: 5) {
                    if state.isHovered && state.showsCountdown {
                        Image(systemName: "pause.fill")
                            .font(.system(size: 7.5, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 17, height: 17)
                            .background(Color.black.opacity(0.56), in: Circle())
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.2), lineWidth: 0.5))
                            .transition(.scale(scale: 0.7).combined(with: .opacity))
                    }
                    Spacer()
                    Text(verbatim: capture.dimensionsText)
                        .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 2)
                        .background(Color.black.opacity(0.52), in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5))
                }
                .padding(7)
                .allowsHitTesting(false)
            }
        }
        .frame(height: 149)
    }

    private var actionRow: some View {
        HStack(spacing: 6) {
            OverlayPrimaryButton(icon: "pencil", label: L10n.edit, action: onEdit)
            OverlayIconButton(icon: "square.and.arrow.down", tooltip: L10n.save, action: onSave)
            OverlayIconButton(icon: "pin", tooltip: L10n.pin, action: onPin)
            OverlayIconButton(icon: "xmark", tooltip: L10n.close, destructiveHover: true, action: onClose)
        }
    }

    private var countdownHairline: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let clamped = min(1.0, max(0.0, state.progress))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.12))
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: state.isHovered
                                ? [Color.orange.opacity(0.75), Color.orange.opacity(0.45)]
                                : [Color.accentColor.opacity(0.95), Color.accentColor.opacity(0.55)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(clamped > 0.01 ? 3 : 0, width * clamped))
                    .animation(.linear(duration: 0.05), value: clamped)
                    .animation(.easeInOut(duration: 0.18), value: state.isHovered)
            }
        }
        .frame(height: 2.5)
        .allowsHitTesting(false)
    }
}

private struct OverlayGlassSurfaceModifier: ViewModifier {
    let cornerRadius: CGFloat
    let isHovered: Bool
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let adaptiveBaseTint = colorScheme == .dark
            ? Color(red: 0.14, green: 0.15, blue: 0.18).opacity(isHovered ? 0.50 : 0.42)
            : Color.white.opacity(isHovered ? 0.48 : 0.38)
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            content
                .background(adaptiveBaseTint, in: shape)
                .glassEffect(.regular, in: shape)
                .overlay(
                    shape
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(isHovered ? 0.18 : 0.12),
                                    Color.clear,
                                    Color.black.opacity(0.03)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .allowsHitTesting(false)
                )
                .overlay(
                    shape
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(isHovered ? 0.62 : 0.44),
                                    Color.white.opacity(isHovered ? 0.24 : 0.14)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.9
                        )
                        .allowsHitTesting(false)
                )
        } else {
            fallbackBody(content: content, shape: shape, adaptiveBaseTint: adaptiveBaseTint)
        }
        #else
        fallbackBody(content: content, shape: shape, adaptiveBaseTint: adaptiveBaseTint)
        #endif
    }

    private func fallbackBody(content: Content, shape: RoundedRectangle, adaptiveBaseTint: Color) -> some View {
        content
            .background(adaptiveBaseTint, in: shape)
            .background(.ultraThinMaterial, in: shape)
            .overlay(
                shape
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(isHovered ? 0.55 : 0.36),
                                Color.white.opacity(isHovered ? 0.20 : 0.12)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.9
                    )
                    .allowsHitTesting(false)
            )
    }
}

private struct OverlayPrimaryButton: View {
    let icon: String
    let label: String
    let action: () -> Void

    @State private var isHovered = false
    @State private var isPressed = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4.5) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .semibold))
                Text(label)
                    .font(.system(size: 11.5, weight: .semibold))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 28)
            .foregroundStyle(.white)
            .background(
                LinearGradient(
                    colors: [
                        Color.accentColor.opacity(isHovered ? 1.0 : 0.92),
                        Color.accentColor.opacity(isHovered ? 0.88 : 0.80)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.white.opacity(isHovered ? 0.36 : 0.20), lineWidth: 0.6)
            )
            .shadow(color: Color.accentColor.opacity(isHovered ? 0.34 : 0.18), radius: isHovered ? 5 : 2, y: 1.5)
            .scaleEffect(isPressed ? 0.97 : 1.0)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.14)) {
                isHovered = hovering
            }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in isPressed = true }
                .onEnded { _ in isPressed = false }
        )
    }
}

private struct OverlayIconButton: View {
    let icon: String
    let tooltip: String
    var destructiveHover: Bool = false
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 30, height: 28)
                .foregroundStyle(isHovered && destructiveHover ? Color.red : Color.primary.opacity(isHovered ? 1.0 : 0.85))
                .background(hoverBackground, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(
                            Color.white.opacity(isHovered ? 0.28 : 0.12),
                            lineWidth: 0.6
                        )
                )
        }
        .buttonStyle(.plain)
        .help(tooltip)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.13)) {
                isHovered = hovering
            }
        }
    }

    private var hoverBackground: Color {
        if isHovered {
            return destructiveHover ? Color.red.opacity(0.16) : Color.primary.opacity(0.16)
        }
        return Color.primary.opacity(0.105)
    }
}
