import AppKit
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
                           "窓の一覧取得と配置にのみ使用します。外部へ送信しません。プレビューだけ画面収録を使います。")
                    .padding(11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(MadoTheme.card.opacity(0.9)))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(MadoTheme.hairline.opacity(0.7), lineWidth: 1))

                VStack(alignment: .leading, spacing: 5) {
                    Label("使い方", systemImage: "keyboard")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(MadoTheme.textPrimary)
                    tipRow("一覧を開く", "メニューバーの窓アイコン、または ⌥⌘K")
                    tipRow("選ぶ・決定", "検索、↑↓ で選択、Return で前面へ、Esc で中止")
                    tipRow("配置する", "右側の図形ボタン、または ⌥←→↑↓ など")
                    tipRow("取り消す", "⌘Z。直前の窓は「ウィンドウ」メニューから")
                    tipRow("予約キー", "⌃Tab と ⌃⌘矢印は初期状態では使用しません")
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
                            WindowManager.requestAccessibilityPrompt()
                            WindowManager.openAccessibilitySettings()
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

final class PrefsModel: ObservableObject {
    @Published var shortcutDisplay: String
    @Published var autoRestore: Bool
    @Published var isRecording: Bool = false
    @Published var message: String = ""
    @Published var messageIsError: Bool = false

    var shortcut: Shortcut
    var onTryShortcut: ((Shortcut) -> String?)?
    var onAutoRestoreChange: ((Bool) -> Void)?
    private var monitor: Any?

    init(shortcut: Shortcut, autoRestore: Bool) {
        self.shortcut = shortcut
        self.shortcutDisplay = shortcut.display
        self.autoRestore = autoRestore
    }

    deinit { stopRecording() }

    func setAutoRestore(_ value: Bool) {
        autoRestore = value
        onAutoRestoreChange?(value)
    }

    func startRecording() {
        stopRecording()
        isRecording = true
        message = "キーを押してください（Esc で中止）"
        messageIsError = false
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self else { return event }
            return self.handle(event) ? nil : event
        }
    }

    func stopRecording() {
        if let m = monitor {
            NSEvent.removeMonitor(m)
            monitor = nil
        }
        isRecording = false
    }

    private func keyName(_ event: NSEvent) -> String {
        switch event.keyCode {
        case 48: return "⇥"
        case 36: return "↩"
        case 49: return "Space"
        case 51: return "⌫"
        case 53: return "⎋"
        case 123: return "←"
        case 124: return "→"
        case 125: return "↓"
        case 126: return "↑"
        default: return (event.charactersIgnoringModifiers ?? "?").uppercased()
        }
    }

    private func handle(_ event: NSEvent) -> Bool {
        if event.keyCode == 53 {
            stopRecording()
            message = "変更をキャンセルしました"
            messageIsError = false
            return true
        }
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        var mods: UInt32 = 0
        if flags.contains(.command) { mods |= Shortcut.cmd }
        if flags.contains(.shift) { mods |= Shortcut.shift }
        if flags.contains(.option) { mods |= Shortcut.option }
        if flags.contains(.control) { mods |= Shortcut.control }
        let candidate = Shortcut(keyCode: UInt32(event.keyCode), modifiers: mods,
                                 display: Shortcut.displayString(modifiers: mods, key: keyName(event)))
        if mods & (Shortcut.cmd | Shortcut.control | Shortcut.option) == 0 {
            message = "⌘・⌃・⌥ のいずれかを含めてください"
            messageIsError = true
            return true
        }
        if candidate.conflictsWithReserved {
            message = "⌃Tab と ⌃⌘矢印は既存の操作を優先するため使用できません"
            messageIsError = true
            return true
        }
        if let error = onTryShortcut?(candidate) {
            message = error
            messageIsError = true
            return true
        }
        shortcut = candidate
        shortcutDisplay = candidate.display
        stopRecording()
        message = "\(candidate.display) に設定しました"
        messageIsError = false
        return true
    }
}

enum PrefsPage: String, CaseIterable {
    case general, permissions, keys
    var title: String {
        switch self {
        case .general: return "設定"
        case .permissions: return "権限と使い方"
        case .keys: return "キー設定"
        }
    }
    var symbol: String {
        switch self {
        case .general: return "gearshape.fill"
        case .permissions: return "lock.shield"
        case .keys: return "keyboard"
        }
    }
}

