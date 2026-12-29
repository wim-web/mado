import AppKit
import MadoCore

if let installerExit = AppUpdater.runInstallerIfRequested() {
    exit(installerExit)
}

let arguments = CommandLine.arguments

if arguments.contains("--version") {
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "development"
    print("Mado \(version)")
    exit(0)
}

if arguments.contains("--self-test") {
    let result = SelfTest.run()
    print(result.lines.joined(separator: "\n"))
    exit(result.ok ? 0 : 1)
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
