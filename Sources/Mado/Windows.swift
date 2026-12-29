import AppKit
import CoreGraphics
import SwiftUI
import MadoCore

struct OnboardingView: View {
    let onClose: () -> Void
    @State private var trusted = WindowManager.isAccessibilityTrusted
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            hero
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Mado へようこそ")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(MadoTheme.textPrimary)
                    Text("ウィンドウの選択と配置を、もっと軽やかに。")
                        .font(.system(size: 12.5, weight: .medium, design: .rounded))
                        .foregroundStyle(MadoTheme.textSecondary)
                }

                featureRow("lock.shield.fill", "アクセシビリティの許可",
                           "窓の一覧取得と、選んだ窓の移動・サイズ変更に使用します。")
                    .padding(11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(MadoTheme.card.opacity(0.9)))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(MadoTheme.hairline.opacity(0.7), lineWidth: 1))

                VStack(alignment: .leading, spacing: 5) {
                    Label("使い方", systemImage: "keyboard")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(MadoTheme.textPrimary)
                    tipRow("一覧を開く", "メニューバーの窓アイコン、または設定したショートカット")
                    tipRow("選ぶ・決定", "検索、↑↓ で選択、Return で前面へ、Esc で中止")
                    tipRow("配置する", "右側の図形ボタン、または「キー設定」で割り当てたキー")
                    tipRow("取り消す", "⌘Z。直前の窓は「ウィンドウ」メニューから")
                }
                .padding(11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(MadoTheme.card.opacity(0.9)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(MadoTheme.hairline.opacity(0.7), lineWidth: 1))

                Spacer(minLength: 0)

                HStack(spacing: 10) {
                    Image(systemName: trusted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .foregroundStyle(trusted ? MadoTheme.success : MadoTheme.danger)
                    Text(trusted ? "アクセシビリティ: 許可済み" : "アクセシビリティ: 未許可")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(MadoTheme.textPrimary)
                    Spacer()
                    if !trusted {
                        Button {
                            AccessibilityPermissionGuide.shared.openSettings()
                            trusted = WindowManager.isAccessibilityTrusted
                        } label: {
                            Text("許可する…")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .padding(.horizontal, 14).padding(.vertical, 6)
                                .background(Capsule().fill(MadoTheme.accent))
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                    }
                    Button {
                        trusted = WindowManager.isAccessibilityTrusted
                    } label: {
                        Text("再確認")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .padding(.horizontal, 11).padding(.vertical, 6)
                            .background(Capsule().fill(MadoTheme.card))
                            .foregroundStyle(MadoTheme.textPrimary)
                    }
                    .buttonStyle(.plain)
                    Button {
                        onClose()
                    } label: {
                        Text("閉じる")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(MadoTheme.textSecondary)
                            .padding(.horizontal, 6).padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 14)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(MadoTheme.panelSolid)
        }
        .frame(width: 620, height: 540)
        .onReceive(timer) { _ in
            let now = WindowManager.isAccessibilityTrusted
            if now != trusted { trusted = now }
        }
    }

    private var hero: some View {
        ZStack {
            LinearGradient(colors: [
                Color(.sRGB, red: 0.58, green: 0.52, blue: 0.98),
                Color(.sRGB, red: 0.96, green: 0.62, blue: 0.76),
                Color(.sRGB, red: 1.0, green: 0.80, blue: 0.62)
            ], startPoint: .topLeading, endPoint: .bottomTrailing)
            OnboardingClouds()
            VStack(spacing: 3) {
                CuteMascot()
                    .frame(width: 76, height: 70)
                    .shadow(color: Color.black.opacity(0.10), radius: 7, y: 3)
                Text("Mado")
                    .font(.system(size: 27, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(color: Color.black.opacity(0.12), radius: 4, y: 2)
                Text("ウィンドウを、すっきり。")
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))
            }
        }
        .frame(height: 150)
        .clipped()
    }

    private func featureRow(_ symbol: String, _ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Label(title, systemImage: symbol)
                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                .foregroundStyle(MadoTheme.textPrimary)
            Text(body)
                .font(.system(size: 11.5, design: .rounded))
                .foregroundStyle(MadoTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func tipRow(_ label: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .foregroundStyle(MadoTheme.accent)
                .padding(.horizontal, 7).padding(.vertical, 2)
                .background(Capsule().fill(MadoTheme.accentSoft))
                .frame(width: 82, alignment: .leading)
            Text(text)
                .font(.system(size: 11.5, design: .rounded))
                .foregroundStyle(MadoTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct CloudSilhouette: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width, h = rect.height
        let body = CGRect(x: 0, y: h * 0.36, width: w, height: h * 0.64)
        p.addRoundedRect(in: body, cornerSize: CGSize(width: h * 0.32, height: h * 0.32))
        p.addEllipse(in: CGRect(x: w * 0.16, y: h * 0.10, width: w * 0.36, height: h * 0.62))
        p.addEllipse(in: CGRect(x: w * 0.40, y: 0, width: w * 0.34, height: h * 0.72))
        p.addEllipse(in: CGRect(x: w * 0.64, y: h * 0.20, width: w * 0.28, height: h * 0.54))
        return p
    }
}

struct OnboardingClouds: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                CloudSilhouette()
                    .fill(Color.white.opacity(0.30))
                    .frame(width: w * 0.30, height: w * 0.115)
                    .position(x: w * 0.17, y: h * 0.34)
                CloudSilhouette()
                    .fill(Color.white.opacity(0.22))
                    .frame(width: w * 0.24, height: w * 0.092)
                    .position(x: w * 0.83, y: h * 0.70)
            }
        }
    }
}

