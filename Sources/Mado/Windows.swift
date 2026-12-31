import AppKit
import CoreGraphics
import SwiftUI
import MadoCore

struct OnboardingView: View {
    static let contentSize = NSSize(width: 540, height: 370)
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
        .frame(minWidth: Self.contentSize.width, minHeight: Self.contentSize.height)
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
                Image(nsImage: NSApp.applicationIconImage)
                    .renderingMode(.original)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 78, height: 78)
                    .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
                    .accessibilityHidden(true)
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

enum PrefsShortcutTarget: Equatable {
    case cycle
    case placement(Placement)
}

final class PrefsModel: ObservableObject {
    struct Feedback {
        var text: String
        var isError: Bool
    }

    @Published var autoRestore: Bool
    @Published var placements = PlacementSettings()
    @Published var unavailable: Set<String> = []
    @Published var cycleKey: Shortcut?
    @Published var cycleUnavailable = false
    @Published private(set) var recording: PrefsShortcutTarget?
    @Published private(set) var feedback: Feedback?

    var onApply: ((ControlProfile) -> String?)?
    var onRecordingChange: ((Bool) -> Void)?
    var onRepeatResizeChange: (() -> Void)?
    var onAutoRestoreChange: ((Bool) -> Void)?
    private var monitor: Any?
    private var resignationObserver: NSObjectProtocol?

    init(autoRestore: Bool) {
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
        case .cycle:
            report(apply(placements, cycle: ControlProfile.defaultCycle), success: "切り替えキーを初期設定に戻しました。")
        case .placement(let placement):
            var settings = placements
            settings.resetShortcut(for: placement)
            report(apply(settings), success: "初期設定に戻しました。")
        }
    }

    func saveSteps(_ steps: [PlacementStep], for placement: Placement) -> String? {
        var settings = placements
        settings.setSteps(steps, for: placement)
        return apply(settings)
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
        case .cycle:
            error = apply(placements, cycle: candidate)
        case .placement(let placement):
            var settings = placements
            settings.setShortcut(candidate, for: placement)
            error = apply(settings)
        }
        if error == nil { stopRecording() }
        report(error, success: "\(candidate.readableDisplay) に設定しました。")
    }

    private func apply(_ settings: PlacementSettings, cycle: Shortcut? = nil) -> String? {
        let profile = ControlProfile(cycle: cycle ?? cycleKey, placements: settings)
        if let error = profile.error ?? onApply?(profile) { return error }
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
        case .permissions: return "権限"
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

private struct SidebarRow: View {
    let item: PrefsPage
    let selected: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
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
                .fill(selected ? MadoTheme.rowSelected : (hovered ? MadoTheme.rowHover : Color.clear)))
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}

// Only the preview subscribes to pointer movement. The shortcut list does not need to reflow.
private final class PlacementPreviewState: ObservableObject {
    @Published var hovered: Placement?
}

private struct PlacementPreview: View {
    @ObservedObject var preview: PlacementPreviewState
    let recording: PrefsShortcutTarget?

    var body: some View {
        let placement: Placement?
        if case .placement(let target) = recording {
            placement = target
        } else {
            placement = preview.hovered
        }
        return VStack(spacing: 7) {
            MiniDesktop(rect: placement?.glyphRect ?? CGRect(x: 0.2, y: 0.2, width: 0.6, height: 0.6),
                        isPlacementPreview: placement != nil)
                .frame(height: 88)
                .accessibilityHidden(true)
            Text(placement?.title ?? "配置プレビュー")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(MadoTheme.textSecondary)
                .lineLimit(1)
        }
    }
}

/// Keep each key intact, wrapping long combinations at key boundaries.
private struct KeycapLayout: Layout {
    private let spacing: CGFloat = 4

    private func rows(_ subviews: Subviews, width: CGFloat) -> [[Int]] {
        var lines = [[Int]]()
        var used: CGFloat = 0
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            if lines.isEmpty || used + spacing + size.width > width {
                lines.append([index])
                used = size.width
            } else {
                lines[lines.count - 1].append(index)
                used += spacing + size.width
            }
        }
        return lines
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let ideal = sizes.reduce(0) { $0 + $1.width + spacing } - spacing
        let width = max(sizes.map(\.width).max() ?? 0, min(proposal.width ?? ideal, ideal))
        let height = rows(subviews, width: width).reduce(CGFloat.zero) { height, row in
            height + (row.map { sizes[$0].height }.max() ?? 0) + spacing
        }
        return CGSize(width: width, height: max(0, height - spacing))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(subviews, width: bounds.width) {
            let height = row.map { subviews[$0].sizeThatFits(.unspecified).height }.max() ?? 0
            var x = bounds.maxX
            for index in row.reversed() {
                subviews[index].place(at: CGPoint(x: x, y: y + height / 2), anchor: .trailing, proposal: .unspecified)
                x -= subviews[index].sizeThatFits(.unspecified).width + spacing
            }
            y += height + spacing
        }
    }
}