struct PreferencesView: View {
    @ObservedObject var model: PrefsModel
    @State private var page: PrefsPage = .general
    @State private var hoveredPage: PrefsPage?
    @State private var trusted = WindowManager.isAccessibilityTrusted
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            content
        }
        .frame(width: 560, height: 390)
        .background(MadoTheme.panelSolid)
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
                if page == .permissions {
                    Text(trusted ? "許可済み" : "未許可")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(trusted ? MadoTheme.success : MadoTheme.danger)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Capsule().fill((trusted ? MadoTheme.success : MadoTheme.danger).opacity(0.14)))
                }
            }
            switch page {
            case .general: generalPage
            case .permissions: permissionsPage
            case .keys: keysPage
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

    private var permissionsPage: some View {
        VStack(alignment: .leading, spacing: 10) {
            card {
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
            }
            card {
                VStack(alignment: .leading, spacing: 5) {
                    Label("使い方", systemImage: "keyboard")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(MadoTheme.textPrimary)
                    tipLine("一覧を開く", "メニューバーの窓アイコン、または \(model.shortcutDisplay)")
                    tipLine("選ぶ・決定", "検索、↑↓ で選択、Return で前面へ、Esc で中止")
                    tipLine("配置する", "右側の図形ボタン、または ⌥←→↑↓ など")
                    tipLine("取り消す", "⌘Z。直前の窓は「ウィンドウ」メニューから")
                }
            }
            HStack(spacing: 8) {
                Button {
                    WindowManager.requestAccessibilityPrompt()
                    WindowManager.openAccessibilitySettings()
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
                Spacer()
            }
            Spacer(minLength: 0)
            privacyFooter
        }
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
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 10) {
                card {
                    VStack(alignment: .leading, spacing: 9) {
                        HStack(alignment: .center, spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("グローバルショートカット")
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                                    .foregroundStyle(MadoTheme.textPrimary)
                                Text("ウィンドウ一覧を開くキー")
                                    .font(.system(size: 10.5, design: .rounded))
                                    .foregroundStyle(MadoTheme.textSecondary)
                            }
                            Spacer(minLength: 4)
                            Text(model.isRecording ? "入力待ち…" : model.shortcutDisplay)
                                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                                .foregroundStyle(model.isRecording ? MadoTheme.accent : MadoTheme.textPrimary)
                                .padding(.horizontal, 9).padding(.vertical, 5)
                                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(MadoTheme.card))
                                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(model.isRecording ? MadoTheme.accent : MadoTheme.hairline.opacity(0.7), lineWidth: 1))
                            if model.isRecording {
                                Button {
                                    model.stopRecording()
                                    model.message = "変更をキャンセルしました"
                                    model.messageIsError = false
                                } label: {
                                    Text("中止").font(.system(size: 11, weight: .semibold, design: .rounded))
                                        .padding(.horizontal, 10).padding(.vertical, 5)
                                        .background(Capsule().fill(MadoTheme.card))
                                        .foregroundStyle(MadoTheme.textPrimary)
                                }
                                .buttonStyle(.plain)
                            } else {
                                Button {
                                    model.startRecording()
                                } label: {
                                    Text("変更…").font(.system(size: 11, weight: .semibold, design: .rounded))
                                        .padding(.horizontal, 11).padding(.vertical, 5)
                                        .background(Capsule().fill(MadoTheme.accent))
                                        .foregroundStyle(.white)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        if !model.message.isEmpty {
                            Text(model.message)
                                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                                .foregroundStyle(model.messageIsError ? MadoTheme.danger : MadoTheme.success)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Text("⌃Tab と ⌃⌘矢印は予約済みです。衝突する組み合わせは登録時に検出します。")
                            .font(.system(size: 10, design: .rounded))
                            .foregroundStyle(MadoTheme.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                card {
                    VStack(alignment: .leading, spacing: 7) {
                        Text("キー早見")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(MadoTheme.textPrimary)
                        keyRefRow("一覧を開く", model.shortcutDisplay)
                        keyRefRow("選択・決定", "↑↓ ・ Return ・ Esc")
                        keyRefRow("左右・上下半分", "⌥← ⌥→ ⌥↑ ⌥↓")
                        keyRefRow("60 / 40 配置", "⌃⌥1 ・ ⌃⌥2 ・ ⌃⌥3 ・ ⌃⌥4")
                        keyRefRow("最大化・中央", "⌃⌥M ・ ⌃⌥C")
                        keyRefRow("入れ替え・フォーカス", "⌃⌥X ・ ⌃⌥F")
                        keyRefRow("取り消す", "⌘Z ・ ⌃⌥U")
                    }
                }
            }
        }
    }

    private func keyRefRow(_ label: String, _ keys: String) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 10.5, design: .rounded))
                .foregroundStyle(MadoTheme.textSecondary)
            Spacer(minLength: 6)
            Text(keys)
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(MadoTheme.textPrimary)
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(MadoTheme.keyCap))
                .fixedSize(horizontal: true, vertical: false)
        }
    }

    private var privacyFooter: some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark.shield.fill")
                .font(.system(size: 10.5))
                .foregroundStyle(MadoTheme.accent)
            Text("アップデートの確認と取得にのみ GitHub に接続します。ウィンドウのタイトルと画像は端末内で処理します。")
                .font(.system(size: 10, design: .rounded))
                .foregroundStyle(MadoTheme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
