import AppKit
import ApplicationServices
import XCTest
import MadoCore
@testable import Mado

final class MadoWindowTests: XCTestCase {
    func testBatchedWindowAttributesHandleMissingValuesAndAttributeErrors() throws {
        var position = CGPoint(x: -120, y: 20)
        var size = CGSize(width: 500, height: 300)
        var error = AXError.attributeUnsupported
        let unsupported = try XCTUnwrap(AXValueCreate(.axError, &error))
        var attributes: [String: AnyObject] = [
            kAXPositionAttribute: try XCTUnwrap(AXValueCreate(.cgPoint, &position)),
            kAXSizeAttribute: try XCTUnwrap(AXValueCreate(.cgSize, &size)),
            kAXTitleAttribute: unsupported,
        ]
        XCTAssertEqual(WindowManager.axFrame(attributes, primaryHeight: 900),
                       CGRect(x: -120, y: 580, width: 500, height: 300))
        attributes[kAXSizeAttribute] = unsupported
        XCTAssertNil(WindowManager.axFrame(attributes, primaryHeight: 900))
        attributes[kAXSizeAttribute] = NSNull()
        XCTAssertNil(WindowManager.axFrame(attributes, primaryHeight: 900))
        attributes[kAXSizeAttribute] = nil
        XCTAssertNil(WindowManager.axFrame(attributes, primaryHeight: 900))
    }

    @MainActor
    func testOnlyVisibleMadoWindowsAreManagedAndClosedTargetsAreRejected() async throws {
        _ = NSApplication.shared
        let rect = CGRect(x: 80, y: 80, width: 380, height: 240)
        let settings = MadoWindow(contentRect: rect, styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        let panel = NSPanel(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        settings.title = "Mado の設定"
        for window in [settings, panel] {
            window.isReleasedWhenClosed = false
            window.alphaValue = 0
            window.ignoresMouseEvents = true
        }
        defer {
            if settings.isVisible { settings.close() }
            panel.close()
        }

        panel.orderBack(nil)
        XCTAssertTrue(panel.isVisible)
        XCTAssertTrue(WindowManager.localWindows().isEmpty)
        settings.orderBack(nil)
        let windows = WindowManager.localWindows()
        XCTAssertEqual(windows.map(\.title), ["Mado の設定"])
        let target = try XCTUnwrap(windows.first)
        XCTAssertEqual(target.pid, getpid())
        XCTAssertEqual(target.handle, .local(settings.windowNumber))
        XCTAssertTrue(target.isMovable)
        XCTAssertEqual(WindowManager.focusFrame(of: target), settings.frame)

        let bounds = try XCTUnwrap(settings.screen?.visibleFrame)
        let half = Placement.builtIn(.leftHalf).frame(visibleFrame: bounds, currentFrame: settings.frame)
        try WindowManager.setFrame(half, for: target)
        XCTAssertEqual(settings.frame, half)
        XCTAssertEqual(WindowManager.focusFrame(of: target), half)

        settings.close()
        XCTAssertTrue(WindowManager.localWindows().isEmpty)
        XCTAssertNil(WindowManager.focusFrame(of: target))
        XCTAssertThrowsError(try WindowManager.setFrame(half, for: target))
        do {
            try await WindowManager.raise(target)
            XCTFail("閉じた設定ウィンドウは再表示しない")
        } catch WindowError.closed {}
    }
}
