import SwiftUI

/// Both art styles use the watercolor bubbles: fine rings with scattered light-catching centres.
enum DrinkBubbles {
    static func draw(in context: inout GraphicsContext, layout: DrinkLayout, theme: InkTheme,
                     random: inout InkRandom) {
        let pen = Pen.hairline.scaled(layout.scale, minimumWidth: 0.35)
        var bubbles = context
        bubbles.clip(to: layout.bowl)
        for bubble in layout.bubbles {
            let circle = Path(ellipseIn: CGRect(x: bubble.center.x - bubble.radius, y: bubble.center.y - bubble.radius,
                                                width: bubble.radius * 2, height: bubble.radius * 2)).applying(layout.toView)
            bubbles.ink(circle, pen: pen, color: theme.shine.opacity(0.95), seed: random.next())
            if bubble.filled { bubbles.fill(circle, with: .color(theme.shine.opacity(0.7))) }
        }
    }
}
