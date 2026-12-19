import SpriteKit
import Combine

final class GameScene: SKScene, ObservableObject {
    @Published var crownRotation: Double = 0.0
    var onLapComplete: ((RaceCompletionData) -> Void)?

    private(set) var trackId: String?
    private(set) var trackData: TrackData?
    private var trackRenderer: TrackRenderer?
    private var carNode: CarNode?
    private var cameraController: CameraController?

    private var physicsEngine: PhysicsEngine?
    private var collisionSystem: CollisionSystem?
    private(set) var lapDetector: LapDetector?
    private var sectorDetector: SectorDetector?
    private var lapRecorder: LapRecorder?

    private var raceCountdown: RaceCountdown?
    private var timerHUD: TimerHUD?
    private var minimap: MinimapView?
    private var wrongWayIndicator: WrongWayIndicator?

    private var lastUpdateTime: TimeInterval = 0
    private var didSetup = false

    private var resumeLabel: SKLabelNode?
    private var resumeTimer: TimeInterval = 0
    private var resumeLastCount: Int = -1
    private(set) var isResuming = false

    // SpriteKit's initializers and callbacks are not actor-annotated on watchOS,
    // but SpriteKit always runs them on the main thread. The overrides are
    // nonisolated to match, and assume the main actor for their bodies.
    nonisolated override init() { super.init() }
    nonisolated override init(size: CGSize) { super.init(size: size) }
    nonisolated required init?(coder aDecoder: NSCoder) { super.init(coder: aDecoder) }

    func configure(trackId: String, trackData: TrackData) {
        self.trackId = trackId
        self.trackData = trackData
    }

    nonisolated override func sceneDidLoad() {
        super.sceneDidLoad()
        MainActor.assumeIsolated { sceneLoaded() }
    }

    private func sceneLoaded() {
        backgroundColor = SKColor(white: 0.12, alpha: 1)
        physicsWorld.gravity = .zero
        setupIfNeeded()
    }

    private func setupIfNeeded() {
        guard !didSetup, let trackData else { return }
        didSetup = true

        let renderer = TrackRenderer(trackData: trackData, trackId: trackId ?? "")
        renderer.curbNodes.forEach { addChild($0) }
        addChild(renderer.trackNode)
        addChild(renderer.startLineNode)
        #if DEBUG
        if let barrierNode = renderer.innerBarrierNode {
            addChild(barrierNode)
        }
        #endif
        trackRenderer = renderer

        // Kept for the lap record: the garage can change mid-race from the iPhone.
        let carStyle = CarStyle.active
        let car = CarNode.create(style: carStyle)
        let startPt = trackData.points[0]
        car.position = CGPoint(x: startPt.x, y: startPt.y)
        car.zRotation = trackData.startHeading
        addChild(car)
        carNode = car

        let cam = CameraController()
        addChild(cam.cameraNode)
        camera = cam.cameraNode
        cam.showGrid(carPosition: car.position, carHeading: trackData.startHeading, closeness: 1)
        cameraController = cam

        physicsEngine = PhysicsEngine(
            startPosition: car.position,
            startHeading: trackData.startHeading
        )

        let collision = CollisionSystem(trackData: trackData)
        collision.onWallCollision = { HapticsManager.playWallCollision() }
        collisionSystem = collision

        let currentTrackId = trackId ?? ""

        let lap = LapDetector(trackId: currentTrackId, trackData: trackData)
        lap.onLapComplete = { [weak self] in
            guard let self, let timer = self.timerHUD else { return }
            let lapTime = timer.currentTime
            let previousBest = PersistenceManager.getBestTime(trackId: currentTrackId)
            let isNew = PersistenceManager.isNewRecord(trackId: currentTrackId, time: lapTime)
            timer.freeze(isNewRecord: isNew)

            // Build sector data with S3 fallback
            var sectorTimes = self.sectorDetector?.sectorTimes ?? [nil, nil, nil]
            var sectorColors = self.sectorDetector?.sectorColors ?? [.white, .white, .white]

            // S3 may be nil because lap.update fires before sector.update
            if sectorTimes[2] == nil, let s1 = sectorTimes[0], let s2 = sectorTimes[1] {
                let s3 = lapTime - s1 - s2
                sectorTimes[2] = s3
                sectorColors[2] = self.sectorDetector?.determineSectorColor(sector: 2, time: s3) ?? .white
            }

            PersistenceManager.saveBestSectorTimes(trackId: currentTrackId, times: sectorTimes)
            Task { try? await GameCenterManager.shared.submitSectorTimes(trackId: currentTrackId, times: sectorTimes) }

            let data = RaceCompletionData(
                trackId: currentTrackId,
                lapTime: lapTime,
                sectorTimes: sectorTimes,
                sectorColors: sectorColors,
                previousBestLapTime: previousBest
            )
            if let trace = self.lapRecorder?.finish(trackId: currentTrackId, lapTime: lapTime, sectorTimes: sectorTimes, car: carStyle) {
                // File work stays off the frame that shows the finish.
                Task.detached(priority: .utility) { LapTraceStore.record(trace) }
            }

            self.onLapComplete?(data)
        }
        lapDetector = lap
        lapRecorder = LapRecorder(pointCount: trackData.points.count)

        let sector = SectorDetector(trackId: currentTrackId, segmentCount: trackData.points.count)
        sector.onSectorComplete = { [weak self] sectorIndex, time, color in
            self?.timerHUD?.showSectorTime(sector: sectorIndex, time: time, color: color)
        }
        sectorDetector = sector

        Task {
            await GameCenterManager.shared.syncTrackBests(trackId: currentTrackId)
            await MainActor.run { sector.reloadBestSectorTimes() }
            let globalTimes = await GameCenterManager.shared.loadGlobalBestSectorTimes(trackId: currentTrackId)
            await MainActor.run { sector.setGlobalBestSectorTimes(globalTimes) }
        }

        let countdown = RaceCountdown()
        countdown.attachTo(camera: cam.uiNode)
        countdown.onCountdownComplete = { [weak self] in
            self?.lapDetector?.startRace()
            self?.lapRecorder?.start()
            self?.sectorDetector?.startRace()
            self?.timerHUD?.start()
        }
        raceCountdown = countdown

        let timer = TimerHUD()
        timer.attachTo(camera: cam.uiNode, sceneSize: size)
        timerHUD = timer

        let mini = MinimapView(trackData: trackData)
        mini.attachTo(camera: cam.uiNode, sceneSize: size)
        minimap = mini

        let wrongWay = WrongWayIndicator()
        wrongWay.attachTo(camera: cam.uiNode, sceneSize: size)
        wrongWayIndicator = wrongWay
    }

