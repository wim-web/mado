import SwiftUI
import MadoCore

private extension PlacementStep {
    func title(in settings: PlacementSettings, for source: Placement) -> String {
        switch self {
        case .oneThird: return "1/3"
        case .twoThirds: return "2/3"
        case .percent(let percentage): return "\(percentage)%"
        case .placement: return resolve(for: source, in: settings)?.title ?? "未設定"
        }
    }
}

extension PlacementSettings {
    func repeatSummary(for placement: Placement) -> String {
        let steps = steps(for: placement)
        guard !steps.isEmpty else { return "毎回同じ" }
        let hasNamedStep = steps.contains { step in
            if case .placement = step { return true }
            return false
        }
        guard case .builtIn(let kind) = placement, placement.repeatAxis != nil,
              steps.count <= 2, !hasNamedStep else {
            return "\(steps.count + 1) 段階"
        }
        let first: String
        switch kind {
        case .left60, .right60: first = "60%"
        case .left40, .right40: first = "40%"
        default: first = "1/2"
        }
        return ([first] + steps.map { $0.title(in: self, for: placement) }).joined(separator: "→")
    }
}

struct PlacementRepeatEditor: View {
    let placement: Placement
    let settings: PlacementSettings
    let onSave: ([PlacementStep]) -> String?
    @Environment(\.dismiss) private var dismiss
    @State private var steps: [PlacementStep]
    @State private var error: String?

    init(placement: Placement, settings: PlacementSettings, onSave: @escaping ([PlacementStep]) -> String?) {
        self.placement = placement
        self.settings = settings
        self.onSave = onSave
        _steps = State(initialValue: settings.steps(for: placement))
    }

    private var dimension: String {
        placement.repeatAxis == .top || placement.repeatAxis == .bottom ? "高さ" : "幅"
    }

    private var previewFrames: [CGRect] {
        let screen = CGRect(x: 0, y: 0, width: 1800, height: 1200)
        var current = placement.frame(visibleFrame: screen, currentFrame: CGRect(x: 360, y: 240, width: 1080, height: 720))
        var frames = [current]
        for step in steps {
            current = step.frame(for: placement, in: settings, visibleFrame: screen, currentFrame: current) ?? current
            frames.append(current)
        }
        return frames.map {
            CGRect(x: $0.minX / screen.width, y: $0.minY / screen.height,
                   width: $0.width / screen.width, height: $0.height / screen.height)
        }
    }

    private var hasInvalidPercentage: Bool {
        steps.contains { step in
            guard case .percent(let value) = step else { return false }
            return !(1...100).contains(value)
        }
    }

    var body: some View {
        let frames = previewFrames
        VStack(alignment: .leading, spacing: 14) {
            Text("「\(placement.title)」の連続操作")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .lineLimit(1)
            Text("2回目以降の配置を選びます。最後まで進むと1回目に戻ります。")
                .font(.system(size: 12))
                .foregroundStyle(MadoTheme.textSecondary)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 8) {
                        HStack(spacing: 12) {
                            stepLabel(0, frames: frames)
                            Text(placement.title).lineLimit(1)
                            Spacer()
                            Text("最初の配置").foregroundStyle(MadoTheme.textSecondary)
                        }
                        .padding(10)
                        .background(MadoTheme.card, in: RoundedRectangle(cornerRadius: 10))

                        ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                            HStack(spacing: 10) {
                                stepLabel(index + 1, frames: frames)
                                Menu {
                                    options { if steps.indices.contains(index) { steps[index] = $0 } }
                                } label: {
                                    if case .percent = step {
                                        Text(verbatim: dimension + "（%）")
                                    } else {
                                        Text(step.title(in: settings, for: placement)).lineLimit(1)
                                    }
                                }
                                .frame(width: 112, alignment: .leading)
                                .accessibilityLabel("\(index + 2)回目の配置")
                                if case .percent(let percentage) = step {
                                    HStack(spacing: 4) {
                                        TextField("", text: Binding(
                                            get: { percentage == 0 ? "" : String(percentage) },
                                            set: { text in
                                                guard steps.indices.contains(index) else { return }
                                                if text.isEmpty {
                                                    steps[index] = .percent(0)
                                                } else if let value = Int(text) {
                                                    steps[index] = .percent(value)
                                                }
                                            }
                                        ))
                                        .textFieldStyle(.roundedBorder)
                                        .multilineTextAlignment(.trailing)
                                        .frame(width: 42)
                                        .accessibilityLabel("\(index + 2)回目の\(dimension)の割合")
                                        Stepper(dimension, value: Binding(
                                            get: { min(100, max(1, percentage)) },
                                            set: { if steps.indices.contains(index) { steps[index] = .percent($0) } }
                                        ), in: 1...100)
                                        .labelsHidden()
                                    }
                                }
                                Spacer(minLength: 0)
                                Button { steps.swapAt(index, index - 1) } label: { Image(systemName: "arrow.up") }
                                    .disabled(index == 0)
                                    .help("前に移動")
                                Button { steps.swapAt(index, index + 1) } label: { Image(systemName: "arrow.down") }
                                    .disabled(index == steps.count - 1)
                                    .help("後ろに移動")
                                Button { steps.remove(at: index) } label: { Image(systemName: "minus.circle") }
                                    .help("この段階を削除")
                            }
                            .padding(10)
                            .background(MadoTheme.card, in: RoundedRectangle(cornerRadius: 10))
                            .id(index)
                        }
                        if steps.isEmpty {
                            Text("何度押しても1回目と同じ操作をします。")
                                .foregroundStyle(MadoTheme.textSecondary)
                                .padding(10)
                        }
                    }
                }
                .frame(height: 216)
                HStack {
                    Menu {
                        options { steps.append($0) }
                    } label: {
                        Label("配置を追加", systemImage: "plus")
                    }
                    .fixedSize()
                    Button("毎回同じにする") { steps = [] }.disabled(steps.isEmpty)
                    Spacer()
                    Button("初期値に戻す") { steps = placement.defaultSteps }
                        .disabled(steps == placement.defaultSteps)
                }
                .onChange(of: steps.count) { count in
                    if count > 0 { proxy.scrollTo(count - 1, anchor: .bottom) }
                }
            }
            if hasInvalidPercentage {
                Text("割合を 1〜100% で入力してください。").foregroundStyle(MadoTheme.danger)
            } else if let error {
                Text(error).foregroundStyle(MadoTheme.danger)
            }
            Divider()
            HStack {
                Spacer()
                Button("キャンセル") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("保存") {
                    error = onSave(steps)
                    if error == nil { dismiss() }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(hasInvalidPercentage)
            }
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(MadoTheme.textPrimary)
        .padding(20)
        .frame(width: 548)
        .background(MadoTheme.panelSolid)
    }

    @ViewBuilder private func stepLabel(_ index: Int, frames: [CGRect]) -> some View {
        Text("\(index + 1)回目").frame(width: 42)
        PlacementDiagram(rect: frames[index])
            .frame(width: 58, height: 38)
            .accessibilityHidden(true)
    }

    @ViewBuilder private func options(select: @escaping (PlacementStep) -> Void) -> some View {
        if placement.repeatAxis != nil {
            Button("\(dimension)を指定…") { select(.percent(60)) }
            Button("\(dimension) 1/3") { select(.oneThird) }
            Button("\(dimension) 2/3") { select(.twoThirds) }
            Divider()
        }
        ForEach(settings.placements.filter { $0.id != placement.id }) { other in
            Button(other.title) { select(.placement(other.id)) }
        }
    }
}
