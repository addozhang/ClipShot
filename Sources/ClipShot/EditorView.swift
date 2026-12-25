import SwiftUI
import AppKit
import ClipShotCore

struct EditorView: View {
    @ObservedObject var document: EditorDocument
    let onCopy: () -> Void
    let onSave: () -> Void
    let onPin: () -> Void
    let onClose: () -> Void

    @State private var zoomLevel: CGFloat = 1.0

    var body: some View {
        VStack(spacing: 0) {
            primaryToolbar
            Divider()
            contextualToolbar
            Divider()
            EditorCanvasView(
                document: document,
                zoomLevel: $zoomLevel,
                onCopy: onCopy,
                onSave: onSave,
                onClose: onClose
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Top Toolbar

    private var primaryToolbar: some View {
        HStack(spacing: 8) {
            // Undo / Redo
            HStack(spacing: 2) {
                toolbarIconButton(icon: "arrow.uturn.backward", tooltip: L10n.undo, disabled: !document.canUndo) {
                    document.undo()
                }
                toolbarIconButton(icon: "arrow.uturn.forward", tooltip: L10n.redo, disabled: !document.canRedo) {
                    document.redo()
                }
            }

            Divider().frame(height: 20)

            // 12 Annotation Tools
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) {
                    ForEach(AnnotationTool.allCases) { tool in
                        toolButton(tool)
                    }
                }
            }

            Spacer(minLength: 8)

            // Zoom control
            HStack(spacing: 2) {
                toolbarIconButton(icon: "minus.magnifyingglass", tooltip: L10n.zoomOut) {
                    zoomLevel = max(0.25, zoomLevel / 1.2)
                }
                Text("\(Int(round(zoomLevel * 100)))%")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(width: 40)
                toolbarIconButton(icon: "plus.magnifyingglass", tooltip: L10n.zoomIn) {
                    zoomLevel = min(4.0, zoomLevel * 1.2)
                }
            }

            Divider().frame(height: 20)

            // Retina Export Scale & Format + Live Dimensions
            Picker("", selection: $document.exportScale) {
                ForEach(ExportScale.allCases) { scale in
                    Text(scale.rawValue).tag(scale)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 72)

            Picker("", selection: $document.exportFormat) {
                ForEach(ExportFormat.allCases) { format in
                    Text(format.displayName).tag(format)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 82)

            let px = document.exportPixelSize
            Text(verbatim: "\(Int(px.width))×\(Int(px.height))")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(minWidth: 70, alignment: .trailing)

            Divider().frame(height: 20)

            // Drag Edited Image Handle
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
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6, style: .continuous))

            toolbarIconButton(icon: "pin", tooltip: L10n.pin, action: onPin)
            toolbarIconButton(icon: "square.and.arrow.down", tooltip: "\(L10n.save) (⌘S)", action: onSave)

            Button(action: onCopy) {
                HStack(spacing: 4) {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 12, weight: .semibold))
                    Text(L10n.copy)
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .frame(height: 28)
                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(.plain)
            .help("\(L10n.copy) (⌘C / ⌘↵)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.bar)
    }

    // MARK: - Secondary Contextual Bar

    private var contextualToolbar: some View {
        HStack(spacing: 12) {
            if document.activeTool == .crop {
                Text(L10n.toolCrop)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)

                Button(L10n.applyCrop) {
                    if let pending = document.pendingCropRect {
                        document.applyCrop(pending)
                    } else if let existing = document.cropRect {
                        document.applyCrop(existing)
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                if document.cropRect != nil {
                    Button(L10n.resetCrop) {
                        document.resetCrop()
                    }
                    .controlSize(.small)
                }

                Button(L10n.cancel) {
                    document.pendingCropRect = nil
                    document.activeTool = .select
                }
                .controlSize(.small)

                Spacer()
            } else {
                // Color palette
                HStack(spacing: 6) {
                    ForEach(AnnotationColor.palette.indices, id: \.self) { idx in
                        let swatch = AnnotationColor.palette[idx]
                        let isSelected = swatch == document.activeColor
                        Button {
                            document.updateSelectedColor(swatch)
                        } label: {
                            Circle()
                                .fill(Color(red: swatch.red, green: swatch.green, blue: swatch.blue))
                                .frame(width: 18, height: 18)
                                .overlay(
                                    Circle()
                                        .strokeBorder(swatch.luminance > 0.85 ? Color.secondary.opacity(0.6) : Color.clear, lineWidth: 1)
                                )
                                .overlay(
                                    Circle()
                                        .strokeBorder(Color.accentColor, lineWidth: isSelected ? 2 : 0)
                                        .padding(-2.5)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }

                Divider().frame(height: 18)

                toolSpecificControls

                Spacer()

                if document.selectedAnnotationID != nil {
                    Button(role: .destructive) {
                        document.deleteSelected()
                    } label: {
                        Label(L10n.deleteSelected, systemImage: "trash")
                            .font(.system(size: 11))
                    }
                    .controlSize(.small)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .frame(height: 36)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.6))
    }

    @ViewBuilder
    private var toolSpecificControls: some View {
        let effectiveTool = activeToolOrSelectedKind()

        switch effectiveTool {
        case .redact:
            Picker("", selection: Binding(
                get: { document.redactionStyle },
                set: { document.updateSelectedRedactionStyle($0) }
            )) {
                ForEach(RedactionStyle.allCases) { style in
                    Text(style.displayName).tag(style)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 220)

            if document.redactionStyle != .solid {
                HStack(spacing: 6) {
                    Text(L10n.intensity)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Slider(value: Binding(
                        get: { Double(document.redactionIntensity) },
                        set: { document.updateSelectedRedactionIntensity(CGFloat($0)) }
                    ), in: 0.1...1.0)
                    .frame(width: 90)
                }
            }

        case .rectangle, .ellipse:
            strokePicker
            Toggle(L10n.fill, isOn: Binding(
                get: { document.shapeFilled },
                set: { document.updateSelectedFilled($0) }
            ))
            .toggleStyle(.checkbox)
            .font(.system(size: 11))

        case .text:
            HStack(spacing: 6) {
                Text(L10n.fontSize)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Slider(value: Binding(
                    get: { Double(document.textFontSize) },
                    set: { document.updateSelectedTextFontSize(CGFloat($0)) }
                ), in: 14...64)
                .frame(width: 90)
                Text("\(Int(document.textFontSize))")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            Toggle(L10n.background, isOn: Binding(
                get: { document.textHasBackground },
                set: { document.updateSelectedTextBackground($0) }
            ))
            .toggleStyle(.checkbox)
            .font(.system(size: 11))

        case .step:
            HStack(spacing: 8) {
                Text("\(L10n.nextStepPrefix): \(document.nextStepNumber)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.secondary)
                Button(L10n.resetStepCounter) {
                    document.resetStepCounter()
                }
                .controlSize(.small)
            }

        case .spotlight:
            HStack(spacing: 6) {
                Text(L10n.dimOpacity)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Slider(value: Binding(
                    get: { Double(document.spotlightDimOpacity) },
                    set: { document.updateSelectedSpotlightOpacity(CGFloat($0)) }
                ), in: 0.25...0.85)
                .frame(width: 100)
            }

        case .arrow, .line, .pen, .highlighter, .select, .crop:
            strokePicker
        }
    }

    private var strokePicker: some View {
        HStack(spacing: 6) {
            Text(L10n.strokeWidth)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            ForEach([CGFloat(3), CGFloat(5), CGFloat(8), CGFloat(12)], id: \.self) { width in
                Button {
                    document.updateSelectedStrokeWidth(width)
                } label: {
                    Circle()
                        .fill(abs(document.strokeWidth - width) < 0.5 ? Color.accentColor : Color.secondary.opacity(0.6))
                        .frame(width: max(5, width * 0.9), height: max(5, width * 0.9))
                        .frame(width: 18, height: 18)
                        .background(
                            abs(document.strokeWidth - width) < 0.5 ? Color.accentColor.opacity(0.14) : Color.clear,
                            in: Circle()
                        )
                }
                .buttonStyle(.plain)
            }
        }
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

    private func toolButton(_ tool: AnnotationTool) -> some View {
        let isActive = document.activeTool == tool
        return Button {
            document.activeTool = tool
            if tool == .crop && document.pendingCropRect == nil {
                document.pendingCropRect = document.cropRect ?? CGRect(origin: .zero, size: document.imageSize)
            }
        } label: {
            Image(systemName: tool.systemImage)
                .font(.system(size: 13, weight: isActive ? .semibold : .regular))
                .frame(width: 28, height: 28)
                .foregroundStyle(isActive ? Color.white : Color.primary)
                .background(
                    isActive ? Color.accentColor : Color.clear,
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
        }
        .buttonStyle(.plain)
        .help(tool.tooltip)
    }

    private func toolbarIconButton(icon: String, tooltip: String, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .frame(width: 28, height: 28)
                .contentShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.38 : 1.0)
        .help(tooltip)
    }
}
