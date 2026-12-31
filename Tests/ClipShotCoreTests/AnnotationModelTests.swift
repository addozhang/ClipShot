import XCTest
import CoreGraphics
@testable import ClipShotCore

final class AnnotationModelTests: XCTestCase {
    func testToolShortcutLookup() {
        XCTAssertEqual(AnnotationTool.fromShortcut("v"), .select)
        XCTAssertEqual(AnnotationTool.fromShortcut("A"), .arrow)
        XCTAssertEqual(AnnotationTool.fromShortcut("r"), .rectangle)
        XCTAssertEqual(AnnotationTool.fromShortcut("o"), .ellipse)
        XCTAssertEqual(AnnotationTool.fromShortcut("l"), .line)
        XCTAssertEqual(AnnotationTool.fromShortcut("p"), .pen)
        XCTAssertEqual(AnnotationTool.fromShortcut("h"), .highlighter)
        XCTAssertEqual(AnnotationTool.fromShortcut("t"), .text)
        XCTAssertEqual(AnnotationTool.fromShortcut("b"), .redact)
        XCTAssertEqual(AnnotationTool.fromShortcut("n"), .step)
        XCTAssertEqual(AnnotationTool.fromShortcut("s"), .spotlight)
        XCTAssertEqual(AnnotationTool.fromShortcut("c"), .crop)
        XCTAssertNil(AnnotationTool.fromShortcut("z"))
    }

    func testArrowHitTestAndTranslation() {
        let arrow = AnnotationItem(
            kind: .arrow(start: CGPoint(x: 10, y: 10), end: CGPoint(x: 110, y: 10)),
            color: .red,
            strokeWidth: 4
        )
        XCTAssertTrue(arrow.hitTest(point: CGPoint(x: 60, y: 13)))
        XCTAssertFalse(arrow.hitTest(point: CGPoint(x: 60, y: 50)))

        let moved = arrow.translated(by: CGSize(width: 20, height: 30))
        if case let .arrow(start, end) = moved.kind {
            XCTAssertEqual(start, CGPoint(x: 30, y: 40))
            XCTAssertEqual(end, CGPoint(x: 130, y: 40))
        } else {
            XCTFail("Expected arrow")
        }
    }

    func testHollowRectangleHitTest() {
        let rect = AnnotationItem(
            kind: .rectangle(rect: CGRect(x: 100, y: 100, width: 100, height: 100), cornerRadius: 4, filled: false),
            color: .blue,
            strokeWidth: 4
        )
        // Edge should hit
        XCTAssertTrue(rect.hitTest(point: CGPoint(x: 100, y: 150)))
        // Center of hollow rectangle should not hit
        XCTAssertFalse(rect.hitTest(point: CGPoint(x: 150, y: 150)))
    }

    func testRectResizeNormalizesInvertedDrag() {
        let original = CGRect(x: 50, y: 50, width: 100, height: 100)
        let resized = AnnotationItem.resizeRect(original, handle: .bottomRight, to: CGPoint(x: 20, y: 10))
        XCTAssertEqual(resized, CGRect(x: 20, y: 10, width: 30, height: 40))
    }

    @MainActor
    func testEditorDocumentUndoRedoAndStepCounter() {
        let image = makeSolidImage(width: 200, height: 200, color: (1, 1, 1, 1))
        let doc = EditorDocument(originalImage: image)

        XCTAssertFalse(doc.canUndo)
        XCTAssertEqual(doc.nextStepNumber, 1)

        let step1 = AnnotationItem(kind: .step(center: CGPoint(x: 40, y: 40), number: doc.nextStepNumber, radius: 18), color: .red, strokeWidth: 4)
        doc.addAnnotation(step1)
        XCTAssertEqual(doc.annotations.count, 1)
        XCTAssertEqual(doc.nextStepNumber, 2)
        XCTAssertTrue(doc.canUndo)

        doc.applyCrop(CGRect(x: 10, y: 10, width: 100, height: 80))
        XCTAssertEqual(doc.cropRect, CGRect(x: 10, y: 10, width: 100, height: 80))
        XCTAssertEqual(doc.exportPixelSize, CGSize(width: 100, height: 80))

        doc.exportScale = .oneX
        XCTAssertEqual(doc.exportPixelSize, CGSize(width: 50, height: 40))

        doc.undo()
        XCTAssertNil(doc.cropRect)
        XCTAssertTrue(doc.canRedo)

        doc.undo()
        XCTAssertEqual(doc.annotations.count, 0)
        XCTAssertEqual(doc.nextStepNumber, 1)

        doc.redo()
        XCTAssertEqual(doc.annotations.count, 1)
        XCTAssertEqual(doc.nextStepNumber, 2)
    }

