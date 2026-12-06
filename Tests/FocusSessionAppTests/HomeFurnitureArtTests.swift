import XCTest
@testable import FocusSession

final class HomeFurnitureArtTests: XCTestCase {
    private var allSprites: [HomeFurnitureSprite] {
        [HomeFurnitureArt.bedQuilt, HomeFurnitureArt.deskOak, HomeFurnitureArt.bookshelfOak]
    }

    func testAllFurnitureSpritesParse() {
        for sprite in allSprites {
            XCTAssertNotNil(sprite.sprite, "\(sprite.id) 的字符网格没有通过解析")
        }
    }

    func testFurnitureSpritesCoverMostOfTheirGrid() {
        for sprite in allSprites {
            guard let parsed = sprite.sprite else {
                XCTFail("\(sprite.id) 解析失败")
                continue
            }
            var canvas = PixelCanvas(width: parsed.width, height: parsed.height)
            parsed.draw(into: &canvas, at: PixelPoint(x: 0, y: 0))
            var painted = 0
            for y in 0..<canvas.height {
                for x in 0..<canvas.width where canvas.colorAt(x: x, y: y).alpha > 0 {
                    painted += 1
                }
            }
            let coverage = Double(painted) / Double(parsed.width * parsed.height)
            XCTAssertGreaterThan(coverage, 0.25, "\(sprite.id) 画面覆盖过低，可能网格写坏了")
            XCTAssertLessThan(coverage, 0.98, "\(sprite.id) 几乎铺满，可能丢了透明背景")
        }
    }

    func testPaletteOverridesChangeTheRenderedPixels() {
        guard let bed = HomeFurnitureArt.bedQuilt.sprite else {
            return XCTFail("床精灵缺失")
        }
        var plain = PixelCanvas(width: bed.width, height: bed.height)
        bed.draw(into: &plain, at: PixelPoint(x: 0, y: 0))
        var linen = PixelCanvas(width: bed.width, height: bed.height)
        bed.draw(
            into: &linen,
            at: PixelPoint(x: 0, y: 0),
            overrides: FurnitureRenderer.linenOverrides
        )
        var differences = 0
        for y in 0..<bed.height {
            for x in 0..<bed.width where plain.colorAt(x: x, y: y) != linen.colorAt(x: x, y: y) {
                differences += 1
            }
        }
        XCTAssertGreaterThan(differences, 200, "换色表没有生效")
    }

    func testSpriteDescriptorCoversEverySpriteVariant() {
        let expected: Set<String> = [
            "desk.oak", "desk.walnut", "bed.quilt", "bed.linen",
            "shelf.oak", "shelf.painted"
        ]
        let covered = HomeCatalog.allItems
            .filter { FurnitureRenderer.spriteDescriptor(for: $0) != nil }
            .map(\.id)
        XCTAssertEqual(Set(covered), expected)
    }
}
