import SwiftUI
import AppKit
import ClipShotCore

struct EditorView: View {
    @ObservedObject var document: EditorDocument
    @ObservedObject var uiState: EditorUIState
    let onCopy: () -> Void
    let onSave: () -> Void
    let onPin: () -> Void
    let onClose: () -> Void

    @State private var zoomLevel: CGFloat = 1.0
    @State private var zoomFitTrigger: Int = 0

    init(
        document: EditorDocument,
        uiState: EditorUIState,
        onCopy: @escaping () -> Void,
        onSave: @escaping () -> Void,
        onPin: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self.document = document
        self.uiState = uiState
        self.onCopy = onCopy
        self.onSave = onSave
        self.onPin = onPin
        self.onClose = onClose
    }

    private let toolGroups: [[AnnotationTool]] = [
        [.select],
        [.arrow, .rectangle, .ellipse, .line],
        [.pen, .highlighter, .text],
        [.redact, .step, .spotlight, .crop]
    ]

    var body: some View {
        VStack(spacing: 0) {
            primaryToolbar
                .zIndex(2)

            ZStack {
                EditorCanvasView(
                    document: document,
                    zoomLevel: $zoomLevel,
                    zoomFitTrigger: $zoomFitTrigger,
                    onCopy: onCopy,
                    onSave: onSave,
                    onClose: onClose
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .overlay(alignment: .top) {
                floatingInspectorPill
                    .padding(.top, 12)
                    .padding(.horizontal, 18)
            }
            .overlay(alignment: .bottomTrailing) {
                floatingZoomPill
                    .padding(.trailing, 18)
                    .padding(.bottom, 16)
            }
            .overlay(alignment: .center) {
                if uiState.showCopiedToast {
                    copiedHUDToast
                        .transition(.scale(scale: 0.88).combined(with: .opacity))
                        .allowsHitTesting(false)
                }
            }
            .clipped()
        }
        .ignoresSafeArea(.container, edges: .top)
        .background(Color(nsColor: .windowBackgroundColor))
        .animation(.spring(response: 0.24, dampingFraction: 0.82), value: document.activeTool)
        .animation(.spring(response: 0.24, dampingFraction: 0.84), value: document.selectedAnnotationID)
    }

    // MARK: - Unified Top Toolbar

    private var primaryToolbar: some View {
        HStack(spacing: 8) {
            // Undo / Redo subtle group
            HStack(spacing: 2) {
                EditorToolbarIconButton(
                    icon: "arrow.uturn.backward",
                    tooltip: L10n.undo,
                    disabled: !document.canUndo,
                    action: { document.undo() }
                )
                EditorToolbarIconButton(
                    icon: "arrow.uturn.forward",
                    tooltip: L10n.redo,
                    disabled: !document.canRedo,
                    action: { document.redo() }
                )
            }
            .padding(.horizontal, 3)
            .padding(.vertical, 2)
            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            toolbarDivider

            // Grouped 12 Annotation Tools
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(toolGroups.enumerated()), id: \.offset) { groupIdx, group in
                        if groupIdx > 0 {
                            RoundedRectangle(cornerRadius: 0.5)
                                .fill(Color.primary.opacity(0.13))
                                .frame(width: 1, height: 15)
                                .padding(.horizontal, 1)
                        }
                        HStack(spacing: 2) {
                            ForEach(group) { tool in
                                EditorToolButton(
                                    tool: tool,
                                    isActive: document.activeTool == tool
                                ) {
                                    document.activeTool = tool
                                    if tool == .crop && document.pendingCropRect == nil {
                                        document.pendingCropRect = document.cropRect ?? CGRect(origin: .zero, size: document.imageSize)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .layoutPriority(1)

            Spacer(minLength: 6)

            // Compact Export Controls
            HStack(spacing: 6) {
                CompactSegmentedPill(
                    options: ExportScale.allCases,
                    selection: $document.exportScale,
                    label: { $0.rawValue }
                )

                CompactSegmentedPill(
                    options: ExportFormat.allCases,
                    selection: $document.exportFormat,
                    label: { $0.displayName }
                )

                let px = document.exportPixelSize
                Text(verbatim: "\(Int(px.width))×\(Int(px.height))")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(minWidth: 64, alignment: .trailing)
            }

            toolbarDivider

            // Actions
            HStack(spacing: 4) {
                DraggableHandleRepresentable(
                    systemImageName: "arrow.up.forward.square",
                    imageProvider: {
                        guard let exported = document.exportEncodedData() else { return nil }
                        return (
                            image: NSImage.from(cgImage: exported.cgImage),
                            data: exported.data,
                            fileExtension: document.exportFormat.fileExtension
                        )
                    }
                )
                .frame(width: 28, height: 28)
                .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                )

                EditorToolbarIconButton(icon: "pin", tooltip: L10n.pin, action: onPin)
                EditorToolbarIconButton(icon: "square.and.arrow.down", tooltip: "\(L10n.save) (⌘S)", action: onSave)

                Button(action: onCopy) {
                    HStack(spacing: 5) {
                        Image(systemName: uiState.showCopiedToast ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(uiState.showCopiedToast ? L10n.copied : L10n.copy)
                            .font(.system(size: 12, weight: .semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 28)
                    .background(
                        Capsule()
                            .fill(uiState.showCopiedToast ? Color.green : Color.accentColor)
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.6)
                    )
                    .shadow(color: (uiState.showCopiedToast ? Color.green : Color.accentColor).opacity(0.28), radius: 5, x: 0, y: 2)
                }
                .buttonStyle(.plain)
                .help("\(L10n.copy) (⌘C / ⌘↵)")
            }
        }
        .padding(.leading, uiState.trafficLightLeadingInset)
        .padding(.trailing, 12)
        .frame(height: uiState.toolbarHeight)
        .background {
            ZStack {
                Rectangle()
                    .fill(.bar)
                Rectangle()
                    .fill(Color.primary.opacity(0.015))
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.primary.opacity(0.09))
                .frame(height: 0.75)
        }
    }

    private var toolbarDivider: some View {
        RoundedRectangle(cornerRadius: 0.5)
            .fill(Color.primary.opacity(0.12))
            .frame(width: 1, height: 18)
    }

    // MARK: - Floating Glass Contextual Inspector Pill

    private var floatingInspectorPill: some View {
        HStack(spacing: 11) {
            if document.activeTool == .crop {
                cropInspectorContent
            } else {
                // Smooth hover-scaling color swatches
                HStack(spacing: 7) {
                    ForEach(AnnotationColor.palette.indices, id: \.self) { idx in
                        let swatch = AnnotationColor.palette[idx]
                        ColorSwatchButton(
                            swatch: swatch,
                            isSelected: swatch == document.activeColor
                        ) {
                            document.updateSelectedColor(swatch)
                        }
                    }
                }

                inspectorDivider

                toolSpecificControls

                if document.selectedAnnotationID != nil {
                    inspectorDivider

                    EditorPillIconButton(
                        icon: "trash",
                        tooltip: L10n.deleteSelected,
                        tint: .red,
                        action: { document.deleteSelected() }
                    )
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .frame(minHeight: 40)
        .tahoeGlassCapsule()
    }

    @ViewBuilder
    private var cropInspectorContent: some View {
        HStack(spacing: 10) {
            Label(L10n.toolCrop, systemImage: "crop")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.primary)

            if let rect = document.pendingCropRect ?? document.cropRect {
                let w = max(0, Int(round(rect.width)))
                let h = max(0, Int(round(rect.height)))
                Text(verbatim: "\(w)×\(h)")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.primary.opacity(0.06), in: Capsule())
            }

            inspectorDivider

            Button {
                if let pending = document.pendingCropRect {
                    document.applyCrop(pending)
                } else if let existing = document.cropRect {
                    document.applyCrop(existing)
                }
            } label: {
                Text(L10n.applyCrop)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 24)
                    .background(Color.accentColor, in: Capsule())
            }
            .buttonStyle(.plain)

            if document.cropRect != nil {
                InspectorPillTextButton(title: L10n.resetCrop) {
                    document.resetCrop()
                }
            }

            InspectorPillTextButton(title: L10n.cancel) {
                document.pendingCropRect = nil
                document.activeTool = .select
            }
        }
    }

    @ViewBuilder
    private var toolSpecificControls: some View {
        let effectiveTool = activeToolOrSelectedKind()

        switch effectiveTool {
        case .redact:
            CompactSegmentedPill(
                options: RedactionStyle.allCases,
                selection: Binding(
                    get: { document.redactionStyle },
                    set: { document.updateSelectedRedactionStyle($0) }
                ),
                label: { $0.displayName },
                icon: { $0.systemImage }
            )

            if document.redactionStyle != .solid {
                inspectorDivider
                HStack(spacing: 6) {
                    Text(L10n.intensity)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    Slider(value: Binding(
                        get: { Double(document.redactionIntensity) },
                        set: { document.updateSelectedRedactionIntensity(CGFloat($0)) }
                    ), in: 0.1...1.0)
                    .controlSize(.small)
                    .frame(width: 84)
                    Text(verbatim: "\(Int(round(document.redactionIntensity * 100)))%")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(width: 32, alignment: .trailing)
                }
            }

        case .rectangle, .ellipse:
            strokeBarPicker
            inspectorDivider
            InspectorPillToggle(
                title: L10n.fill,
                icon: effectiveTool == .ellipse ? "circle.fill" : "square.fill",
                isOn: Binding(
                    get: { document.shapeFilled },
                    set: { document.updateSelectedFilled($0) }
                )
            )

        case .text:
            HStack(spacing: 6) {
                Image(systemName: "textformat.size")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Slider(value: Binding(
                    get: { Double(document.textFontSize) },
                    set: { document.updateSelectedTextFontSize(CGFloat($0)) }
                ), in: 14...64)
                .controlSize(.small)
                .frame(width: 88)
                Text(verbatim: "\(Int(round(document.textFontSize)))")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, alignment: .trailing)
            }
            inspectorDivider
            InspectorPillToggle(
                title: L10n.background,
                icon: "text.bubble.fill",
                isOn: Binding(
                    get: { document.textHasBackground },
                    set: { document.updateSelectedTextBackground($0) }
                )
            )

        case .step:
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Text(L10n.nextStepPrefix)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text(verbatim: "#\(document.nextStepNumber)")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Color(
                                red: document.activeColor.red,
                                green: document.activeColor.green,
                                blue: document.activeColor.blue
                            ),
                            in: Capsule()
                        )
                }
                InspectorPillTextButton(title: L10n.resetStepCounter) {
                    document.resetStepCounter()
                }
            }

        case .spotlight:
            HStack(spacing: 6) {
                Text(L10n.dimOpacity)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Slider(value: Binding(
                    get: { Double(document.spotlightDimOpacity) },
                    set: { document.updateSelectedSpotlightOpacity(CGFloat($0)) }
                ), in: 0.25...0.85)
                .controlSize(.small)
                .frame(width: 92)
                Text(verbatim: "\(Int(round(document.spotlightDimOpacity * 100)))%")
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(width: 32, alignment: .trailing)
            }

        case .arrow, .line, .pen, .highlighter, .select, .crop:
            strokeBarPicker
        }
    }

    private var strokeBarPicker: some View {
        let widths: [(value: CGFloat, visualHeight: CGFloat)] = [
            (3, 2.0),
            (5, 3.6),
            (8, 5.5),
            (12, 8.0)
        ]
        return HStack(spacing: 3) {
            ForEach(widths, id: \.value) { option in
                StrokeBarButton(
                    visualHeight: option.visualHeight,
                    isSelected: abs(document.strokeWidth - option.value) < 0.5,
                    tooltip: "\(L10n.strokeWidth): \(Int(option.value))px"
                ) {
                    document.updateSelectedStrokeWidth(option.value)
                }
            }
        }
    }

    private var inspectorDivider: some View {
        RoundedRectangle(cornerRadius: 0.5)
            .fill(Color.primary.opacity(0.14))
            .frame(width: 1, height: 18)
    }

    // MARK: - Floating Bottom-Right Glass Zoom Pill

    private var floatingZoomPill: some View {
        HStack(spacing: 3) {
            EditorPillIconButton(
                icon: "minus",
                tooltip: "\(L10n.zoomOut) (⌘-)",
                action: { zoomLevel = max(0.25, zoomLevel / 1.2) }
            )

            Button {
                zoomLevel = 1.0
            } label: {
                Text(verbatim: "\(Int(round(zoomLevel * 100)))%")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.primary)
                    .frame(width: 44, height: 24)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .help(L10n.text("Actual Size (⌘1)", "实际大小 (⌘1)"))

            EditorPillIconButton(
                icon: "plus",
                tooltip: "\(L10n.zoomIn) (⌘+)",
                action: { zoomLevel = min(4.0, zoomLevel * 1.2) }
            )

            RoundedRectangle(cornerRadius: 0.5)
                .fill(Color.primary.opacity(0.14))
                .frame(width: 1, height: 14)
                .padding(.horizontal, 2)

            InspectorPillTextButton(
                title: L10n.zoomFit,
                tooltip: "\(L10n.zoomFit) (⌘0)"
            ) {
                zoomFitTrigger += 1
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .tahoeGlassCapsule()
    }

    // MARK: - Copied HUD Toast

    private var copiedHUDToast: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.green)
            Text(L10n.copied)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .tahoeGlassCapsule()
    }

    private func activeToolOrSelectedKind() -> AnnotationTool {
        if let selected = document.selectedAnnotation {
            switch selected.kind {
            case .redaction: return .redact
            case .rectangle: return .rectangle
            case .ellipse: return .ellipse
            case .text: return .text
            case .step: return .step
            case .spotlight: return .spotlight
            case .arrow: return .arrow
            case .line: return .line
            case .pen: return .pen
            case .highlighter: return .highlighter
            }
        }
        return document.activeTool
    }
}

// MARK: - Glass & Micro-Controls

private struct TahoeGlassCapsuleModifier: ViewModifier {
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            content
                .glassEffect(.regular, in: Capsule())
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
                                Color.white.opacity(0.14),
                                Color.black.opacity(0.08)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.75
                    )
            )
            .shadow(color: Color.black.opacity(0.16), radius: 14, x: 0, y: 6)
            .shadow(color: Color.black.opacity(0.06), radius: 2, x: 0, y: 1)
    }
}

