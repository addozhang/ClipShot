import XCTest
import CoreGraphics
import ImageIO
@testable import ClipShotCore

final class VisualRenderE2ETests: XCTestCase {
    func testFullToolsetRenderOnMockUI() throws {
        let baseData: Data
        if let inputPath = ProcessInfo.processInfo.environment["CLIPSHOT_E2E_INPUT"],
           FileManager.default.fileExists(atPath: inputPath) {
            baseData = try Data(contentsOf: URL(fileURLWithPath: inputPath))
        } else {
            // Fallback synthetic canvas so `swift test` always passes in isolation.
            let cs = CGColorSpace(name: CGColorSpace.sRGB)!
            let ctx = CGContext(data: nil, width: 1440, height: 900, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.setFillColor(red: 0.96, green: 0.97, blue: 0.99, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: 1440, height: 900))
            baseData = AnnotationRenderer.encode(cgImage: ctx.makeImage()!, format: .png, jpegQuality: 1, exportScale: .twoX)!
        }

        let baseImage = try XCTUnwrap(CaptureItem.decodeCGImage(from: baseData))

        // Canonical top-left-origin coordinates for 1440x900 Acme Cloud showcase canvas:
        // Left card: x=60..692, y=132..488
        //   Owner value:          x=256..495, y=240..280
        //   Production Key value: x=256..552, y=306..346
        //   Webhook Secret value: x=256..532, y=372..412
        // Right card: x=748..1380, y=132..488
        //   Checklist row 3:      x=816..1260, y=344..376
        //   Publish Release btn:  x=782..1006, y=408..460
        // Bottom card: x=60..1380, y=540..840
        //   Tile 2 (P95 Latency): x=522..918, y=642..798
        let annotations: [AnnotationItem] = [
            // 1. Subtle Spotlight framing active content cards (no double-darkening via evenOdd)
            AnnotationItem(kind: .spotlight(rect: CGRect(x: 60, y: 132, width: 632, height: 356), cornerRadius: 18, dimOpacity: 0.24), color: .white, strokeWidth: 1),
            AnnotationItem(kind: .spotlight(rect: CGRect(x: 760, y: 326, width: 608, height: 150), cornerRadius: 14, dimOpacity: 0.24), color: .white, strokeWidth: 1),
            AnnotationItem(kind: .spotlight(rect: CGRect(x: 60, y: 540, width: 1320, height: 300), cornerRadius: 18, dimOpacity: 0.24), color: .white, strokeWidth: 1),

            // 2. Redactions (Pixelate, Gaussian Blur, Solid)
            AnnotationItem(kind: .redaction(rect: CGRect(x: 256, y: 242, width: 250, height: 38), style: .pixelate, intensity: 0.45), color: .black, strokeWidth: 1),
            AnnotationItem(kind: .redaction(rect: CGRect(x: 256, y: 308, width: 310, height: 38), style: .blur, intensity: 0.48), color: .black, strokeWidth: 1),
            AnnotationItem(kind: .redaction(rect: CGRect(x: 256, y: 374, width: 290, height: 38), style: .solid, intensity: 1.0), color: .black, strokeWidth: 1),

            // 3. Highlighter over checklist row 3
            AnnotationItem(kind: .highlighter(points: [CGPoint(x: 822, y: 359), CGPoint(x: 1218, y: 359)]), color: .yellow, strokeWidth: 6),

            // 4. Clean blue focus rectangle around P95 Latency tile + crisp green status pill
            AnnotationItem(kind: .rectangle(rect: CGRect(x: 522, y: 642, width: 396, height: 156), cornerRadius: 14, filled: false), color: .blue, strokeWidth: 5),
            AnnotationItem(kind: .text(origin: CGPoint(x: 1216, y: 668), content: "Healthy ✓", fontSize: 18, hasBackground: true), color: .green, strokeWidth: 2),

            // 5. Crisp red arrow from open bottom gap pointing to Publish Release + neat pill label
            AnnotationItem(kind: .arrow(start: CGPoint(x: 1098, y: 514), end: CGPoint(x: 985, y: 462)), color: .red, strokeWidth: 5),
            AnnotationItem(kind: .text(origin: CGPoint(x: 1110, y: 495), content: "Ship v2.4", fontSize: 20, hasBackground: true), color: .red, strokeWidth: 2),

            // 6. Step counter badges (1, 2, 3)
            AnnotationItem(kind: .step(center: CGPoint(x: 78, y: 327), number: 1, radius: 18), color: .red, strokeWidth: 4),
            AnnotationItem(kind: .step(center: CGPoint(x: 794, y: 359), number: 2, radius: 18), color: .blue, strokeWidth: 4),
            AnnotationItem(kind: .step(center: CGPoint(x: 782, y: 412), number: 3, radius: 18), color: .orange, strokeWidth: 4)
        ]

        let rendered2x = try XCTUnwrap(AnnotationRenderer.render(image: baseImage, annotations: annotations, cropRect: nil, exportScale: .twoX))
        let png2x = try XCTUnwrap(AnnotationRenderer.encode(cgImage: rendered2x, format: .png, jpegQuality: 0.9, exportScale: .twoX))
        XCTAssertEqual(rendered2x.width, 1440)
        XCTAssertEqual(rendered2x.height, 900)

        let rendered1x = try XCTUnwrap(AnnotationRenderer.render(image: baseImage, annotations: annotations, cropRect: CGRect(x: 60, y: 132, width: 1320, height: 708), exportScale: .oneX))
        let jpg1x = try XCTUnwrap(AnnotationRenderer.encode(cgImage: rendered1x, format: .jpeg, jpegQuality: 0.88, exportScale: .oneX))
        XCTAssertEqual(rendered1x.width, 660)
        XCTAssertEqual(rendered1x.height, 354)

        if let outDir = ProcessInfo.processInfo.environment["CLIPSHOT_E2E_OUT"] {
            let dirURL = URL(fileURLWithPath: outDir, isDirectory: true)
            try png2x.write(to: dirURL.appendingPathComponent("e2e_all_tools_2x.png"))
            try jpg1x.write(to: dirURL.appendingPathComponent("e2e_all_tools_1x_crop.jpg"))
        }
    }
}
