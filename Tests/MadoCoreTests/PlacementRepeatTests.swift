import Foundation
import XCTest
@testable import MadoCore

final class PlacementRepeatTests: XCTestCase {
    private let screen = CGRect(x: -1200, y: 10, width: 1200, height: 900)
    private let left = Placement.builtIn(.leftHalf)
    private let right = Placement.builtIn(.rightHalf)

    func testPerKeySequenceAndFixedAssignmentSurviveRelaunch() throws {
        var settings = PlacementSettings()
        settings.setSteps([.percent(60), .percent(75)], for: left)
        settings.setSteps([], for: right)
        let saved = ControlProfile(cycle: ControlProfile.defaultCycle, placements: settings)
        let decoded = try JSONDecoder().decode(ControlProfile.self, from: JSONEncoder().encode(saved))
        let restored = ControlProfile.starting(from: decoded).placements
        XCTAssertEqual(restored, settings)
        let frames = restored.frames(for: left, visibleFrame: screen, currentFrame: screen)
        XCTAssertEqual(frames.map(\.width), [600, 720, 900])
        XCTAssertEqual(frames.map(\.minX), [-1200, -1200, -1200])
        XCTAssertEqual(restored.frames(for: right, visibleFrame: screen, currentFrame: screen),
                       [CGRect(x: -600, y: 10, width: 600, height: 900)])
        settings.setSteps(left.defaultSteps, for: left)
        settings.setSteps(right.defaultSteps, for: right)
        XCTAssertEqual(settings, PlacementSettings())
    }

