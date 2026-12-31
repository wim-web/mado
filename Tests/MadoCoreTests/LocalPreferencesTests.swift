import Foundation
import XCTest
@testable import MadoCore

final class LocalPreferencesTests: XCTestCase {
    func testThumbnailSizeUsesOnlyMadosKeyAndDefaultsToMedium() throws {
        let suite = "Mado.ThumbnailSizeTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        defaults.set("0", forKey: "appearanceSize")
        XCTAssertEqual(ThumbnailSizePreference.current(defaults: defaults), .medium)
        for size: ThumbnailLayout.SizeMode in [.small, .medium, .large, .auto] {
            defaults.set(size.rawValue, forKey: ThumbnailSizePreference.key)
            XCTAssertEqual(ThumbnailSizePreference.current(defaults: defaults), size)
        }
        defaults.removeObject(forKey: ThumbnailSizePreference.key)
        XCTAssertEqual(ThumbnailSizePreference.current(defaults: defaults), .medium)
        defaults.set("invalid", forKey: ThumbnailSizePreference.key)
        XCTAssertEqual(ThumbnailSizePreference.current(defaults: defaults), .medium)
        defaults.set(3, forKey: ThumbnailSizePreference.key)
        XCTAssertEqual(ThumbnailSizePreference.current(defaults: defaults), .medium)
    }

    func testRepeatResizeFollowsMadosSwitch() throws {
        let suite = "Mado.RepeatResizeTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let left = Placement.builtIn(.leftHalf)
        let screen = CGRect(x: 0, y: 0, width: 1200, height: 900)
        let half = left.frame(visibleFrame: screen, currentFrame: screen)
        let previous = LastPlacement(id: left.id, window: 1, frame: half, time: 10, index: 0)
        func repeatedFrame() -> CGRect {
            PlacementSettings().nextPlacement(for: left, window: 1, visibleFrame: screen, currentFrame: half,
                                              previous: previous, time: 20, defaults: defaults).frame
        }

        defaults.set(1, forKey: "subsequentExecutionMode")
        XCTAssertEqual(repeatedFrame().width, 800)
        defaults.set(false, forKey: PlacementSettings.repeatResizeKey)
        XCTAssertEqual(repeatedFrame(), half)
        defaults.set(true, forKey: PlacementSettings.repeatResizeKey)
        XCTAssertEqual(repeatedFrame().width, 800)
    }
}