    func testLocalizationSwitching() {
        defer { L10n.setLanguageOverride(nil) }
        L10n.setLanguageOverride(.en)
        XCTAssertEqual(L10n.copy, "Copy")
        L10n.setLanguageOverride(.zhHans)
        XCTAssertEqual(L10n.copy, "复制")
    }

    @MainActor
    func testEditorOptionsPersistAcrossRestart() {
        let suiteName = "app.solocraft.clipshot.tests.editor-persistence.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let image = makeSolidImage(width: 400, height: 300, color: (1, 1, 1, 1))
        let settings1 = AppSettings(defaults: defaults)
        let doc1 = EditorDocument(originalImage: image, settings: settings1)

        doc1.activeTool = .redact
        doc1.activeColor = .blue
        doc1.strokeWidth = 8
        doc1.redactionStyle = .blur
        doc1.redactionIntensity = 0.8
        doc1.shapeFilled = true
        doc1.textFontSize = 36
        doc1.textHasBackground = false
        doc1.spotlightDimOpacity = 0.75
        doc1.exportScale = .oneX
        doc1.exportFormat = .jpeg

        // Switching to temporary crop tool must not overwrite persisted last tool.
        doc1.activeTool = .crop
        XCTAssertEqual(settings1.lastActiveTool, .redact)

        // Syncing inspector from a selected annotation must not overwrite persisted defaults.
        let otherItem = AnnotationItem(
            kind: .arrow(start: CGPoint(x: 10, y: 10), end: CGPoint(x: 50, y: 50)),
            color: .green,
            strokeWidth: 3
        )
        doc1.syncInspectorFromSelection(otherItem)
        XCTAssertEqual(settings1.lastActiveColor, .blue)
        XCTAssertEqual(settings1.lastStrokeWidth, 8)

        // Simulate full app restart with brand-new AppSettings + EditorDocument instances.
        let settings2 = AppSettings(defaults: defaults)
        let doc2 = EditorDocument(originalImage: image, settings: settings2)

        XCTAssertEqual(doc2.activeTool, .redact)
        XCTAssertEqual(doc2.activeColor, .blue)
        XCTAssertEqual(doc2.strokeWidth, 8)
        XCTAssertEqual(doc2.redactionStyle, .blur)
        XCTAssertEqual(doc2.redactionIntensity, 0.8, accuracy: 0.001)
        XCTAssertTrue(doc2.shapeFilled)
        XCTAssertEqual(doc2.textFontSize, 36)
        XCTAssertFalse(doc2.textHasBackground)
        XCTAssertEqual(doc2.spotlightDimOpacity, 0.75, accuracy: 0.001)
        XCTAssertEqual(doc2.exportScale, .oneX)
        XCTAssertEqual(doc2.exportFormat, .jpeg)
    }

    @MainActor
    func testResetEditorDefaults() {
        let suiteName = "app.solocraft.clipshot.tests.reset-defaults.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = AppSettings(defaults: defaults)
        settings.lastActiveTool = .spotlight
        settings.lastActiveColor = .purple
        settings.lastStrokeWidth = 12
        settings.lastRedactionStyle = .solid
        settings.lastRedactionIntensity = 0.9
        settings.lastShapeFilled = true
        settings.lastTextFontSize = 48
        settings.lastTextHasBackground = false
        settings.lastSpotlightDimOpacity = 0.8
        settings.defaultExportScale = .oneX
        settings.defaultExportFormat = .jpeg

        settings.resetEditorDefaults()

        XCTAssertEqual(settings.lastActiveTool, .arrow)
        XCTAssertEqual(settings.lastActiveColor, .red)
        XCTAssertEqual(settings.lastStrokeWidth, 5.0)
        XCTAssertEqual(settings.lastRedactionStyle, .pixelate)
        XCTAssertEqual(settings.lastRedactionIntensity, 0.55, accuracy: 0.001)
        XCTAssertFalse(settings.lastShapeFilled)
        XCTAssertEqual(settings.lastTextFontSize, 28.0)
        XCTAssertTrue(settings.lastTextHasBackground)
        XCTAssertEqual(settings.lastSpotlightDimOpacity, 0.6, accuracy: 0.001)
        XCTAssertEqual(settings.defaultExportScale, .twoX)
        XCTAssertEqual(settings.defaultExportFormat, .png)
    }
}

private func makeSolidImage(width: Int, height: Int, color: (CGFloat, CGFloat, CGFloat, CGFloat)) -> CGImage {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(red: color.0, green: color.1, blue: color.2, alpha: color.3)
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return ctx.makeImage()!
}
