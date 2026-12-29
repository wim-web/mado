import AppKit
import MadoCore
import ScreenCaptureKit

@MainActor
enum CycleThumbnails {
    static var isAvailable: Bool {
        guard #available(macOS 14.0, *) else { return false }
        return CGPreflightScreenCaptureAccess()
    }

    static func load(windows: [ManagedWindow], preferredIndex: Int,
                     sources: ThumbnailMatching.Sources,
                     onImage: @escaping @MainActor (Int, NSImage) -> Void) async {
        guard #available(macOS 14.0, *), !Task.isCancelled, !windows.isEmpty, isAvailable else { return }
        let primaryHeight = WindowManager.primaryHeight()
        guard primaryHeight > 0,
              let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true),
              !Task.isCancelled else { return }

        let candidatePIDs = Set(windows.map(\.pid))
        let sourcesForMatching = content.windows.compactMap { window -> (window: SCWindow, metadata: ThumbnailMatching.Window)? in
            guard window.windowLayer == 0, let pid = window.owningApplication?.processID,
                  candidatePIDs.contains(pid), window.isOnScreen,
                  sources.contains(id: window.windowID, pid: pid, frame: window.frame) else { return nil }
            return (window, ThumbnailMatching.Window(pid: pid, frame: window.frame, title: window.title))
        }
        let candidates = windows.map {
            ThumbnailMatching.Window(pid: $0.pid, frame: $0.frame, title: $0.title, bundleID: $0.bundleID)
        }
        let matches = ThumbnailMatching.matchedIndices(for: candidates, in: sourcesForMatching.map(\.metadata),
                                                       primaryHeight: primaryHeight)
        let preferred = windows.indices.contains(preferredIndex) ? preferredIndex : 0
        func distance(_ index: Int) -> Int {
            let direct = abs(index - preferred)
            return min(direct, windows.count - direct)
        }

        let jobs = matches.compactMap { index, captureIndex -> (index: Int, window: SCWindow)? in
            let window = sourcesForMatching[captureIndex].window
            guard !windows[index].isMinimized else { return nil }
            return (index, window)
        }.sorted { left, right in
            let leftDistance = distance(left.index)
            let rightDistance = distance(right.index)
            return leftDistance == rightDistance ? left.index < right.index : leftDistance < rightDistance
        }

        await withTaskGroup(of: (Int, CGImage?).self) { group in
            var pending = jobs.makeIterator()
            func enqueueNextCapture() {
                guard let job = pending.next() else { return }
                _ = group.addTaskUnlessCancelled {
                    (job.index, await capture(job.window))
                }
            }

            for _ in 0..<min(jobs.count, 3) { enqueueNextCapture() }
            for await (index, image) in group {
                guard !Task.isCancelled else { return }
                if let image { onImage(index, NSImage(cgImage: image, size: .zero)) }
                enqueueNextCapture()
            }
        }
    }

    @available(macOS 14.0, *)
    private static func capture(_ window: SCWindow) async -> CGImage? {
        guard !Task.isCancelled else { return nil }
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let size = window.frame.size
        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { return nil }

        let scale = min(520 / size.width, 330 / size.height, max(1, CGFloat(filter.pointPixelScale)))
        let configuration = SCStreamConfiguration()
        configuration.width = max(1, Int((size.width * scale).rounded()))
        configuration.height = max(1, Int((size.height * scale).rounded()))
        configuration.scalesToFit = true
        configuration.preservesAspectRatio = true
        configuration.showsCursor = false
        configuration.capturesAudio = false
        configuration.ignoreShadowsSingleWindow = true
        configuration.ignoreGlobalClipSingleWindow = true
        if #available(macOS 14.2, *) { configuration.includeChildWindows = false }
        return try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
    }
}
