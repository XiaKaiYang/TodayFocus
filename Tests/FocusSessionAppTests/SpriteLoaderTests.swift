import XCTest
@testable import FocusSession

final class SpriteLoaderTests: XCTestCase {

    private var directory: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SpriteLoaderTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
    }

    override func tearDownWithError() throws {
        if let directory {
            try? FileManager.default.removeItem(at: directory)
        }
        try super.tearDownWithError()
    }

    func testRoundTripPreservesSizeAndOpaqueColor() throws {
        var source = PixelCanvas(width: 8, height: 6, fill: .clear)
        source.fillRect(x: 2, y: 1, width: 3, height: 2, color: PixelColor(hex: 0xE8734A))

        let url = directory.appendingPathComponent("round-trip.png")
        XCTAssertTrue(SpriteLoader.write(source, to: url))

        let loaded = try SpriteLoader.load(url: url)
        XCTAssertEqual(loaded.width, 8)
        XCTAssertEqual(loaded.height, 6)

        let inside = loaded.colorAt(x: 3, y: 2)
        XCTAssertEqual(inside.red, 0xE8)
        XCTAssertEqual(inside.green, 0x73)
        XCTAssertEqual(inside.blue, 0x4A)
        XCTAssertEqual(inside.alpha, 255)
    }

    func testRoundTripKeepsTransparency() throws {
        var source = PixelCanvas(width: 4, height: 4, fill: .clear)
        source.fillRect(x: 0, y: 0, width: 1, height: 1, color: PixelColor(hex: 0xFFFFFF))

        let url = directory.appendingPathComponent("transparent.png")
        XCTAssertTrue(SpriteLoader.write(source, to: url))

        let loaded = try SpriteLoader.load(url: url)
        XCTAssertEqual(loaded.colorAt(x: 3, y: 3).alpha, 0)
    }

    func testRoundTripIsNotVerticallyFlipped() throws {
        // 只在上方一行画红，读回来必须仍在上方。
        var source = PixelCanvas(width: 4, height: 4, fill: .clear)
        source.fillRect(x: 0, y: 0, width: 4, height: 1, color: PixelColor(hex: 0xFF0000))

        let url = directory.appendingPathComponent("orientation.png")
        XCTAssertTrue(SpriteLoader.write(source, to: url))

        let loaded = try SpriteLoader.load(url: url)
        XCTAssertEqual(loaded.colorAt(x: 1, y: 0).red, 0xFF)
        XCTAssertEqual(loaded.colorAt(x: 1, y: 3).alpha, 0)
    }

    func testMissingFileThrows() {
        let missing = directory.appendingPathComponent("does-not-exist.png")
        XCTAssertThrowsError(try SpriteLoader.load(url: missing))
    }
}