    func testPreviousSettingsLoadWithDefaultOrderAndNoNewKeyAssignments() throws {
        let data = Data(#"{"custom":[],"overrides":{}}"#.utf8)
        let settings = try JSONDecoder().decode(PlacementSettings.self, from: data)
        XCTAssertEqual(settings.steps(for: left), [.twoThirds, .oneThird])
        XCTAssertEqual(settings.frames(for: left, visibleFrame: screen, currentFrame: screen).map(\.width), [600, 800, 400])
        XCTAssertEqual(settings.shortcut(for: left), left.defaultShortcut)
    }

    func testEdgesAndCornersKeepTheirAnchorsWithPercentages() {
        var settings = PlacementSettings()
        for (kind, expected) in [
            (LayoutKind.topHalf, CGRect(x: -1200, y: 370, width: 1200, height: 540)),
            (.bottomHalf, CGRect(x: -1200, y: 10, width: 1200, height: 540)),
            (.rightHalf, CGRect(x: -720, y: 10, width: 720, height: 900)),
            (.topRight, CGRect(x: -720, y: 460, width: 720, height: 450)),
            (.bottomLeft, CGRect(x: -1200, y: 10, width: 720, height: 450))
        ] {
            let action = Placement.builtIn(kind)
            settings.setSteps([.percent(60)], for: action)
            XCTAssertEqual(settings.frames(for: action, visibleFrame: screen, currentFrame: screen).last, expected)
        }
    }

    func testNamedStepsDoNotRecursivelyFollowOtherKeysAndRespondToCustomEdits() {
        var settings = PlacementSettings()
        var work = CustomPlacement(name: "作業", x: 10, y: 0, width: 70, height: 100)
        settings.custom = [work]
        let custom = Placement.custom(work)
        settings.setSteps([.placement(right.id), .placement(custom.id)], for: left)
        settings.setSteps([.placement(left.id)], for: right)
        settings.setSteps([.placement(right.id)], for: custom)
        let frames = settings.frames(for: left, visibleFrame: screen, currentFrame: screen)
        XCTAssertEqual(frames, [left, right, custom].map { $0.frame(visibleFrame: screen, currentFrame: screen) })
        work.width = 80
        settings.custom[0] = work
        XCTAssertEqual(settings.frames(for: left, visibleFrame: screen, currentFrame: screen).last?.width, 960)
        settings.removeCustom(id: work.id)
        XCTAssertEqual(settings.steps(for: left), [.placement(right.id)])
        XCTAssertEqual(settings.steps(for: custom), [])
    }

    func testPressesUseSavedIntervalAndAdvanceFromTheLastPressEvenIfTheSizeDidNotChange() throws {
        let suite = "Mado.PressTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(PlacementInterval.ms800.rawValue, forKey: PlacementInterval.key)
        var settings = PlacementSettings()
        settings.setSteps([.percent(60), .percent(75)], for: left)
        settings.setSteps([], for: right)
        var frame = left.frame(visibleFrame: screen, currentFrame: screen)
        var last: LastPlacement<Int>?
        func press(_ action: Placement, at time: TimeInterval) -> CGRect {
            let next = settings.nextPlacement(for: action, window: 1, visibleFrame: screen, currentFrame: frame,
                                              previous: last, time: time, defaults: defaults)
            frame = next.frame
            last = LastPlacement(id: action.id, window: 1, frame: frame, time: time, index: next.index)
            return frame
        }
        XCTAssertEqual(press(left, at: 0).width, 600)
        XCTAssertEqual(press(left, at: 0.7).width, 720)
        XCTAssertEqual(press(left, at: 1.4).width, 900)
        XCTAssertEqual(press(left, at: 1.5).width, 600)
        XCTAssertEqual(press(left, at: 1.7).width, 720)
        XCTAssertEqual(press(left, at: 2.6).width, 600)
        XCTAssertEqual(press(right, at: 2.7).minX, -600)
        XCTAssertEqual(press(right, at: 2.8).width, 600)
        XCTAssertEqual(press(left, at: 2.9).width, 600)
        defaults.set(false, forKey: PlacementSettings.repeatResizeKey)
        XCTAssertEqual(press(left, at: 3).width, 600)
        XCTAssertEqual(settings.steps(for: left), [.percent(60), .percent(75)])
    }

    func testPercentageRoundingAndOddHeightSplit() {
        let area = CGRect(x: -1000, y: 0, width: 1000, height: 901)
        let top = Placement.builtIn(.topHalf).frame(visibleFrame: area, currentFrame: area)
        let bottom = Placement.builtIn(.bottomHalf).frame(visibleFrame: area, currentFrame: area)
        XCTAssertEqual(top.height, 451)
        XCTAssertEqual(bottom.maxY, top.minY)
        let target = PlacementStep.percent(29).frame(for: left, in: PlacementSettings(), visibleFrame: area, currentFrame: area)
        XCTAssertEqual(target?.width, 290)
    }

    func testTimeLimitWindowIdentityAndMovementResetTheSequence() {
        let last = LastPlacement(id: left.id, window: 7, frame: screen, time: 10, index: 1)
        func next(_ time: TimeInterval, _ limit: PlacementInterval = .ms800, id: String = "leftHalf",
                  window: Int = 7, frame: CGRect? = nil, count: Int = 3) -> Int {
            last.nextIndex(id: id, window: window, frame: frame ?? screen, time: time, interval: limit, count: count)
        }
        XCTAssertEqual(next(10.8), 2)
        XCTAssertEqual(next(10.81), 0)
        XCTAssertEqual(next(10.5, .ms300), 0)
        XCTAssertEqual(next(30, .unlimited), 2)
        XCTAssertEqual(next(9.9), 0)
        XCTAssertEqual(next(10.1, id: right.id), 0)
        XCTAssertEqual(next(10.1, window: 8), 0)
        XCTAssertEqual(next(10.1, frame: screen.offsetBy(dx: 3, dy: 0)), 0)
        XCTAssertEqual(next(10.1, frame: screen.insetBy(dx: 2, dy: 0)), 0)
        XCTAssertEqual(next(10.1, frame: screen.offsetBy(dx: 2, dy: -2)), 2)
        XCTAssertEqual(next(10.1, count: 2), 0)
        XCTAssertEqual(next(10.1, count: 1), 0)
    }

    func testInvalidOrMissingTargetsDoNotMoveOutsideScreen() {
        var settings = PlacementSettings()
        settings.setSteps([.percent(0), .percent(101), .placement("missing"), .placement(left.id)], for: left)
        XCTAssertEqual(settings.frames(for: left, visibleFrame: screen, currentFrame: screen),
                       [left.frame(visibleFrame: screen, currentFrame: screen)])
    }
}
