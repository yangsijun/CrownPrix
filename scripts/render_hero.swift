// Draws the Pro tab's header clip at full phone resolution. A watch recording
// is only 416 pixels wide, so this runs the watch game's own physics, track and
// car on the Mac. Compiled and run by make_clips.py; writes raw BGRA frames.
import Metal
import SpriteKit

/// CarStyle asks the watch's ProStore.
enum ProStore { static let isProCached = true }

@main
struct RenderHero {
    @MainActor
    static func main() throws {
        let args = CommandLine.arguments
        let trackFile = URL(fileURLWithPath: args[1]), trackId = args[2]
        let start = Double(args[3])!, length = Double(args[4])!
        let width = Int(args[5])!, height = Int(args[6])!
        let fps = 60.0

        let track = try JSONDecoder().decode(TrackData.self, from: Data(contentsOf: trackFile))
        let points = track.points
        // The watch shows 180 game units across.
        let scene = SKScene(size: CGSize(width: 180, height: 180 * Double(height) / Double(width)))
        scene.backgroundColor = SKColor(white: 0.12, alpha: 1)
        let road = TrackRenderer(trackData: track, trackId: trackId)
        road.curbNodes.forEach(scene.addChild)
        scene.addChild(road.trackNode)
        scene.addChild(road.startLineNode)
        let car = CarNode.create(style: CarStyle(body: .red, helmet: .yellow, livery: .stripe, accent: .white, number: 71))
        scene.addChild(car)
        let follow = CameraController()
        let view = SKCameraNode()
        scene.addChild(view)
        scene.camera = view

        let physics = PhysicsEngine(startPosition: CGPoint(x: points[0].x, y: points[0].y), startHeading: track.startHeading)
        let collision = CollisionSystem(trackData: track)
        follow.update(carPosition: physics.carPosition, carHeading: physics.carHeading, deltaTime: 10)
        var crown = 0.0

        let device = MTLCreateSystemDefaultDevice()!, queue = device.makeCommandQueue()!
        let renderer = SKRenderer(device: device)
        renderer.scene = scene
        let description = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        description.usage = [.renderTarget, .shaderRead]
        description.storageMode = .shared
        let texture = device.makeTexture(descriptor: description)!
        var pixels = [UInt8](repeating: 0, count: width * height * 4)

        for frame in 0..<Int((start + length) * fps) {
            // Same steering as GameScene.autoSteer.
            var index = collision.currentSegmentIndex, ahead: CGFloat = 0
            while ahead < 38 {
                let next = (index + 1) % points.count
                ahead += hypot(points[next].x - points[index].x, points[next].y - points[index].y)
                index = next
            }
            let target = atan2(points[index].y - physics.carPosition.y, points[index].x - physics.carPosition.x)
            let error = remainder(target - physics.carHeading, 2 * .pi)
            crown = remainder(crown - max(-0.9, min(0.9, Double(error * 0.22 / GameConfig.maxTurnRate))), 2)

            physics.update(crownRotation: crown, deltaTime: 1 / fps)
            collision.update(carPosition: physics.carPosition, physics: physics)
            follow.update(carPosition: physics.carPosition, carHeading: physics.carHeading,
                          deltaTime: 1 / Double(GameConfig.targetFrameRate))
            guard Double(frame) >= start * fps else { continue }

            car.position = physics.carPosition
            car.zRotation = physics.carHeading
            // Look 18 units behind the watch's centre, so the car sits above the title.
            let camera = follow.cameraNode
            view.zRotation = camera.zRotation
            view.position = CGPoint(x: camera.position.x - cos(physics.carHeading) * 18,
                                    y: camera.position.y - sin(physics.carHeading) * 18)

            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = texture
            pass.colorAttachments[0].loadAction = .clear
            pass.colorAttachments[0].storeAction = .store
            pass.colorAttachments[0].clearColor = MTLClearColor(red: 0.12, green: 0.12, blue: 0.12, alpha: 1)
            let commands = queue.makeCommandBuffer()!
            renderer.update(atTime: Double(frame) / fps)
            renderer.render(withViewport: CGRect(x: 0, y: 0, width: width, height: height),
                            commandBuffer: commands, renderPassDescriptor: pass)
            commands.commit()
            commands.waitUntilCompleted()
            texture.getBytes(&pixels, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
            FileHandle.standardOutput.write(Data(pixels))
        }
    }
}