struct CuteMascot: View {
    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            ZStack {
                // Ears
                ZStack {
                    RoundedRectangle(cornerRadius: s * 0.10, style: .continuous).fill(Color.white).frame(width: s * 0.30, height: s * 0.34)
                    RoundedRectangle(cornerRadius: s * 0.06, style: .continuous).fill(Color(.sRGB, red: 0.42, green: 0.44, blue: 0.58)).frame(width: s * 0.20, height: s * 0.23)
                }
                .rotationEffect(.degrees(-24)).offset(x: -s * 0.22, y: -s * 0.24)
                ZStack {
                    RoundedRectangle(cornerRadius: s * 0.10, style: .continuous).fill(Color.white).frame(width: s * 0.30, height: s * 0.34)
                    RoundedRectangle(cornerRadius: s * 0.06, style: .continuous).fill(Color(.sRGB, red: 0.42, green: 0.44, blue: 0.58)).frame(width: s * 0.20, height: s * 0.23)
                }
                .rotationEffect(.degrees(24)).offset(x: s * 0.22, y: -s * 0.24)
                // Head
                Ellipse().fill(Color.white).frame(width: s * 0.84, height: s * 0.72).offset(y: s * 0.04)
                // Closed happy eyes
                HStack(spacing: s * 0.22) {
                    Capsule().fill(Color(.sRGB, red: 0.24, green: 0.26, blue: 0.36)).frame(width: s * 0.13, height: s * 0.035)
                        .rotationEffect(.degrees(8))
                    Capsule().fill(Color(.sRGB, red: 0.24, green: 0.26, blue: 0.36)).frame(width: s * 0.13, height: s * 0.035)
                        .rotationEffect(.degrees(-8))
                }
                .offset(y: s * 0.02)
                // Blush
                HStack(spacing: s * 0.38) {
                    Circle().fill(Color(.sRGB, red: 1.0, green: 0.62, blue: 0.66).opacity(0.75)).frame(width: s * 0.10, height: s * 0.07)
                    Circle().fill(Color(.sRGB, red: 1.0, green: 0.62, blue: 0.66).opacity(0.75)).frame(width: s * 0.10, height: s * 0.07)
                }
                .offset(y: s * 0.11)
                // Nose + mouth
                VStack(spacing: 0) {
                    Ellipse().fill(Color(.sRGB, red: 0.22, green: 0.24, blue: 0.34)).frame(width: s * 0.08, height: s * 0.055)
                    Path { p in
                        p.move(to: CGPoint(x: s * 0.0, y: 0))
                        p.addQuadCurve(to: CGPoint(x: s * 0.06, y: s * 0.04), control: CGPoint(x: s * 0.01, y: s * 0.06))
                        p.move(to: CGPoint(x: s * 0.0, y: 0))
                        p.addQuadCurve(to: CGPoint(x: -s * 0.06, y: s * 0.04), control: CGPoint(x: -s * 0.01, y: s * 0.06))
                    }
                    .stroke(Color(.sRGB, red: 0.22, green: 0.24, blue: 0.34), style: StrokeStyle(lineWidth: max(1.2, s * 0.022), lineCap: .round))
                    .frame(width: s * 0.14, height: s * 0.06)
                }
                .offset(y: s * 0.12)
            }
            .frame(width: s, height: s)
        }
    }
}

