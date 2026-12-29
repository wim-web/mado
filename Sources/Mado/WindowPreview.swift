import AppKit
import MadoCore
import ScreenCaptureKit
import SwiftUI

/// A single requested still. The switcher never captures or stores a screenful of previews.
@available(macOS 14.0, *)
struct WindowPreview: View {
    let window: ManagedWindow
    @State private var showing = false
    @State private var image: NSImage?
    @State private var message: String?
    @State private var needsPermission = false

    var body: some View {
        Button {
            showing = true
        } label: {
            Label("プレビュー", systemImage: "eye")
        }
        .disabled(window.isMinimized)
        .popover(isPresented: $showing, arrowEdge: .bottom) {
            VStack(spacing: 12) {
                if let image {
                    Image(nsImage: image).resizable().scaledToFit().frame(width: 370, height: 230)
                } else if needsPermission {
                    Text("プレビューには画面収録の許可が必要です。選んだ窓の画像は保存しません。")
                        .fixedSize(horizontal: false, vertical: true)
                    Button("画面収録の設定を開く") {
                        showing = false
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                } else if let message {
                    Text(message).fixedSize(horizontal: false, vertical: true)
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            .padding(16)
            .frame(width: 402).frame(minHeight: 110)
            .task { await load() }
            .onDisappear { image = nil }
        }
    }

    @MainActor private func load() async {
        image = nil
        message = nil
        needsPermission = !CGPreflightScreenCaptureAccess()
        guard !needsPermission else { return }
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
            try Task.checkCancellation()
            let target = CoordinateConverter.appKitToAX(window.frame, primaryHeight: WindowManager.primaryHeight())
            let matches = content.windows.filter { candidate in
                guard candidate.owningApplication?.processID == window.pid,
                      candidate.windowLayer == 0, (candidate.title ?? "") == window.title else { return false }
                let frame = candidate.frame
                return abs(frame.minX - target.minX) <= 4 && abs(frame.minY - target.minY) <= 4
                    && abs(frame.width - target.width) <= 4 && abs(frame.height - target.height) <= 4
            }
            guard matches.count == 1, let source = matches.first else {
                message = "この窓を特定できません。一覧を更新してからお試しください。"
                return
            }
            let config = SCStreamConfiguration()
            let scale = min(1, 740 / target.width, 460 / target.height)
            config.width = max(1, Int(target.width * scale))
            config.height = max(1, Int(target.height * scale))
            config.showsCursor = false
            config.ignoreShadowsSingleWindow = true
            let still = try await SCScreenshotManager.captureImage(
                contentFilter: SCContentFilter(desktopIndependentWindow: source), configuration: config)
            try Task.checkCancellation()
            image = NSImage(cgImage: still, size: .zero)
        } catch is CancellationError {
            return
        } catch {
            message = "この窓のプレビューを表示できません。"
        }
    }
}
