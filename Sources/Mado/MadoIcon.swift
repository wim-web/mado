import AppKit

enum MadoIcon {
    static let statusImage: NSImage = {
        let side: CGFloat = 18
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.saveGState()
            defer { context.restoreGState() }
            context.translateBy(x: rect.minX, y: rect.minY)
            context.scaleBy(x: rect.width / side, y: rect.height / side)
            context.setFillColor(NSColor.black.cgColor)
            context.setStrokeColor(NSColor.black.cgColor)

            let cat = CGMutablePath()
            cat.move(to: CGPoint(x: 3.1, y: 7))
            cat.addQuadCurve(to: CGPoint(x: 3.9, y: 12.2), control: CGPoint(x: 2.6, y: 10))
            cat.addLine(to: CGPoint(x: 4.1, y: 15.8))
            cat.addQuadCurve(to: CGPoint(x: 5.1, y: 16.15), control: CGPoint(x: 4.17, y: 16.7))
            cat.addLine(to: CGPoint(x: 7.05, y: 13.25))
            cat.addQuadCurve(to: CGPoint(x: 10.9, y: 13.25), control: CGPoint(x: 9, y: 13.95))
            cat.addLine(to: CGPoint(x: 13.2, y: 15.95))
            cat.addQuadCurve(to: CGPoint(x: 14.1, y: 15.55), control: CGPoint(x: 14.0, y: 16.45))
            cat.addLine(to: CGPoint(x: 14.2, y: 12.05))
            cat.addQuadCurve(to: CGPoint(x: 14.9, y: 7), control: CGPoint(x: 15.4, y: 9.85))
            cat.closeSubpath()
            cat.addEllipse(in: CGRect(x: 5.65, y: 9.0, width: 1.9, height: 2))
            cat.addEllipse(in: CGRect(x: 10.45, y: 9.0, width: 1.9, height: 2))
            context.addPath(cat)
            context.drawPath(using: .eoFill)

            let sill = CGRect(x: 1, y: 5.95, width: 16, height: 1.75)
            context.addPath(CGPath(roundedRect: sill, cornerWidth: 0.875, cornerHeight: 0.875, transform: nil))
            context.fillPath()

            let panes = CGRect(x: 2.65, y: 2.35, width: 12.7, height: 4.45)
            context.setLineWidth(1.4)
            context.addPath(CGPath(roundedRect: panes, cornerWidth: 1.15, cornerHeight: 1.15, transform: nil))
            context.move(to: CGPoint(x: 9, y: panes.minY))
            context.addLine(to: CGPoint(x: 9, y: panes.maxY))
            context.strokePath()
            return true
        }
        image.accessibilityDescription = "Mado"
        image.isTemplate = true
        return image
    }()
}