struct PreferencesView: View {
    static let contentSize = NSSize(width: 720, height: 500)

    @ObservedObject var model: PrefsModel
    @AppStorage(ThumbnailSizePreference.key) private var thumbnailSize = ThumbnailSizePreference.defaultSize
    @AppStorage(PlacementSettings.repeatResizeKey) private var repeatResize = PlacementSettings.defaultRepeatResize
    @AppStorage(PlacementInterval.key) private var repeatInterval = PlacementInterval.unlimited
    @State private var editingRepeat: Placement?
    @State private var page: PrefsPage = .keys
    @State private var preview = PlacementPreviewState()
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
        .frame(minWidth: 640, minHeight: 400)
        .background(MadoTheme.panelSolid)
        .sheet(item: $editingRepeat) { placement in
            PlacementRepeatEditor(placement: placement, settings: model.placements) {
                model.saveSteps($0, for: placement)
            }
        }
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
            guard page == .general || page == .permissions else { return }
            let now = WindowManager.isAccessibilityTrusted
            if now != trusted { trusted = now }
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image(nsImage: NSApp.applicationIconImage)
                    .renderingMode(.original)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 36, height: 36)
                    .accessibilityHidden(true)
                Text("Mado")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(MadoTheme.textPrimary)
            }
            .padding(.bottom, 12)

            ForEach(PrefsPage.allCases, id: \.self) { item in
                SidebarRow(item: item, selected: page == item) { selectPage(item) }
            }
            Spacer()
            if page == .keys {
                PlacementPreview(preview: preview, recording: model.recording)
                Spacer()
            }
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

    private func selectPage(_ item: PrefsPage) {
        guard page != item else { return }
        model.stopRecording()
        model.clearFeedback()
        preview.hovered = nil
        if item == .general || item == .permissions { trusted = WindowManager.isAccessibilityTrusted }
        page = item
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
            case .general: ScrollView { generalPage }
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
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label("ショートカット", systemImage: "keyboard")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(MadoTheme.textPrimary)
                        Spacer()
                        Button("配置のキー設定…") { selectPage(.keys) }
                            .controlSize(.small)
                    }
                    cycleShortcutRow
                    recordingPrompt
                    feedback
                }
            }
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
            HStack {
                Text("アクセシビリティ")
                    .foregroundStyle(MadoTheme.textSecondary)
                Spacer()
                Text(trusted ? "許可済み" : "未許可")
                    .foregroundStyle(trusted ? MadoTheme.success : MadoTheme.danger)
            }
            .font(.system(size: 12, weight: .medium, design: .rounded))
            .padding(.horizontal, 12)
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
                    if thumbnailSize != ThumbnailSizePreference.defaultSize {
                        Button("初期値に戻す") { thumbnailSize = ThumbnailSizePreference.defaultSize }
                            .controlSize(.small)
                    }
                }
                .frame(minHeight: 20)
                Picker("サムネイルのサイズ", selection: $thumbnailSize) {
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

    private var cycleShortcutRow: some View {
        shortcutRow("窓を切り替える", shortcut: model.cycleKey, target: .cycle,
                    defaultShortcut: ControlProfile.defaultCycle, unavailable: model.cycleUnavailable)
    }

    @ViewBuilder private var recordingPrompt: some View {
        if model.recording != nil {
            Text("⌘ Command・⌃ Control・⌥ Option のいずれかと一緒にキーを押してください。Esc で中止できます。")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(MadoTheme.accent)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var keysPage: some View {
        VStack(alignment: .leading, spacing: 10) {
            if model.recording == nil {
                Text("切り替えは ⇧ Shift で逆順になり、修飾キーを離すと確定します。")
                    .fixedSize(horizontal: false, vertical: true)
                    .font(.system(size: 12))
                    .foregroundStyle(MadoTheme.textSecondary)
            } else {
                recordingPrompt
                    .frame(minHeight: 30, alignment: .leading)
            }
            feedback
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    card {
                        cycleShortcutRow
                    }
                    card {
                        LazyVStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text("ウィンドウの配置")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(MadoTheme.textPrimary)
                                Spacer()
                                Text("配置名の下の青い文字から順番を編集")
                                    .font(.system(size: 11))
                                    .foregroundStyle(MadoTheme.textSecondary)
                            }
                            HStack {
                                Toggle("連続操作", isOn: $repeatResize)
                                    .toggleStyle(.switch)
                                    .tint(MadoTheme.accent)
                                Spacer()
                                Picker("キーの間隔", selection: $repeatInterval) {
                                    ForEach(PlacementInterval.allCases, id: \.self) { interval in
                                        Text(interval.title).tag(interval)
                                    }
                                }
                                .fixedSize()
                                .disabled(!repeatResize)
                            }
                            .controlSize(.small)
                            .padding(.vertical, 4)
                            .onChange(of: repeatResize) { _ in model.onRepeatResizeChange?() }
                            .onChange(of: repeatInterval) { _ in model.onRepeatResizeChange?() }
                            ForEach(model.placements.placements) { placement in
                                VStack(spacing: 5) {
                                    Divider()
                                    shortcutRow(placement.title, shortcut: model.placements.shortcut(for: placement),
                                                target: .placement(placement), defaultShortcut: placement.defaultShortcut,
                                                unavailable: model.unavailable.contains(placement.id))
                                }
                                .contentShape(Rectangle())
                                .onHover { inside in
                                    if inside { preview.hovered = placement }
                                    else if preview.hovered == placement { preview.hovered = nil }
                                }
                                .onDisappear {
                                    if preview.hovered == placement { preview.hovered = nil }
                                }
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
        let toggleRecording = {
            if isRecording { model.stopRecording() }
            else { model.startRecording(target) }
        }
        let name = HStack(spacing: 8) {
            if case .placement(let placement) = target {
                Button(action: toggleRecording) {
                    LayoutGlyph(placement: placement, highlighted: isRecording)
                        .frame(width: 48, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(model.recording != nil && !isRecording)
                .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(MadoTheme.textPrimary)
                    .lineLimit(1)
                    .help(title)
                if case .placement(let placement) = target {
                    let summary = model.placements.repeatSummary(for: placement)
                    Button {
                        editingRepeat = placement
                    } label: {
                        HStack(spacing: 3) {
                            Text(summary).lineLimit(1)
                            Image(systemName: "chevron.right").font(.system(size: 9))
                        }
                        .font(.system(size: 11))
                        .foregroundStyle(MadoTheme.accent)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(model.recording != nil)
                    .help("連続操作を編集（\(summary)）")
                    .accessibilityLabel("「\(title)」の連続操作を編集")
                    .accessibilityValue(summary)
                }
                if unavailable {
                    Label("キーを登録できません", systemImage: "exclamationmark.triangle")
                        .font(.system(size: 11))
                        .foregroundStyle(MadoTheme.danger)
                }
            }
        }
        let editor = Button(action: toggleRecording) {
            KeycapLayout {
                if isRecording {
                    Text("入力待ち…")
                } else if let shortcut {
                    ForEach(shortcut.keyNames, id: \.self) { key in
                        Text(verbatim: key)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 4)
                            .background(RoundedRectangle(cornerRadius: 6).fill(MadoTheme.keyCap))
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(MadoTheme.textTertiary.opacity(0.35)))
                    }
                } else {
                    Text("未設定").foregroundStyle(MadoTheme.textSecondary)
                }
                Text(isRecording ? "中止" : "変更…")
                    .foregroundStyle(MadoTheme.accent)
                    .padding(.leading, 4)
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(MadoTheme.textPrimary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(model.recording != nil && !isRecording)
        .accessibilityLabel(isRecording ? "入力を中止" : "「\(title)」のキーを変更")
        .accessibilityValue(isRecording ? "入力待ち" : shortcut?.readableDisplay ?? "未設定")

        let actions = HStack(spacing: 6) {
            if case .placement(let placement) = target {
                Button("解除") { model.removeShortcut(for: placement) }
                    .disabled(shortcut == nil || model.recording != nil)
                    .accessibilityLabel("\(title)のキーを解除")
            }
            if page == .keys, let defaultShortcut {
                Button {
                    model.resetShortcut(for: target)
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                }
                .disabled((shortcut == defaultShortcut && !unavailable) || model.recording != nil)
                .accessibilityLabel("「\(title)」のキーを初期値に戻す")
                .help("初期値に戻す（\(defaultShortcut.readableDisplay)）")
            }
        }
        .controlSize(.small)
        .fixedSize()

        return HStack(spacing: 5) {
            name.frame(width: 162, alignment: .leading)
            Spacer(minLength: 0)
            editor.layoutPriority(1)
            actions
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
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

struct PlacementDiagram: View {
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
