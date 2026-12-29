import XCTest
import MadoCore

final class ThumbnailLayoutTests: XCTestCase {
    private let laptop = CGSize(width: 1512, height: 982)
    private let laptopVisible = CGSize(width: 1512, height: 948)

    func testThumbnailSizePreferenceFollowsAltTabUntilOverriddenAndAfterReset() throws {
        let madoSuite = "Mado.ThumbnailSizeTests.\(UUID())"
        let altTabSuite = "Mado.ThumbnailSizeTests.\(UUID())"
        let mado = try XCTUnwrap(UserDefaults(suiteName: madoSuite))
        let altTab = try XCTUnwrap(UserDefaults(suiteName: altTabSuite))
        defer {
            mado.removePersistentDomain(forName: madoSuite)
            altTab.removePersistentDomain(forName: altTabSuite)
        }

        XCTAssertEqual(ThumbnailSizePreference.current(defaults: mado, altTabDefaults: altTab), .medium)

        altTab.set("0", forKey: "appearanceSize")
        XCTAssertEqual(ThumbnailSizePreference.current(defaults: mado, altTabDefaults: altTab), .small)

        mado.set("3", forKey: ThumbnailSizePreference.key)
        XCTAssertEqual(ThumbnailSizePreference.current(defaults: mado, altTabDefaults: altTab), .auto)
        XCTAssertEqual(altTab.object(forKey: "appearanceSize") as? String, "0")

        mado.removeObject(forKey: ThumbnailSizePreference.key)
        XCTAssertEqual(ThumbnailSizePreference.current(defaults: mado, altTabDefaults: altTab), .small)
    }

    func testThumbnailSizePreferenceFallsBackForMalformedValues() throws {
        let madoSuite = "Mado.ThumbnailSizeTests.\(UUID())"
        let altTabSuite = "Mado.ThumbnailSizeTests.\(UUID())"
        let mado = try XCTUnwrap(UserDefaults(suiteName: madoSuite))
        let altTab = try XCTUnwrap(UserDefaults(suiteName: altTabSuite))
        defer {
            mado.removePersistentDomain(forName: madoSuite)
            altTab.removePersistentDomain(forName: altTabSuite)
        }

        mado.set("invalid", forKey: ThumbnailSizePreference.key)
        altTab.set("2", forKey: "appearanceSize")
        XCTAssertEqual(ThumbnailSizePreference.current(defaults: mado, altTabDefaults: altTab), .large)

        mado.set(3, forKey: ThumbnailSizePreference.key)
        altTab.set("invalid", forKey: "appearanceSize")
        XCTAssertEqual(ThumbnailSizePreference.current(defaults: mado, altTabDefaults: altTab), .medium)
    }

    func testMediumFitsSingleLaptopWindowAtItsAspectRatio() {
        let layout = ThumbnailLayout(windowSizes: [laptopVisible], screenSize: laptop,
                                     availableSize: laptopVisible, mode: .medium)

        XCTAssertEqual(layout.tiles[0].imageSize.width, 201, accuracy: 0.1)
        XCTAssertEqual(layout.tiles[0].imageSize.height, 126, accuracy: 0.01)
        XCTAssertEqual(layout.rows, [0..<1])
        XCTAssertEqual(layout.panelSize.height, 224)
    }

    func testMediumFitsThreeTallWindowsOnAnUltrawideDisplay() {
        let windows = Array(repeating: CGSize(width: 1146, height: 1409), count: 3)
        let layout = ThumbnailLayout(windowSizes: windows, screenSize: CGSize(width: 3440, height: 1440),
                                     availableSize: CGSize(width: 3440, height: 1409), mode: .medium)

        XCTAssertEqual(layout.rows, [0..<3])
        for tile in layout.tiles {
            XCTAssertEqual(tile.imageSize.width, 177.3, accuracy: 0.1)
            XCTAssertEqual(tile.imageSize.height, 218, accuracy: 0.01)
        }
        XCTAssertEqual(layout.panelSize.width, 620, accuracy: 0.1)
        XCTAssertEqual(layout.panelSize.height, 316)
    }

