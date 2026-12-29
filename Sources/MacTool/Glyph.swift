import AppKit

enum Glyph {
    private static let canvas: CGFloat = 18

    static func draw(in context: CGContext, rect: CGRect, color: CGColor) {
        context.saveGState()
        defer { context.restoreGState() }
        context.translateBy(x: rect.minX, y: rect.minY)
        context.scaleBy(x: rect.width / canvas, y: rect.height / canvas)

        context.setStrokeColor(color)
        context.setLineWidth(2)
        context.move(to: CGPoint(x: 6, y: 9))
        context.addLine(to: CGPoint(x: 6, y: 13))
        context.addArc(center: CGPoint(x: 9, y: 13), radius: 3,
                       startAngle: .pi, endAngle: 0, clockwise: true)
        context.addLine(to: CGPoint(x: 12, y: 9))
        context.strokePath()

        context.setFillColor(color)
        context.addPath(CGPath(roundedRect: CGRect(x: 1, y: 1, width: 16, height: 9),
                               cornerWidth: 3, cornerHeight: 3, transform: nil))
        for x in [4.75, 9, 13.25] as [CGFloat] {
            context.addEllipse(in: CGRect(x: x - 1.5, y: 4, width: 3, height: 3))
        }
        context.fillPath(using: .evenOdd)
    }

    static var menuBarImage: NSImage {
        let image = NSImage(size: NSSize(width: canvas, height: canvas), flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            draw(in: context, rect: rect, color: .black)
            return true
        }
        image.isTemplate = true
        return image
    }
}
