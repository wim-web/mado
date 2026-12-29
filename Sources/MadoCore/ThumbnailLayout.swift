import CoreGraphics

public struct ThumbnailLayout {
    public enum SizeMode: String {
        case small = "0"
        case medium = "1"
        case large = "2"
        case auto = "3"
    }

    public struct Tile {
        public let imageSize: CGSize
        public let contentWidth: CGFloat
    }

    public static let panelPadding: CGFloat = 12
    public static let spacing: CGFloat = 8
    public static let tilePadding: CGFloat = 8
    public static let titleHeight: CGFloat = 28
    public static let footerHeight: CGFloat = 14

    private static let panelInsets = panelPadding * 2
    private static let panelChrome = panelInsets + spacing + footerHeight
    private static let tileInsets = tilePadding * 2
    private static let tileChrome = tileInsets + spacing + titleHeight

    public let tiles: [Tile]
    public let rows: [Range<Int>]
    public let previewHeight: CGFloat
    public let viewportSize: CGSize
    public let panelSize: CGSize

    public init(windowSizes: [CGSize], screenSize: CGSize, availableSize: CGSize, mode: SizeMode) {
        let panelLimit = CGSize(
            width: max(1, min(screenSize.width * 0.9, availableSize.width - 32)),
            height: max(1, min(screenSize.height * 0.8, availableSize.height - 32))
        )
        let extraRows = screenSize.height > screenSize.width ? 3 : 0
        func layout(_ rowLimit: Int) -> ThumbnailLayout {
            ThumbnailLayout(windowSizes: windowSizes, panelLimit: panelLimit, rowLimit: rowLimit + extraRows)
        }

        switch mode {
        case .small: self = layout(5)
        case .medium: self = layout(4)
        case .large: self = layout(3)
        case .auto:
            let large = layout(3)
            if large.fitsAllRows {
                self = large
            } else {
                let medium = layout(4)
                self = medium.fitsAllRows ? medium : layout(5)
            }
        }
    }

    private init(windowSizes: [CGSize], panelLimit: CGSize, rowLimit: Int) {
        let widthBudget = max(1, panelLimit.width - Self.panelInsets)
        let heightBudget = max(1, panelLimit.height - Self.panelChrome)
        let spacing = Self.spacing
        let preferredRowHeight = floor((heightBudget + spacing) / CGFloat(rowLimit) - spacing)
        let minimumRowHeight = min(heightBudget, Self.tileChrome + 32)
        let previewHeight = max(1, max(preferredRowHeight, minimumRowHeight) - Self.tileChrome)
        let rowHeight = previewHeight + Self.tileChrome
        let maxContentWidth = max(1, min(widthBudget, rowHeight * 1.5) - Self.tileInsets)
        let minContentWidth = min(96, maxContentWidth)

        let tiles = windowSizes.map { source -> Tile in
            guard source.width.isFinite, source.height.isFinite, source.width > 0, source.height > 0 else {
                return Tile(imageSize: .zero, contentWidth: minContentWidth)
            }
            let scale = min(1, maxContentWidth / source.width, previewHeight / source.height)
            let imageSize = CGSize(width: source.width * scale, height: source.height * scale)
            return Tile(imageSize: imageSize, contentWidth: max(minContentWidth, imageSize.width))
        }

        var rows: [Range<Int>] = []
        var rowStart = 0
        var rowWidth: CGFloat = 0
        var widestRow: CGFloat = 0
        for (index, tile) in tiles.enumerated() {
            let tileWidth = tile.contentWidth + Self.tileInsets
            if index > rowStart, rowWidth + spacing + tileWidth > widthBudget {
                rows.append(rowStart..<index)
                rowStart = index
                rowWidth = 0
            }
            if index > rowStart { rowWidth += spacing }
            rowWidth += tileWidth
            widestRow = max(widestRow, rowWidth)
        }
        if !tiles.isEmpty { rows.append(rowStart..<tiles.count) }

        let rowsThatFit = Int((heightBudget + spacing) / (rowHeight + spacing))
        let visibleRows = max(1, min(rows.count, rowLimit, rowsThatFit))
        let viewportWidth = max(1, min(widestRow, widthBudget))
        let viewportHeight = min(heightBudget, CGFloat(visibleRows) * (rowHeight + spacing) - spacing)

        self.tiles = tiles
        self.rows = rows
        self.previewHeight = previewHeight
        viewportSize = CGSize(width: viewportWidth, height: viewportHeight)
        panelSize = CGSize(width: min(panelLimit.width, viewportWidth + Self.panelInsets),
                           height: min(panelLimit.height, viewportHeight + Self.panelChrome))
    }

    private var fitsAllRows: Bool {
        CGFloat(rows.count) * (previewHeight + Self.tileChrome + Self.spacing) - Self.spacing <= viewportSize.height
    }
}