    func testFitsWideWindowsWithoutCroppingAndKeepsSpaceForTitles() {
        let wide = CGSize(width: 3000, height: 90)
        let tiny = CGSize(width: 32, height: 16)
        let narrow = CGSize(width: 70, height: 700)
        let layout = ThumbnailLayout(windowSizes: [wide, tiny, narrow], screenSize: laptop,
                                     availableSize: laptopVisible, mode: .medium)
        let wideImage = layout.tiles[0].imageSize

        XCTAssertLessThan(wideImage.width, 260)
        XCTAssertLessThan(wideImage.height, layout.previewHeight)
        XCTAssertEqual(wideImage.width / wideImage.height, wide.width / wide.height, accuracy: 0.01)
        XCTAssertEqual(layout.tiles[1].imageSize, tiny)
        XCTAssertGreaterThanOrEqual(layout.tiles[1].contentWidth, 96)
        XCTAssertEqual(layout.tiles[2].imageSize.width, 12.6, accuracy: 0.01)
        XCTAssertEqual(layout.tiles[2].imageSize.height, 126, accuracy: 0.01)
        XCTAssertGreaterThanOrEqual(layout.tiles[2].contentWidth, 96)
    }

    func testWrapsInOrderAndLimitsViewportToFourMediumRows() {
        let wide = CGSize(width: 2500, height: 600)
        let narrow = CGSize(width: 80, height: 200)
        let windows = Array(repeating: [wide, narrow, wide, wide, narrow, wide], count: 5).flatMap { $0 }
        let layout = ThumbnailLayout(windowSizes: windows, screenSize: CGSize(width: 800, height: 600),
                                     availableSize: CGSize(width: 800, height: 570), mode: .medium)

        XCTAssertEqual(layout.rows.first, 0..<4)
        XCTAssertEqual(layout.rows.flatMap { $0 }, Array(windows.indices))
        XCTAssertGreaterThan(layout.rows.count, 4)
        XCTAssertLessThanOrEqual(layout.panelSize.width, 720)
        XCTAssertEqual(layout.viewportSize.height, 432)
    }

    func testPortraitDisplayFitsMoreRowsForTheSameHeight() {
        let windows = Array(repeating: CGSize(width: 900, height: 1200), count: 80)
        let landscapeSize = CGSize(width: 1600, height: 1000)
        let portraitSize = CGSize(width: 800, height: 1000)
        let landscape = ThumbnailLayout(windowSizes: windows, screenSize: landscapeSize,
                                        availableSize: landscapeSize, mode: .medium)
        let portrait = ThumbnailLayout(windowSizes: windows, screenSize: portraitSize,
                                       availableSize: portraitSize, mode: .medium)

        XCTAssertEqual(landscape.previewHeight, 130)
        XCTAssertEqual(portrait.previewHeight, 48)
        XCTAssertEqual(landscape.viewportSize.height, 752)
        XCTAssertEqual(portrait.viewportSize.height, 748)
    }

    func testAutoPicksTheLargestSizeThatFitsAndScrollsAtSmallSize() {
        let size = CGSize(width: 1500, height: 900)
        for (count, mode) in [(1, ThumbnailLayout.SizeMode.large), (15, .medium), (25, .small), (40, .small)] {
            let windows = Array(repeating: size, count: count)
            let auto = ThumbnailLayout(windowSizes: windows, screenSize: laptop,
                                       availableSize: laptopVisible, mode: .auto)
            let fixed = ThumbnailLayout(windowSizes: windows, screenSize: laptop,
                                        availableSize: laptopVisible, mode: mode)

            XCTAssertEqual(auto.previewHeight, fixed.previewHeight)
            XCTAssertEqual(auto.panelSize, fixed.panelSize)
            XCTAssertEqual(auto.rows, fixed.rows)
        }
    }

    func testCompactLayoutFitsVisibleBoundsAndLeavesRoomForThePreview() {
        let windows = Array(repeating: CGSize(width: 400, height: 300), count: 6)
        let layout = ThumbnailLayout(windowSizes: windows, screenSize: CGSize(width: 240, height: 180),
                                     availableSize: CGSize(width: 220, height: 150), mode: .small)

        XCTAssertGreaterThan(layout.rows.count, 1)
        XCTAssertLessThanOrEqual(layout.panelSize.width, 188)
        XCTAssertEqual(layout.panelSize.height, 118)
        XCTAssertEqual(layout.previewHeight, 20)
    }
}