enum PrefsShortcutTarget: Equatable {
    case launcher, cycle
    case placement(Placement)
}

final class PrefsModel: ObservableObject {
    struct Feedback {
        var text: String
        var isError: Bool
    }

    @Published var shortcut: Shortcut
    @Published var autoRestore: Bool
    @Published var placements = PlacementSettings()
    @Published var unavailable: Set<String> = []
    @Published var launcherUnavailable = false
    @Published var cycleKey: Shortcut?
    @Published var cycleUnavailable = false
    @Published var delegated: [HotKeyAction: String] = [:]
    @Published var reference = ReferenceShortcuts.local()
    @Published private(set) var recording: PrefsShortcutTarget?
    @Published private(set) var feedback: Feedback?

    var shortcutDisplay: String { shortcut.display }
    var onApply: ((ControlProfile) -> String?)?
    var onRecordingChange: ((Bool) -> Void)?
    var onAutoRestoreChange: ((Bool) -> Void)?
    private var monitor: Any?
    private var resignationObserver: NSObjectProtocol?

    init(shortcut: Shortcut, autoRestore: Bool) {
        self.shortcut = shortcut
        self.autoRestore = autoRestore
    }

    deinit { stopRecording() }

    func setAutoRestore(_ value: Bool) {
        autoRestore = value
        onAutoRestoreChange?(value)
    }

    func startRecording(_ target: PrefsShortcutTarget) {
        guard recording == nil, let window = NSApp.keyWindow else { return }
        feedback = nil
        recording = target
        resignationObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: window, queue: .main
        ) { [weak self] _ in
            self?.stopRecording()
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self, weak window] event in
            guard let self, let window, window.isKeyWindow, event.window === window else { return event }
            if !event.isARepeat { self.record(event, for: target) }
            return nil
        }
        onRecordingChange?(true)
    }

    func stopRecording() {
        guard recording != nil else { return }
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        if let resignationObserver {
            NotificationCenter.default.removeObserver(resignationObserver)
            self.resignationObserver = nil
        }
        recording = nil
        feedback = nil
        onRecordingChange?(false)
    }

    func clearFeedback() {
        feedback = nil
    }

    func removeShortcut(for placement: Placement) {
        var settings = placements
        settings.setShortcut(nil, for: placement)
        report(apply(settings), success: "割り当てを解除しました。")
    }

    func resetShortcut(for target: PrefsShortcutTarget) {
        switch target {
        case .launcher:
            report(apply(placements, launcher: .defaultShortcut), success: "初期設定に戻しました。")
        case .cycle:
            report(apply(placements, cycle: reference.cycle), success: "切り替えキーを初期設定に戻しました。")
        case .placement(let placement):
            var settings = placements
            settings.setShortcut(reference.initialShortcut(for: placement), for: placement)
            report(apply(settings), success: "初期設定に戻しました。")
        }
    }

    func savePlacement(_ placement: CustomPlacement) -> String? {
        var settings = placements
        if let index = settings.custom.firstIndex(where: { $0.id == placement.id }) {
            settings.custom[index] = placement
        } else {
            settings.custom.append(placement)
        }
        let error = apply(settings)
        if error == nil { report(nil, success: "「\(placement.name)」を保存しました。") }
        return error
    }

    func deletePlacement(_ placement: CustomPlacement) {
        var settings = placements
        settings.removeCustom(id: placement.id)
        report(apply(settings), success: "「\(placement.name)」を削除しました。")
    }

    private func record(_ event: NSEvent, for target: PrefsShortcutTarget) {
        if event.keyCode == 53 {
            stopRecording()
            return
        }
        let candidate = HotKeyManager.shortcut(for: event)
        let error: String?
        switch target {
        case .launcher:
            error = apply(placements, launcher: candidate)
        case .cycle:
            error = apply(placements, cycle: candidate)
        case .placement(let placement):
            var settings = placements
            settings.setShortcut(candidate, for: placement)
            error = apply(settings)
        }
        if error == nil { stopRecording() }
        report(error, success: "\(candidate.display) に設定しました。")
    }

    private func apply(_ settings: PlacementSettings, launcher: Shortcut? = nil, cycle: Shortcut? = nil) -> String? {
        let profile = ControlProfile(launcher: launcher ?? shortcut, cycle: cycle ?? cycleKey, placements: settings)
        if let error = profile.error ?? onApply?(profile) { return error }
        shortcut = profile.launcher
        cycleKey = profile.cycle
        placements = settings
        return nil
    }

    private func report(_ error: String?, success: String) {
        feedback = Feedback(text: error ?? success, isError: error != nil)
    }
}

