import SpriteKit

final class CameraController {
    let cameraNode: SKCameraNode
    let uiNode: SKNode

    init() {
        cameraNode = SKCameraNode()
        cameraNode.setScale(GameConfig.cameraScale)

        uiNode = SKNode()
        uiNode.zPosition = 200
        cameraNode.addChild(uiNode)
    }

    func update(carPosition: CGPoint, carHeading: CGFloat, deltaTime: TimeInterval) {
        let smoothFactor = min(CGFloat(deltaTime) * GameConfig.cameraSmoothSpeed, 1.0)

        let offset = GameConfig.cameraLookAheadOffset
        let targetX = carPosition.x + cos(carHeading) * offset
        let targetY = carPosition.y + sin(carHeading) * offset
        cameraNode.position.x += (targetX - cameraNode.position.x) * smoothFactor
        cameraNode.position.y += (targetY - cameraNode.position.y) * smoothFactor

        cameraNode.zRotation = carHeading - .pi / 2
    }

    /// The close-up of the waiting car: 1 is closest, 0 is the racing view.
    func showGrid(carPosition: CGPoint, carHeading: CGFloat, closeness: CGFloat) {
        func blend(_ racing: CGFloat, _ close: CGFloat) -> CGFloat { racing + (close - racing) * closeness }
        cameraNode.setScale(blend(GameConfig.cameraScale, GameConfig.gridCameraScale))
        let offset = blend(GameConfig.cameraLookAheadOffset, GameConfig.gridCarDrop * GameConfig.gridCameraScale)
        cameraNode.position = CGPoint(x: carPosition.x + cos(carHeading) * offset, y: carPosition.y + sin(carHeading) * offset)
        cameraNode.zRotation = carHeading - .pi / 2
    }
}
