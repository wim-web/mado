import AppKit
import MadoCore

/// 選択した窓以外の領域を半透明のクリック透過オーバーレイで暗くする。
/// 追加の権限（画面収録など）は不要。解除は同じグローバルショートカット、メニュー、Esc。
final class FocusDimmer {
    private var windows: [NSWindow] = []
    private(set) var isActive = false
    private(set) var targetIdentity: WindowIdentity?

    func show(around targetFrame: CGRect, targetIdentity: WindowIdentity) {
        hide()
        let color = NSColor(calibratedWhite: 0, alpha: 0.55)
        for screen in NSScreen.screens {
            for r in FocusRegionCalculator.dimRegions(around: targetFrame, in: screen.frame) {
                let w = NSWindow(contentRect: r, styleMask: [.borderless], backing: .buffered, defer: false)
                w.backgroundColor = color
                w.isOpaque = false
                w.hasShadow = false
                w.ignoresMouseEvents = true
                w.level = .floating
                w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
                w.isReleasedWhenClosed = false
                w.orderFrontRegardless()
                windows.append(w)
            }
        }
        self.targetIdentity = targetIdentity
        isActive = true
    }

    func hide() {
        for w in windows {
            w.orderOut(nil)
            w.close()
        }
        windows.removeAll()
        isActive = false
        targetIdentity = nil
    }
}