enum PrefsPage: String, CaseIterable {
    case general, permissions, keys, custom
    var title: String {
        switch self {
        case .general: return "設定"
        case .permissions: return "権限と使い方"
        case .keys: return "キー設定"
        case .custom: return "カスタム配置"
        }
    }
    var symbol: String {
        switch self {
        case .general: return "gearshape.fill"
        case .permissions: return "lock.shield"
        case .keys: return "keyboard"
        case .custom: return "rectangle.dashed"
        }
    }
}

struct PreferencesView: View {
    static let contentSize = NSSize(width: 720, height: 500)

    @ObservedObject var model: PrefsModel
    @AppStorage(ThumbnailSizePreference.key) private var thumbnailSize: ThumbnailLayout.SizeMode?
    @State private var page: PrefsPage = .general
    @State private var hoveredPage: PrefsPage?
    @State private var editedPlacement: CustomPlacement?
    @State private var deletedPlacement: CustomPlacement?
    @State private var trusted = WindowManager.isAccessibilityTrusted
    @State private var screenRecordingGranted = false
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            content
        }
        .frame(width: Self.contentSize.width, height: Self.contentSize.height)
        .background(MadoTheme.panelSolid)
        .sheet(item: $editedPlacement) { placement in
            CustomPlacementEditor(placement: placement, onSave: model.savePlacement)
        }
        .alert("配置を削除しますか？", isPresented: Binding(
            get: { deletedPlacement != nil },
            set: { if !$0 { deletedPlacement = nil } }
        ), presenting: deletedPlacement) { placement in
            Button("削除", role: .destructive) { model.deletePlacement(placement) }
            Button("キャンセル", role: .cancel) {}
        } message: { placement in
            Text("「\(placement.name)」と割り当てたショートカットを削除します。")
        }
        .onReceive(timer) { _ in
            let now = WindowManager.isAccessibilityTrusted
            if now != trusted { trusted = now }
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(LinearGradient(colors: [Color(.sRGB, red: 0.58, green: 0.52, blue: 0.98), Color(.sRGB, red: 1.0, green: 0.72, blue: 0.80)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    Image(systemName: "macwindow.on.rectangle")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(width: 30, height: 30)
                Text("Mado")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(MadoTheme.textPrimary)
            }
            .padding(.bottom, 12)

            ForEach(PrefsPage.allCases, id: \.self) { item in
                sidebarRow(item)
            }
            Spacer()
            HStack(spacing: 5) {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(MadoTheme.accent)
                Text("通信は更新機能のみ")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(MadoTheme.textTertiary)
            }
            .padding(.leading, 6)
        }
        .padding(14)
        .frame(width: 166, alignment: .leading)
        .background(MadoTheme.card.opacity(0.5))
    }

    private func sidebarRow(_ item: PrefsPage) -> some View {
        let selected = page == item
        return Button {
            guard page != item else { return }
            model.stopRecording()
            model.clearFeedback()
            page = item
        } label: {
            HStack(spacing: 8) {
                Image(systemName: item.symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 18)
                Text(item.title)
                    .font(.system(size: 12.5, weight: selected ? .semibold : .regular, design: .rounded))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
            }
            .foregroundStyle(selected ? MadoTheme.textPrimary : MadoTheme.textSecondary)
            .padding(.horizontal, 9).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(selected ? MadoTheme.rowSelected : (hoveredPage == item ? MadoTheme.rowHover : Color.clear)))
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { inside in hoveredPage = inside ? item : (hoveredPage == item ? nil : hoveredPage) }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(page.title)
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundStyle(MadoTheme.textPrimary)
                    .fixedSize(horizontal: true, vertical: false)
                Spacer()
                if page == .custom {
                    Button {
                        editedPlacement = CustomPlacement(name: "", x: 20, y: 15, width: 60, height: 70)
                    } label: {
                        Label("配置を追加", systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(MadoTheme.accent)
                }
            }
            switch page {
            case .general: generalPage
            case .permissions: permissionsPage
            case .keys: keysPage
            case .custom: customPage
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(MadoTheme.card.opacity(0.9)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(MadoTheme.hairline.opacity(0.7), lineWidth: 1))
    }

    private var generalPage: some View {
        VStack(alignment: .leading, spacing: 10) {
            thumbnailSizeCard
            card {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("モニター構成の変更時に自動復元")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(MadoTheme.textPrimary)
                        Text("画面構成が変わったとき、最後に保存した配置を適用します。特定できない窓は動かしません。")
                            .font(.system(size: 10.5, design: .rounded))
                            .foregroundStyle(MadoTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                    Toggle("", isOn: Binding(
                        get: { model.autoRestore },
                        set: { model.setAutoRestore($0) }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(MadoTheme.accent)
                }
            }
            card {
                VStack(alignment: .leading, spacing: 8) {
                    Label("現在の設定", systemImage: "sparkles")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(MadoTheme.textPrimary)
                    HStack {
                        Text("一覧を開くキー")
                            .font(.system(size: 11.5, design: .rounded))
                            .foregroundStyle(MadoTheme.textSecondary)
                        Spacer()
                        Text(model.shortcutDisplay)
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(MadoTheme.textPrimary)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(MadoTheme.keyCap))
                    }
                    HStack {
                        Text("アクセシビリティ")
                            .font(.system(size: 11.5, design: .rounded))
                            .foregroundStyle(MadoTheme.textSecondary)
                        Spacer()
                        Text(trusted ? "許可済み" : "未許可")
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(trusted ? MadoTheme.success : MadoTheme.danger)
                    }
                    HStack {
                        Text("自動復元")
                            .font(.system(size: 11.5, design: .rounded))
                            .foregroundStyle(MadoTheme.textSecondary)
                        Spacer()
                        Text(model.autoRestore ? "オン" : "オフ")
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(MadoTheme.textPrimary)
                    }
                }
            }
            Spacer(minLength: 0)
            privacyFooter
        }
    }

    private var thumbnailSizeCard: some View {
        card {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("サムネイルのサイズ")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(MadoTheme.textPrimary)
                    Spacer()
                    if thumbnailSize != nil {
                        Button("AltTabに合わせる") { thumbnailSize = nil }
                            .controlSize(.small)
                    }
                }
                .frame(minHeight: 20)
                Picker("サムネイルのサイズ", selection: Binding(
                    get: { thumbnailSize ?? ThumbnailSizePreference.inherited },
                    set: { thumbnailSize = $0 }
                )) {
                    Text("小").tag(ThumbnailLayout.SizeMode.small)
                    Text("中").tag(ThumbnailLayout.SizeMode.medium)
                    Text("大").tag(ThumbnailLayout.SizeMode.large)
                    Text("自動").tag(ThumbnailLayout.SizeMode.auto)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .controlSize(.large)
                .fixedSize()
                Text("「自動」では、すべての窓が一覧に収まるようにサイズを調整します。")
                    .font(.system(size: 11.5, design: .rounded))
                    .foregroundStyle(MadoTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var permissionsPage: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    accessibilityPermissionCard
                    if #available(macOS 14.0, *) {
                        screenRecordingPermissionCard
                    }
                    card {
                        VStack(alignment: .leading, spacing: 5) {
                            Label("使い方", systemImage: "keyboard")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(MadoTheme.textPrimary)
                            if let cycle = model.cycleKey {
                                tipLine("切り替え", "\(cycle.display) で選択、修飾キーを離して確定")
                            }
                            tipLine("一覧を開く", "メニューバーの窓アイコン、または \(model.shortcutDisplay)")
                            tipLine("選ぶ・決定", "検索、↑↓ で選択、Return で前面へ、Esc で中止")
                            tipLine("配置する", "右側の図形ボタン、または「キー設定」で割り当てたキー")
                            tipLine("取り消す", "⌘Z。直前の窓は「ウィンドウ」メニューから")
                        }
                    }
                }
            }
            privacyFooter
        }
    }

    private var accessibilityPermissionCard: some View {
        card {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: trusted ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(trusted ? MadoTheme.success : MadoTheme.danger)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(trusted ? "アクセシビリティは許可済みです" : "アクセシビリティの許可が必要です")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(MadoTheme.textPrimary)
                        Text("窓の一覧取得と、選んだ窓の移動・サイズ変更にのみ使用します。")
                            .font(.system(size: 10.5, design: .rounded))
                            .foregroundStyle(MadoTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                HStack(spacing: 8) {
                    Button {
                        AccessibilityPermissionGuide.shared.openSettings()
                        trusted = WindowManager.isAccessibilityTrusted
                    } label: {
                        Text(trusted ? "システム設定を開く…" : "許可する…")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .padding(.horizontal, 14).padding(.vertical, 7)
                            .background(Capsule().fill(MadoTheme.accent))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    Button {
                        trusted = WindowManager.isAccessibilityTrusted
                    } label: {
                        Text("再確認")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(Capsule().fill(MadoTheme.card))
                            .foregroundStyle(MadoTheme.textPrimary)
                            .overlay(Capsule().stroke(MadoTheme.hairline.opacity(0.7), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @available(macOS 14.0, *)
    private var screenRecordingPermissionCard: some View {
        card {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Label("画面収録（任意）", systemImage: "photo.on.rectangle")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(MadoTheme.textPrimary)
                        Text(screenRecordingGranted ? "許可済み" : "未許可")
                            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(screenRecordingGranted ? MadoTheme.success : MadoTheme.textSecondary)
                    }
                    Text("キーで窓を切り替えている間だけ、サムネイルを表示します。録画・保存・外部送信はしません。")
                        .font(.system(size: 10.5, design: .rounded))
                        .foregroundStyle(MadoTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button {
                    AccessibilityPermissionGuide.shared.openSettings(for: .screenRecording)
                } label: {
                    Text("システム設定を開く…")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .fixedSize()
                .accessibilityLabel("画面収録のシステム設定を開く")
            }
        }
        .onAppear(perform: refreshScreenRecordingPermission)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshScreenRecordingPermission()
        }
    }

    private func refreshScreenRecordingPermission() {
        screenRecordingGranted = CGPreflightScreenCaptureAccess()
    }

    private func tipLine(_ label: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Text(label)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(MadoTheme.accent)
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Capsule().fill(MadoTheme.accentSoft))
                .frame(width: 72, alignment: .leading)
            Text(text)
                .font(.system(size: 10.5, design: .rounded))
                .foregroundStyle(MadoTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var keysPage: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("切り替えキーを押すたびに次の窓へ進み、修飾キーを離すと確定します。Shift で逆順、Esc で中止できます。")
                .fixedSize(horizontal: false, vertical: true)
                .font(.system(size: 12))
                .foregroundStyle(MadoTheme.textSecondary)
            if model.recording != nil {
                Text("⌘・⌃・⌥ のいずれかを含むキーを押してください。Esc で中止できます。")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(MadoTheme.accent)
            }
            feedback
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    card {
                        VStack(spacing: 6) {
                            shortcutRow("窓を切り替える", shortcut: model.cycleKey, target: .cycle,
                                        defaultShortcut: model.reference.cycle, unavailable: model.cycleUnavailable)
                            Divider()
                            shortcutRow("配置・検索の一覧を開く", shortcut: model.shortcut, target: .launcher,
                                        defaultShortcut: .defaultShortcut, unavailable: model.launcherUnavailable)
                        }
                    }
                    card {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("ウィンドウの配置")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(MadoTheme.textPrimary)
                            ForEach(model.placements.placements) { placement in
                                Divider()
                                shortcutRow(placement.title, shortcut: model.placements.shortcut(for: placement),
                                            target: .placement(placement), defaultShortcut: model.reference.initialShortcut(for: placement),
                                            unavailable: model.unavailable.contains(placement.id))
                            }
                        }
                    }
                }
            }
        }
    }

    private func shortcutRow(_ title: String, shortcut: Shortcut?, target: PrefsShortcutTarget,
                             defaultShortcut: Shortcut?, unavailable: Bool = false) -> some View {
        let isRecording = model.recording == target
        let action: HotKeyAction
        switch target {
        case .cycle: action = .cycle(reverse: false)
        case .launcher: action = .launcher
        case .placement(let placement): action = .placement(placement.id)
        }
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(MadoTheme.textPrimary)
                    .lineLimit(1)
                    .help(title)
                if let owner = model.delegated[action] {
                    Text("\(owner) が使用中。終了すると Mado に切り替わります。")
                        .font(.system(size: 10))
                        .foregroundStyle(MadoTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if unavailable {
                    Label("キーを登録できません", systemImage: "exclamationmark.triangle")
                        .font(.system(size: 10))
                        .foregroundStyle(MadoTheme.danger)
                }
            }
            Spacer(minLength: 2)
            Text(isRecording ? "入力待ち…" : (shortcut?.display ?? "未設定"))
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(isRecording ? MadoTheme.accent : MadoTheme.textSecondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 6).fill(MadoTheme.keyCap))
            Button(isRecording ? "中止" : "変更…") {
                if isRecording {
                    model.stopRecording()
                } else {
                    model.startRecording(target)
                }
            }
            .disabled(model.recording != nil && !isRecording)
            .accessibilityLabel(isRecording ? "入力を中止" : "\(title)のキーを変更")
            if case .placement(let placement) = target {
                Button("解除") { model.removeShortcut(for: placement) }
                    .disabled(shortcut == nil || model.recording != nil)
                    .accessibilityLabel("\(title)のキーを解除")
            }
            if let defaultShortcut {
                Button("初期値に戻す") { model.resetShortcut(for: target) }
                    .disabled((shortcut == defaultShortcut && !unavailable) || model.recording != nil)
                    .accessibilityLabel("\(title)のキーを初期値に戻す")
                    .help(defaultShortcut.display)
            }
        }
        .controlSize(.small)
        .padding(.vertical, 3)
    }

    private var customPage: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("ウィンドウの位置とサイズを画面に対する割合で指定します。ショートカットは「キー設定」で割り当てられます。")
                .font(.system(size: 12))
                .foregroundStyle(MadoTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            feedback
            if model.placements.custom.isEmpty {
                card {
                    Label("「配置を追加」からよく使う位置とサイズを保存できます。", systemImage: "rectangle.dashed")
                        .font(.system(size: 12))
                        .foregroundStyle(MadoTheme.textSecondary)
                }
            } else {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(model.placements.custom) { placement in
                            card {
                                HStack(spacing: 12) {
                                    PlacementDiagram(rect: Placement.custom(placement).glyphRect)
                                        .frame(width: 48, height: 29)
                                        .accessibilityHidden(true)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(placement.name)
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(MadoTheme.textPrimary)
                                            .lineLimit(1)
                                            .help(placement.name)
                                        Text("左 \(placement.x)%・上 \(placement.y)%・幅 \(placement.width)%・高さ \(placement.height)%")
                                            .font(.system(size: 11))
                                            .foregroundStyle(MadoTheme.textSecondary)
                                    }
                                    Spacer(minLength: 0)
                                    Button("編集…") { editedPlacement = placement }
                                        .accessibilityLabel("\(placement.name)を編集")
                                    Button("削除…") { deletedPlacement = placement }
                                        .accessibilityLabel("\(placement.name)を削除")
                                }
                                .controlSize(.small)
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private var feedback: some View {
        if let feedback = model.feedback {
            Label(feedback.text, systemImage: feedback.isError ? "exclamationmark.triangle" : "checkmark.circle")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(feedback.isError ? MadoTheme.danger : MadoTheme.success)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var privacyFooter: some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark.shield.fill")
                .font(.system(size: 10.5))
                .foregroundStyle(MadoTheme.accent)
            Text("アップデートの確認と取得にのみ GitHub に接続します。ウィンドウの情報は端末内で処理します。")
                .font(.system(size: 10, design: .rounded))
                .foregroundStyle(MadoTheme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct PlacementDiagram: View {
    let rect: CGRect

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                Rectangle().fill(MadoTheme.keyCap)
                if !rect.isEmpty {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(MadoTheme.accent.opacity(0.24))
                        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(MadoTheme.accent))
                        .frame(width: geometry.size.width * rect.width, height: geometry.size.height * rect.height)
                        .offset(x: geometry.size.width * rect.minX, y: geometry.size.height * (1 - rect.maxY))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(MadoTheme.textSecondary.opacity(0.35)))
        }
    }
}

private struct CustomPlacementEditor: View {
    let placement: CustomPlacement
    let onSave: (CustomPlacement) -> String?
    @Environment(\.dismiss) private var dismiss
    @FocusState private var nameFocused: Bool
    @State private var name: String
    @State private var x: String
    @State private var y: String
    @State private var width: String
    @State private var height: String
    @State private var error: String?

    init(placement: CustomPlacement, onSave: @escaping (CustomPlacement) -> String?) {
        self.placement = placement
        self.onSave = onSave
        _name = State(initialValue: placement.name)
        _x = State(initialValue: String(placement.x))
        _y = State(initialValue: String(placement.y))
        _width = State(initialValue: String(placement.width))
        _height = State(initialValue: String(placement.height))
    }

    private var candidate: CustomPlacement? {
        guard let x = Int(x), let y = Int(y), let width = Int(width), let height = Int(height) else {
            return nil
        }
        return CustomPlacement(id: placement.id, name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                               x: x, y: y, width: width, height: height)
    }

    var body: some View {
        let candidate = candidate
        let rect = candidate.map { Placement.custom($0).glyphRect } ?? .zero
        VStack(alignment: .leading, spacing: 12) {
            Text(placement.name.isEmpty ? "配置を追加" : "配置を編集")
                .font(.system(size: 19, weight: .bold, design: .rounded))
            VStack(alignment: .leading, spacing: 4) {
                Text("配置名").font(.system(size: 12, weight: .medium))
                TextField("例：作業用", text: $name)
                    .focused($nameFocused)
                    .accessibilityLabel("配置名")
            }
            Text("左上を基準に、位置とサイズを整数の割合（%）で指定します。")
                .font(.system(size: 11))
                .foregroundStyle(MadoTheme.textSecondary)
            HStack(alignment: .center, spacing: 14) {
                VStack(spacing: 8) {
                    HStack {
                        percentageField("左から（X）", value: $x)
                        percentageField("上から（Y）", value: $y)
                    }
                    HStack {
                        percentageField("幅", value: $width)
                        percentageField("高さ", value: $height)
                    }
                }
                PlacementDiagram(rect: rect)
                    .frame(width: 156, height: 96)
                    .accessibilityLabel("配置イメージ")
            }
            if rect.isEmpty {
                Text("画面内に収まる位置と、1% 以上の幅・高さを入力してください。")
                    .font(.system(size: 11))
                    .foregroundStyle(MadoTheme.danger)
            }
            if let error {
                Text(error)
                    .font(.system(size: 11))
                    .foregroundStyle(MadoTheme.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("キャンセル") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("保存") {
                    guard let candidate else { return }
                    error = onSave(candidate)
                    if error == nil { dismiss() }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(candidate?.isValid != true)
            }
        }
        .foregroundStyle(MadoTheme.textPrimary)
        .padding(20)
        .frame(width: 470)
        .background(MadoTheme.panelSolid)
        .textFieldStyle(.roundedBorder)
        .onAppear { nameFocused = true }
    }

    private func percentageField(_ label: String, value: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.system(size: 11, weight: .medium))
            HStack(spacing: 4) {
                TextField("", text: value)
                    .multilineTextAlignment(.trailing)
                    .accessibilityLabel("\(label)の割合")
                Text("%")
                    .font(.system(size: 11))
                    .foregroundStyle(MadoTheme.textSecondary)
            }
        }
    }
}