private extension View {
    func tahoeGlassCapsule() -> some View {
        modifier(TahoeGlassCapsuleModifier())
    }
}

private struct EditorToolButton: View {
    let tool: AnnotationTool
    let isActive: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: tool.systemImage)
                .font(.system(size: 13, weight: isActive ? .semibold : .regular))
                .frame(width: 28, height: 28)
                .foregroundStyle(isActive ? Color.white : Color.primary.opacity(isHovered ? 1.0 : 0.85))
                .background {
                    if isActive {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.accentColor)
                            .shadow(color: Color.accentColor.opacity(0.32), radius: 4, x: 0, y: 1)
                    } else if isHovered {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.primary.opacity(0.085))
                    }
                }
                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(tool.tooltip)
    }
}

private struct EditorToolbarIconButton: View {
    let icon: String
    let tooltip: String
    var disabled: Bool = false
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12.5, weight: .medium))
                .frame(width: 28, height: 26)
                .foregroundStyle(Color.primary.opacity(disabled ? 0.35 : (isHovered ? 1.0 : 0.82)))
                .background(
                    (isHovered && !disabled) ? Color.primary.opacity(0.08) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .onHover { isHovered = $0 }
        .help(tooltip)
    }
}

private struct EditorPillIconButton: View {
    let icon: String
    let tooltip: String
    var tint: Color = .primary
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11.5, weight: .semibold))
                .frame(width: 24, height: 24)
                .foregroundStyle(tint.opacity(isHovered ? 1.0 : 0.82))
                .background(
                    isHovered ? (tint == .red ? Color.red.opacity(0.14) : Color.primary.opacity(0.1)) : Color.clear,
                    in: Circle()
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(tooltip)
    }
}