    func pauseRace() {
        isPaused = true
    }

    func resumeRace() {
        if resumeLabel == nil {
            let label = SKLabelNode(fontNamed: ".AppleSystemUIFontRounded-Bold")
            label.fontSize = 60
            label.fontColor = .white
            label.horizontalAlignmentMode = .center
            label.verticalAlignmentMode = .center
            label.zPosition = 300
            cameraController?.uiNode.addChild(label)
            resumeLabel = label
        }
        resumeLabel?.text = "3"
        resumeLabel?.isHidden = false
        resumeTimer = 0
        resumeLastCount = -1
        isResuming = true
        isPaused = false
    }

    nonisolated override func update(_ currentTime: TimeInterval) {
        MainActor.assumeIsolated { step(currentTime) }
    }

    private func step(_ currentTime: TimeInterval) {
        setupIfNeeded()

        #if SCREENSHOTS
        if let pose = ScreenshotMode.pose {
            hold(pose)
            return
        }
        if ScreenshotMode.driveTrackId != nil { autoSteer() }
        #endif

        let dt = lastUpdateTime > 0 ? currentTime - lastUpdateTime : 1.0 / Double(GameConfig.targetFrameRate)
        lastUpdateTime = currentTime

        raceCountdown?.update(deltaTime: dt)

        guard dt < 1.0, let physics = physicsEngine, let collision = collisionSystem, let lap = lapDetector else { return }

        if raceCountdown?.isCountingDown == true { return }

        if isResuming {
            resumeTimer += dt
            let count = Int(resumeTimer)
            if count != resumeLastCount {
                resumeLastCount = count
                switch count {
                case 0: resumeLabel?.text = "3"; HapticsManager.playStartLight()
                case 1: resumeLabel?.text = "2"; HapticsManager.playStartLight()
                case 2: resumeLabel?.text = "1"; HapticsManager.playStartLight()
                default:
                    resumeLabel?.isHidden = true
                    isResuming = false
                    HapticsManager.playStartGo()
                }
            }
            return
        }

        physics.update(crownRotation: crownRotation, deltaTime: dt)

        collision.update(carPosition: physics.carPosition, physics: physics)

        carNode?.position = physics.carPosition
        carNode?.zRotation = physics.carHeading

        timerHUD?.update(deltaTime: dt, speed: physics.currentSpeed)

        if let timer = timerHUD {
            lapRecorder?.update(
                segmentIndex: collision.currentSegmentIndex,
                time: timer.currentTime,
                position: physics.carPosition
            )
        }

        lap.update(currentSegmentIndex: collision.currentSegmentIndex)

        if let timer = timerHUD {
            sectorDetector?.update(
                currentSegmentIndex: collision.currentSegmentIndex,
                elapsedTime: timer.currentTime
            )
        }

        minimap?.update(carPosition: physics.carPosition)

        if let td = trackData {
            let segIdx = collision.currentSegmentIndex
            let nextIdx = (segIdx + 1) % td.points.count
            let trackDir = atan2(
                td.points[nextIdx].y - td.points[segIdx].y,
                td.points[nextIdx].x - td.points[segIdx].x
            )
            wrongWayIndicator?.update(
                carHeading: physics.carHeading,
                trackDirection: trackDir,
                deltaTime: dt
            )
        }
    }

