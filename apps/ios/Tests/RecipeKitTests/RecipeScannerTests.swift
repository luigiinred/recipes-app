#if canImport(Vision)
import CoreGraphics
import XCTest
@testable import RecipeKit

final class RecipeScannerTests: XCTestCase {
    private func page() throws -> CGImage {
        let context = try XCTUnwrap(CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        return try XCTUnwrap(context.makeImage())
    }

    func testStoppingReadsNoMorePages() async throws {
        let pages = [try page(), try page()]
        let heard = await Task {
            withUnsafeCurrentTask { $0?.cancel() }
            var heard: [Int] = []
            do { _ = try RecipeScanner.recognizeText(in: pages) { heard.append($0) } } catch { heard.append(error is CancellationError ? 0 : -1) }
            return heard
        }.value
        XCTAssertEqual(heard, [0])
    }

    func testEachPageIsHeardAsItStarts() throws {
        var heard: [Int] = []
        _ = try? RecipeScanner.recognizeText(in: [try page(), try page()]) { heard.append($0) }
        XCTAssertEqual(heard, [1, 2])
    }
}
#endif
