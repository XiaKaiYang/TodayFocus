@testable import FocusSession
import XCTest

final class AvatarWardrobeCatalogTests: XCTestCase {
    func testCatalogServiceLoadsAllCategories() {
        let service = AvatarCatalogService.shared
        XCTAssertFalse(service.items.isEmpty, "换装目录应当成功加载部件")
        XCTAssertFalse(service.presets.isEmpty, "换装目录应当包含预设灵感套装")

        for category in AvatarItemCategory.allCases {
            let catItems = service.items(for: category)
            XCTAssertFalse(catItems.isEmpty, "分类 \(category.rawValue) 下应包含至少一件换装部件")
        }
    }

    func testCatalogPresetsContainValidItemReferences() {
        let service = AvatarCatalogService.shared
        for preset in service.presets {
            XCTAssertNotNil(service.item(id: preset.top), "套装 \(preset.title) 的上装应当在目录中存在")
            XCTAssertNotNil(service.item(id: preset.bottom), "套装 \(preset.title) 的下装应当在目录中存在")
            XCTAssertNotNil(service.item(id: preset.shoes), "套装 \(preset.title) 的鞋履应当在目录中存在")
            XCTAssertNotNil(service.item(id: preset.socks), "套装 \(preset.title) 的袜饰应当在目录中存在")
            XCTAssertNotNil(service.item(id: preset.hair), "套装 \(preset.title) 的发型应当在目录中存在")
            XCTAssertNotNil(service.item(id: preset.eye), "套装 \(preset.title) 的妆容应当在目录中存在")
        }
    }

    func testCharacterAppearanceCustomizationRoundTrip() throws {
        var appearance = CharacterAppearance()
        appearance.selectedTopID = "top_sailor_summer"
        appearance.selectedBottomID = "bottom_pleated_mini"
        appearance.selectedShoesID = "shoes_penny_loafer"
        appearance.selectedAccessoryID = "acc_cat_ear"
        appearance.selectedHairID = "hair_twintail"
        appearance.selectedHairColorHex = "#E89EB1"
        appearance.selectedEyeID = "eye_amethyst"

        let data = try JSONEncoder().encode(appearance)
        let decoded = try JSONDecoder().decode(CharacterAppearance.self, from: data)

        XCTAssertEqual(decoded.selectedTopID, "top_sailor_summer")
        XCTAssertEqual(decoded.selectedBottomID, "bottom_pleated_mini")
        XCTAssertEqual(decoded.selectedShoesID, "shoes_penny_loafer")
        XCTAssertEqual(decoded.selectedAccessoryID, "acc_cat_ear")
        XCTAssertEqual(decoded.selectedHairID, "hair_twintail")
        XCTAssertEqual(decoded.selectedHairColorHex, "#E89EB1")
        XCTAssertEqual(decoded.selectedEyeID, "eye_amethyst")
    }
}