private struct InspectorPillTextButton: View {
    let title: String
    var tooltip: String? = nil
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.primary.opacity(isHovered ? 1.0 : 0.82))
                .padding(.horizontal, 9)
                .frame(height: 24)
                .background(
                    isHovered ? Color.primary.opacity(0.11) : Color.primary.opacity(0.055),
                    in: Capsule()
                )
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(tooltip ?? title)
    }
}

private struct InspectorPillToggle: View {
    let title: String
    let icon: String
    @Binding var isOn: Bool
    @State private var isHovered = false

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(isOn ? Color.white : Color.primary.opacity(isHovered ? 1.0 : 0.78))
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background(
                isOn ? Color.accentColor : (isHovered ? Color.primary.opacity(0.1) : Color.primary.opacity(0.055)),
                in: Capsule()
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct ColorSwatchButton: View {
    let swatch: AnnotationColor
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(Color(red: swatch.red, green: swatch.green, blue: swatch.blue))
                .frame(width: 16, height: 16)
                .overlay(
                    Circle()
                        .strokeBorder(
                            swatch.luminance > 0.82 ? Color.primary.opacity(0.28) : Color.white.opacity(0.2),
                            lineWidth: 0.75
                        )
                )
                .overlay(
                    Circle()
                        .strokeBorder(Color.accentColor, lineWidth: isSelected ? 2 : 0)
                        .padding(-3)
                )
                .scaleEffect(isHovered ? 1.2 : (isSelected ? 1.06 : 1.0))
                .animation(.spring(response: 0.2, dampingFraction: 0.65), value: isHovered)
                .animation(.spring(response: 0.2, dampingFraction: 0.72), value: isSelected)
        }
        .buttonStyle(.plain)
        .frame(width: 20, height: 20)
        .onHover { isHovered = $0 }
    }
}