    #if SCREENSHOTS
    private var isHolding = false

    /// Turns the crown towards a point ahead on the centre line.
    private func autoSteer() {
        guard let track = trackData, let physics = physicsEngine, let collision = collisionSystem,
              raceCountdown?.isCountingDown == false else { return }
        let points = track.points
        var index = collision.currentSegmentIndex, ahead: CGFloat = 0
        while ahead < 38 {
            let next = (index + 1) % points.count
            ahead += hypot(points[next].x - points[index].x, points[next].y - points[index].y)
            index = next
        }
        let target = atan2(points[index].y - physics.carPosition.y, points[index].x - physics.carPosition.x)
        let error = remainder(target - physics.carHeading, 2 * .pi)
        let turn = max(-0.9, min(0.9, Double(error * 0.22 / GameConfig.maxTurnRate)))
        crownRotation = remainder(crownRotation - turn, 2)
    }

    /// Puts the race at one moment and leaves it there for the capture.
    private func hold(_ pose: ScreenshotMode.Pose) {
        guard !isHolding, let track = trackData, let physics = physicsEngine else { return }
        isHolding = true
        if let lights = pose.lights {
            raceCountdown?.update(deltaTime: Double(lights) - 0.5)
            return
        }
        // Lights on, lights out, go: one state change per call.
        raceCountdown?.update(deltaTime: 10)
        raceCountdown?.update(deltaTime: 0)
        raceCountdown?.update(deltaTime: 0)

        let n = track.points.count
        let i = Int(pose.progress * Double(n))
        let a = track.points[(i + n - 2) % n], p = track.points[i], b = track.points[(i + 2) % n]
        let direction = atan2(b.y - a.y, b.x - a.x)
        physics.carPosition = CGPoint(x: p.x - sin(direction) * pose.offset, y: p.y + cos(direction) * pose.offset)
        physics.carHeading = direction + pose.yaw * .pi / 180
        carNode?.position = physics.carPosition
        carNode?.zRotation = physics.carHeading
        cameraController?.update(carPosition: physics.carPosition, carHeading: physics.carHeading, deltaTime: 10)
        minimap?.update(carPosition: physics.carPosition)
        timerHUD?.update(deltaTime: pose.time, speed: pose.kmh / GameConfig.displaySpeedScale)
        for (sector, s) in pose.sectors.enumerated() {
            timerHUD?.showSectorTime(sector: sector, time: s.time, color: ScreenshotMode.color(s.color))
        }
    }
    #endif

    nonisolated override func didSimulatePhysics() {
        MainActor.assumeIsolated { afterPhysics() }
    }

    private func afterPhysics() {
        guard let physics = physicsEngine else { return }
        if let countdown = raceCountdown, countdown.isCountingDown {
            cameraController?.showGrid(
                carPosition: physics.carPosition,
                carHeading: physics.carHeading,
                closeness: countdown.gridCloseness
            )
            return
        }
        cameraController?.update(
            carPosition: physics.carPosition,
            carHeading: physics.carHeading,
            deltaTime: 1.0 / Double(GameConfig.targetFrameRate)
        )
    }
}
