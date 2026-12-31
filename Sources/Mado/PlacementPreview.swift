import SwiftUI
import MadoCore

struct LayoutGlyph: View {
    let placement: Placement
    var highlighted: Bool = false

    var body: some View {
        GeometryReader { geo in
            let inset: CGFloat = 3
            let w = max(1, geo.size.width - inset * 2)
            let h = max(1, geo.size.height - inset * 2)
            let r = placement.glyphRect
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(MadoTheme.rowSelected)
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(highlighted ? MadoTheme.accent : MadoTheme.accent.opacity(0.82))
                    .frame(width: w * r.width, height: h * r.height)
                    .offset(x: inset + w * r.minX, y: inset + h * (1 - r.minY - r.height))
                    .animation(.easeOut(duration: 0.12), value: highlighted)
            }
        }
    }
}

struct MiniDesktop: View {
    let rect: CGRect
    let isPlacementPreview: Bool

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let inset: CGFloat = 5
            let diagramWidth = max(1, size.width - inset * 2)
            let diagramHeight = max(1, size.height - inset * 2)
            let windowWidth = max(1, diagramWidth * rect.width)
            let windowHeight = max(1, diagramHeight * rect.height)
            ZStack {
                // Wallpaper
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(LinearGradient(colors: [MadoTheme.skyTop, MadoTheme.skyBottom], startPoint: .topLeading, endPoint: .bottomTrailing))
                // Soft clouds
                cloud(width: size.width * 0.30).position(x: size.width * 0.22, y: size.height * 0.28)
                cloud(width: size.width * 0.22).position(x: size.width * 0.78, y: size.height * 0.66)
                cloud(width: size.width * 0.16).position(x: size.width * 0.62, y: size.height * 0.20)
                // Miniature window
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.white.opacity(0.92))
                    .overlay(alignment: .topLeading) {
                        if windowWidth >= 25, windowHeight >= 12 {
                            HStack(spacing: 2.5) {
                                Circle().fill(Color(.sRGB, red: 1.0, green: 0.42, blue: 0.38)).frame(width: 4, height: 4)
                                Circle().fill(Color(.sRGB, red: 1.0, green: 0.76, blue: 0.25)).frame(width: 4, height: 4)
                                Circle().fill(Color(.sRGB, red: 0.30, green: 0.80, blue: 0.38)).frame(width: 4, height: 4)
                            }
                            .padding(4)
                        }
                    }
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .stroke(isPlacementPreview ? MadoTheme.accent : Color.white.opacity(0.6), lineWidth: isPlacementPreview ? 1.6 : 1)
                    )
                    .shadow(color: Color.black.opacity(0.18), radius: 4, y: 2)
                    .frame(width: windowWidth, height: windowHeight)
                    .position(x: inset + rect.midX * diagramWidth, y: inset + (1 - rect.midY) * diagramHeight)
                    .animation(.spring(response: 0.28, dampingFraction: 0.78), value: rect)
                // Little desktop dock dot
                Capsule()
                    .fill(Color.white.opacity(0.55))
                    .frame(width: size.width * 0.22, height: 4)
                    .position(x: size.width * 0.5, y: size.height - 7)
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.55), lineWidth: 1))
            .shadow(color: Color.black.opacity(0.10), radius: 6, y: 3)
        }
    }

    private func cloud(width: CGFloat) -> some View {
        ZStack {
            Capsule().fill(Color.white.opacity(0.42)).frame(width: width, height: width * 0.26)
            Circle().fill(Color.white.opacity(0.42)).frame(width: width * 0.42, height: width * 0.42).offset(x: -width * 0.12, y: -width * 0.10)
            Circle().fill(Color.white.opacity(0.42)).frame(width: width * 0.32, height: width * 0.32).offset(x: width * 0.12, y: -width * 0.07)
        }
        .blur(radius: 0.6)
    }
}