private struct StrokeBarButton: View {
    let visualHeight: CGFloat
    let isSelected: Bool
    let tooltip: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Capsule()
                .fill(isSelected ? Color.accentColor : Color.primary.opacity(isHovered ? 0.85 : 0.58))
                .frame(width: 16, height: visualHeight)
                .frame(width: 26, height: 24)
                .background(
                    isSelected
                        ? Color.accentColor.opacity(0.15)
                        : (isHovered ? Color.primary.opacity(0.08) : Color.clear),
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(tooltip)
    }
}

private struct CompactSegmentedPill<Option: Hashable & Identifiable>: View {
    let options: [Option]
    @Binding var selection: Option
    let label: (Option) -> String
    var icon: ((Option) -> String)? = nil

    var body: some View {
        HStack(spacing: 1) {
            ForEach(options) { option in
                CompactSegmentedOption(
                    title: label(option),
                    icon: icon?(option),
                    isSelected: selection == option
                ) {
                    withAnimation(.spring(response: 0.2, dampingFraction: 0.8)) {
                        selection = option
                    }
                }
            }
        }
        .padding(2)
        .background(Color.primary.opacity(0.065), in: Capsule())
    }
}

private struct CompactSegmentedOption: View {
    let title: String
    let icon: String?
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 3.5) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 10, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(isSelected ? Color.primary : Color.secondary.opacity(isHovered ? 1.0 : 0.9))
            .padding(.horizontal, 8)
            .frame(height: 20)
            .background {
                if isSelected {
                    Capsule()
                        .fill(Color(nsColor: .controlBackgroundColor))
                        .shadow(color: Color.black.opacity(0.12), radius: 2, x: 0, y: 1)
                } else if isHovered {
                    Capsule()
                        .fill(Color.primary.opacity(0.06))
                }
            }
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}
