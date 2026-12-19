import SwiftUI

/// Faithful SwiftUI replica of the SpriteKit CarNode, rotated so the nose points up.
/// Uses the exact same coordinates from CarNode.swift, transformed by 90° CCW.
struct CarPreviewView: View {
    var style: CarStyle

    var body: some View {
        Canvas { context, size in
            // SpriteKit car faces +x. Rotate 90° CCW so nose points up in SwiftUI.
            // Mapping: canvas_x = -sk_y * s + w/2,  canvas_y = -sk_x * s + h/2
            let scale = min(size.width / 7.0, size.height / 15.6)

            func pt(_ sx: CGFloat, _ sy: CGFloat) -> CGPoint {
                CGPoint(x: -sy * scale + size.width / 2,
                        y: -sx * scale + size.height / 2)
            }

            func skRect(_ sx: CGFloat, _ sy: CGFloat, _ sw: CGFloat, _ sh: CGFloat) -> Path {
                var p = Path()
                p.move(to: pt(sx, sy))
                p.addLine(to: pt(sx + sw, sy))
                p.addLine(to: pt(sx + sw, sy + sh))
                p.addLine(to: pt(sx, sy + sh))
                p.closeSubpath()
                return p
            }

            let wheel = Color(white: 0.15)
            let color = style.body.swiftUIColor
            let wingColor = style.livery == .wings ? style.accent.swiftUIColor : color

            // Rear wheels
            context.fill(skRect(-6.0, -2.9, 3.0, 1.2), with: .color(wheel))
            context.fill(skRect(-6.0, 1.7, 3.0, 1.2), with: .color(wheel))

            // Rear wing
            context.fill(skRect(-7.0, -3.3, 0.8, 6.6), with: .color(wingColor))

            // Body
            var body = Path()
            body.move(to: pt(7, 0))
            body.addLine(to: pt(4.5, 1.0))
            body.addLine(to: pt(-4, 1.3))
            body.addLine(to: pt(-6, 0.8))
            body.addLine(to: pt(-6, -0.8))
            body.addLine(to: pt(-4, -1.3))
            body.addLine(to: pt(4.5, -1.0))
            body.closeSubpath()
            context.fill(body, with: .color(color))

            // Front wheels
            context.fill(skRect(2.25, -2.5, 2.5, 1.0), with: .color(wheel))
            context.fill(skRect(2.25, 1.5, 2.5, 1.0), with: .color(wheel))

            // Front wing
            context.fill(skRect(5.5, -3.0, 0.8, 6.0), with: .color(wingColor))

            if style.livery == .stripe {
                for span in style.stripeSpans {
                    context.fill(skRect(span.lowerBound, -0.3, span.upperBound - span.lowerBound, 0.6), with: .color(style.accent.swiftUIColor))
                }
            }

            // Cockpit opening, then the helmet in it
            let cc = pt(-1.5, 0)
            for (radius, color) in [(1.1, HelmetColor.standard.swiftUIColor), (0.8, style.helmet.swiftUIColor)] {
                let r = radius * scale
                context.fill(
                    Path(ellipseIn: CGRect(x: cc.x - r, y: cc.y - r, width: r * 2, height: r * 2)),
                    with: .color(color)
                )
            }

            if let number = style.number {
                // Upside down, as in CarNode.
                var flipped = context
                let at = pt(CarStyle.numberX, 0)
                flipped.translateBy(x: at.x, y: at.y)
                flipped.rotate(by: .degrees(180))
                flipped.draw(
                    Text("\(number)")
                        .font(.system(size: 1.8 * scale, weight: .bold, design: .rounded))
                        .foregroundStyle(style.numberColor),
                    at: .zero
                )
            }
        }
    }
}
