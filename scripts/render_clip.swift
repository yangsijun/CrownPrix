// Draws sharp game clips for the Pro tab's header and the App Store. A watch
// recording is only 416 pixels wide, so this runs the watch game's own physics,
// track, car and HUD on the Mac. Compiled and run by make_clips.py; writes raw BGRA frames.
import Metal
import SpriteKit

// What the shared game code asks of the rest of the watch app.
enum ProStore { static let isProCached = true }
enum PersistenceManager {
    static func getBestSectorTimes(trackId: String) -> [TimeInterval?] { [nil, nil, nil] }
    static func saveBestSectorTimes(trackId: String, times: [TimeInterval?]) {}
}

@main
struct RenderClip {
    @MainActor
    static func main() throws {
        let args = CommandLine.arguments
        let trackFile = URL(fileURLWithPath: args[1]), trackId = args[2]
        let start = Double(args[3])!, length = Double(args[4])!
        let width = Int(args[5])!, height = Int(args[6])!
        // Width of the picture in game units; the watch shows 180.
        let across = Double(args[7])!
        // With the HUD, the car wears what is free and the picture centres on the watch screen.
        let hud = args[8] == "hud"
        let fps = 60.0

        let track = try JSONDecoder().decode(TrackData.self, from: Data(contentsOf: trackFile))
        let points = track.points
        let scene = SKScene(size: CGSize(width: across, height: across * Double(height) / Double(width)))
        scene.backgroundColor = SKColor(white: 0.12, alpha: 1)
        let road = TrackRenderer(trackData: track, trackId: trackId)
        road.curbNodes.forEach(scene.addChild)
        scene.addChild(road.trackNode)
        scene.addChild(road.startLineNode)
        let car = CarNode.create(style: hud
            ? CarStyle(body: .red, helmet: .standard, livery: .plain, accent: .white, number: nil)
            : CarStyle(body: .red, helmet: .yellow, livery: .stripe, accent: .white, number: 71))
        scene.addChild(car)
        let follow = CameraController()
        let view = SKCameraNode()
        scene.addChild(view)
        scene.camera = view

        let overlay = SKNode(), watchScene = CGSize(width: 400, height: 480)
        overlay.setScale(GameConfig.cameraScale)
        overlay.zPosition = 200
        // How far right of the middle the watch sits, in game units.
        let aside = hud ? (Double(args[13])! - Double(width) / 2) * across / Double(width) : 0
        overlay.position.x = aside
        let timer = TimerHUD(), minimap = MinimapView(trackData: track, carColor: CarColor.red.skColor)
        timer.attachTo(camera: overlay, sceneSize: watchScene)
        minimap.attachTo(camera: overlay, sceneSize: watchScene)
        // The watch has no Menlo and falls back to Helvetica.
        for case let label as SKLabelNode in overlay.children { label.fontName = "Helvetica" }
        if hud { view.addChild(overlay) }
        let sectors = SectorDetector(trackId: trackId, segmentCount: points.count)
        sectors.setGlobalBestSectorTimes([100, 100, 100])
        sectors.onSectorComplete = { timer.showSectorTime(sector: $0, time: $1, color: $2) }
        sectors.startRace()
        timer.start()

        // The watch around the picture: plate.png over everything, and the crown's
        // ridges one step at a time (crown-N.png, centred on args[10], args[11]).
        func sprite(_ name: String) -> SKSpriteNode {
            let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: args[9]).appending(path: name) as CFURL, nil)!
            let node = SKSpriteNode(texture: SKTexture(cgImage: CGImageSourceCreateImageAtIndex(source, 0, nil)!))
            node.setScale(across / Double(width))
            return node
        }
        var ridges: [SKTexture] = []
        let ridge = hud ? sprite("crown-0.png") : SKSpriteNode()
        if hud {
            let plate = sprite("plate.png")
            plate.zPosition = 400
            ridge.zPosition = 401
            ridge.position = CGPoint(x: (Double(args[10])! - Double(width) / 2) * across / Double(width),
                                     y: (Double(height) / 2 - Double(args[11])!) * across / Double(width))
            view.addChild(plate)
            view.addChild(ridge)
            ridges = (0..<Int(args[12])!).map { sprite("crown-\($0).png").texture! }
        }
        var ridgePhase = 0.0, crownSpeed = 0.0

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
            let turn = max(-0.9, min(0.9, Double(error * 0.22 / GameConfig.maxTurnRate)))
            crown = remainder(crown - turn, 2)
            // Steering right rolls the crown up. At most a third of a ridge per
            // frame: any faster and the ridges seem to roll backwards.
            crownSpeed += (-turn - crownSpeed) * 0.2
            ridgePhase += max(-0.33, min(0.33, crownSpeed * 2))

            physics.update(crownRotation: crown, deltaTime: 1 / fps)
            collision.update(carPosition: physics.carPosition, physics: physics)
            follow.update(carPosition: physics.carPosition, carHeading: physics.carHeading,
                          deltaTime: 1 / Double(GameConfig.targetFrameRate))
            timer.update(deltaTime: 1 / fps, speed: physics.currentSpeed)
            sectors.update(currentSegmentIndex: collision.currentSegmentIndex, elapsedTime: timer.currentTime)
            minimap.update(carPosition: physics.carPosition)
            guard Double(frame) >= start * fps else { continue }

            if hud {
                let step = Int((ridgePhase - ridgePhase.rounded(.down)) * Double(ridges.count))
                ridge.texture = ridges[min(step, ridges.count - 1)]
            }
            car.position = physics.carPosition
            car.zRotation = physics.carHeading
            // The Pro tab looks 18 units behind the watch's centre, so the car sits above the title.
            let behind: CGFloat = hud ? 0 : 18
            let camera = follow.cameraNode
            view.zRotation = camera.zRotation
            view.position = CGPoint(
                x: camera.position.x - cos(physics.carHeading) * behind - cos(camera.zRotation) * aside,
                y: camera.position.y - sin(physics.carHeading) * behind - sin(camera.zRotation) * aside)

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
