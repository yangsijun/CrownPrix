import SpriteKit

extension CarStyle {
    /// What races and previews use.
    static var active: CarStyle {
        saved.allowed(isPro: ProStore.isProCached)
    }
}

final class CarNode: SKShapeNode {
    // SKShapeNode's initializers are nonisolated; match them so the
    // inherited path initializers stay available.
    nonisolated override init() { super.init() }
    nonisolated required init?(coder aDecoder: NSCoder) { super.init(coder: aDecoder) }

    static func create(style: CarStyle = .active) -> CarNode {
        let color = style.body.skColor
        let accent = style.accent.skColor
        let body = CGMutablePath()
        body.move(to: CGPoint(x: 7, y: 0))
        body.addLine(to: CGPoint(x: 4.5, y: 1.0))
        body.addLine(to: CGPoint(x: -4, y: 1.3))
        body.addLine(to: CGPoint(x: -6, y: 0.8))
        body.addLine(to: CGPoint(x: -6, y: -0.8))
        body.addLine(to: CGPoint(x: -4, y: -1.3))
        body.addLine(to: CGPoint(x: 4.5, y: -1.0))
        body.closeSubpath()

        let node = CarNode(path: body)
        node.fillColor = color
        node.strokeColor = .clear
        node.zPosition = 10

        let wheelColor = SKColor(white: 0.15, alpha: 1)

        for ySign: CGFloat in [-1, 1] {
            let fy = ySign > 0 ? CGFloat(1.5) : CGFloat(-2.5)
            let fw = SKShapeNode(rect: CGRect(x: 2.25, y: fy, width: 2.5, height: 1.0))
            fw.fillColor = wheelColor
            fw.strokeColor = .clear
            node.addChild(fw)

            let ry = ySign > 0 ? CGFloat(1.7) : CGFloat(-2.9)
            let rw = SKShapeNode(rect: CGRect(x: -6.0, y: ry, width: 3.0, height: 1.2))
            rw.fillColor = wheelColor
            rw.strokeColor = .clear
            node.addChild(rw)
        }

        // The dark opening sets the helmet off from a body of the same colour.
        let cockpit = SKShapeNode(circleOfRadius: 1.1)
        cockpit.position = CGPoint(x: -1.5, y: 0)
        cockpit.fillColor = HelmetColor.standard.skColor
        cockpit.strokeColor = .clear
        cockpit.zPosition = 1
        node.addChild(cockpit)

        let helmet = SKShapeNode(circleOfRadius: 0.8)
        helmet.fillColor = style.helmet.skColor
        helmet.strokeColor = .clear
        helmet.zPosition = 1
        cockpit.addChild(helmet)

        let fWing = SKShapeNode(rect: CGRect(x: 5.5, y: -3.0, width: 0.8, height: 6.0))
        fWing.fillColor = style.livery == .wings ? accent : color
        fWing.strokeColor = .clear
        node.addChild(fWing)

        let rWing = SKShapeNode(rect: CGRect(x: -7.0, y: -3.3, width: 0.8, height: 6.6))
        rWing.fillColor = style.livery == .wings ? accent : color
        rWing.strokeColor = .clear
        node.addChild(rWing)

        if style.livery == .stripe {
            for span in style.stripeSpans {
                let stripe = SKShapeNode(rect: CGRect(x: span.lowerBound, y: -0.3, width: span.upperBound - span.lowerBound, height: 0.6))
                stripe.fillColor = accent
                stripe.strokeColor = .clear
                stripe.zPosition = 0.5
                node.addChild(stripe)
            }
        }

        if let number = style.number {
            // On the nose, upside down when the car points up the screen:
            // it reads from in front of the car, as on a real one.
            let label = SKLabelNode(fontNamed: ".AppleSystemUIFontRounded-Bold")
            label.text = "\(number)"
            // Drawn ten times too large and scaled down: 1.8 pt text is a blur.
            label.fontSize = 18
            label.setScale(0.1)
            label.fontColor = style.body.needsDarkCheckmark ? .black : .white
            label.verticalAlignmentMode = .center
            label.horizontalAlignmentMode = .center
            label.position = CGPoint(x: CarStyle.numberX, y: 0)
            label.zRotation = .pi / 2
            label.zPosition = 2
            node.addChild(label)
        }

        return node
    }
}
