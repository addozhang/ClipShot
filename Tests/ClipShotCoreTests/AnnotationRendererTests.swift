import XCTest
import CoreGraphics
import ImageIO
@testable import ClipShotCore

final class AnnotationRendererTests: XCTestCase {
    private func makeTestImage(width: Int = 100, height: Int = 100) -> CGImage {
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        // Top half: checkerboard red & white so pixelate/blur measurably modifies it.
        for y in 0..<(height / 2) {
            for x in 0..<width {
                let isRed = ((x / 2) + (y / 2)) % 2 == 0
                if isRed {
                    ctx.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
                } else {
                    ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
                }
                // CGContext default origin is bottom-left; draw top half at high y.
                ctx.fill(CGRect(x: x, y: height - 1 - y, width: 1, height: 1))
            }
        }
        // Bottom half: solid blue
        ctx.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height / 2))
        return ctx.makeImage()!
    }

    private func pixelRGBA(in image: CGImage, topLeftX x: Int, topLeftY y: Int) -> (UInt8, UInt8, UInt8, UInt8) {
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        var pixel = [UInt8](repeating: 0, count: 4)
        let ctx = CGContext(
            data: &pixel,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.draw(image, in: CGRect(x: -x, y: -(image.height - 1 - y), width: image.width, height: image.height))
        return (pixel[0], pixel[1], pixel[2], pixel[3])
    }

    func testSolidRedactionTopLeftNotInverted() {
        let base = makeTestImage(width: 100, height: 100)
        let redaction = AnnotationItem(
            kind: .redaction(rect: CGRect(x: 0, y: 0, width: 40, height: 40), style: .solid, intensity: 1.0),
            color: .green,
            strokeWidth: 1
        )
        guard let rendered = AnnotationRenderer.render(image: base, annotations: [redaction], cropRect: nil, exportScale: .twoX) else {
            XCTFail("Render failed")
            return
        }
        let topLeft = pixelRGBA(in: rendered, topLeftX: 20, topLeftY: 20)
        XCTAssertGreaterThan(topLeft.1, 150, "Top-left should be green-redacted")
        XCTAssertLessThan(topLeft.0, 100)

        let bottomLeft = pixelRGBA(in: rendered, topLeftX: 20, topLeftY: 80)
        XCTAssertGreaterThan(bottomLeft.2, 200, "Bottom-left must remain blue (not inverted)")
    }

    func testPixelateAndBlurModifyOnlyTargetTopLeftRegion() {
        let base = makeTestImage(width: 120, height: 120)
        let pixelate = AnnotationItem(
            kind: .redaction(rect: CGRect(x: 10, y: 10, width: 40, height: 40), style: .pixelate, intensity: 0.8),
            color: .black,
            strokeWidth: 1
        )
        guard let pixRendered = AnnotationRenderer.render(image: base, annotations: [pixelate], cropRect: nil, exportScale: .twoX) else {
            XCTFail("Pixelate render failed")
            return
        }
        // Bottom half blue should remain untouched pure blue.
        let untouched = pixelRGBA(in: pixRendered, topLeftX: 30, topLeftY: 90)
        XCTAssertEqual(untouched.0, 0)
        XCTAssertEqual(untouched.1, 0)
        XCTAssertGreaterThan(untouched.2, 240)

        // Inside pixelate region, adjacent pixels at (20,20) and (22,20) should match block color instead of checkerboard alternating.
        let p1 = pixelRGBA(in: pixRendered, topLeftX: 20, topLeftY: 20)
        let p2 = pixelRGBA(in: pixRendered, topLeftX: 22, topLeftY: 20)
        XCTAssertEqual(Int(p1.1), Int(p2.1), accuracy: 8)

        let blur = AnnotationItem(
            kind: .redaction(rect: CGRect(x: 10, y: 10, width: 40, height: 40), style: .blur, intensity: 0.6),
            color: .black,
            strokeWidth: 1
        )
        guard let blurRendered = AnnotationRenderer.render(image: base, annotations: [blur], cropRect: nil, exportScale: .twoX) else {
            XCTFail("Blur render failed")
            return
        }
        // Blurred checkerboard should average red(255,0,0) and white(255,255,255) -> high R, mid G/B (~128).
        let blurredCenter = pixelRGBA(in: blurRendered, topLeftX: 30, topLeftY: 30)
        XCTAssertGreaterThan(blurredCenter.0, 220)
        XCTAssertGreaterThan(blurredCenter.1, 70)
        XCTAssertLessThan(blurredCenter.1, 200)
        XCTAssertEqual(blurredCenter.3, 255, "Clamped blur must stay opaque")
    }

    func testSpotlightDimsOutsideWithoutDoubleDarkening() {
        let base = makeTestImage(width: 100, height: 100)
        let s1 = AnnotationItem(kind: .spotlight(rect: CGRect(x: 10, y: 60, width: 25, height: 25), cornerRadius: 0, dimOpacity: 0.5), color: .white, strokeWidth: 1)
        let s2 = AnnotationItem(kind: .spotlight(rect: CGRect(x: 60, y: 60, width: 25, height: 25), cornerRadius: 0, dimOpacity: 0.5), color: .white, strokeWidth: 1)
        guard let rendered = AnnotationRenderer.render(image: base, annotations: [s1, s2], cropRect: nil, exportScale: .twoX) else {
            XCTFail("Spotlight render failed")
            return
        }
        let insideSpot1 = pixelRGBA(in: rendered, topLeftX: 22, topLeftY: 72)
        let insideSpot2 = pixelRGBA(in: rendered, topLeftX: 72, topLeftY: 72)
        let outsideBoth = pixelRGBA(in: rendered, topLeftX: 48, topLeftY: 72)

        XCTAssertGreaterThan(insideSpot1.2, 240)
        XCTAssertGreaterThan(insideSpot2.2, 240)
        // With a single 0.5 alpha scrim, pure blue (255) becomes ~128, NOT ~64 (double-darkened).
        XCTAssertEqual(Int(outsideBoth.2), 128, accuracy: 20)
    }

    func testCropAndExportScaleAndDPIMetadata() {
        let base = makeTestImage(width: 200, height: 120)
        let crop = CGRect(x: 20, y: 20, width: 100, height: 80)

        let rendered2x = AnnotationRenderer.render(image: base, annotations: [], cropRect: crop, exportScale: .twoX)!
        XCTAssertEqual(rendered2x.width, 100)
        XCTAssertEqual(rendered2x.height, 80)

        let rendered1x = AnnotationRenderer.render(image: base, annotations: [], cropRect: crop, exportScale: .oneX)!
        XCTAssertEqual(rendered1x.width, 50)
        XCTAssertEqual(rendered1x.height, 40)

        let pngData2x = AnnotationRenderer.encode(cgImage: rendered2x, format: .png, jpegQuality: 0.9, exportScale: .twoX)!
        let src2x = CGImageSourceCreateWithData(pngData2x as CFData, nil)!
        let props2x = CGImageSourceCopyPropertiesAtIndex(src2x, 0, nil) as? [CFString: Any]
        XCTAssertEqual(props2x?[kCGImagePropertyDPIWidth] as? Double ?? 0, 144.0, accuracy: 1.0)

        let jpgData1x = AnnotationRenderer.encode(cgImage: rendered1x, format: .jpeg, jpegQuality: 0.85, exportScale: .oneX)!
        let src1x = CGImageSourceCreateWithData(jpgData1x as CFData, nil)!
        let props1x = CGImageSourceCopyPropertiesAtIndex(src1x, 0, nil) as? [CFString: Any]
        XCTAssertEqual(props1x?[kCGImagePropertyDPIWidth] as? Double ?? 0, 72.0, accuracy: 1.0)
    }
}
