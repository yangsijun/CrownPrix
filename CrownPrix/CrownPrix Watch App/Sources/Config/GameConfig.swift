import CoreGraphics
import Foundation

enum GameConfig {
    // MARK: - Crown Input
    static let maxTurnRate: CGFloat = 0.15
    static let steeringSmoothSpeed: CGFloat = 15.0
    static let steeringDeadZone: CGFloat = 0.3
    static let maxCrownInputRate: CGFloat = 1.5
    static let steeringCurveExponent: CGFloat = 1.3

    // MARK: - Speed (game units/sec)
    static let maxSpeed: CGFloat = 228.0
    static let minSpeedAtMaxSteer: CGFloat = 89.0
    static let accelerationRate: CGFloat = 190.0
    static let wallSlowdownFactor: CGFloat = 0.3
    static let speedRecoveryRate: CGFloat = 190.0

    // MARK: - Track (game units)
    static let roadHalfWidth: CGFloat = 16.0
    static let collisionHalfWidth: CGFloat = 20.0
    /// Track SVGs are drawn in metres; every circuit is scaled by the same
    /// factor so its game length follows the real one. The speeds above are
    /// 1.27 times the old ones, so with 1.65 units per metre the average lap
    /// takes as long as when each track was fitted to 2000 units.
    static let unitsPerMetre: CGFloat = 1.65
    static let trackPointCount: Int = 800
    static let wallBounceDistance: CGFloat = 2.0

    // MARK: - Camera
    static let cameraScale: CGFloat = 0.45
    /// On the grid the camera starts this close to the car, then pulls back to
    /// `cameraScale` between these countdown times, before the fifth light.
    static let gridCameraScale: CGFloat = 0.12
    static let gridPullBack: ClosedRange<TimeInterval> = 3.0...4.6
    /// Screen points the car sits below the centre in the close-up, clear of the lights.
    static let gridCarDrop: CGFloat = 28
    static let cameraSmoothSpeed: CGFloat = 8.0
    static let cameraLookAheadOffset: CGFloat = 36.0

    // MARK: - Collision & Lap
    static let segmentSearchWindow: Int = 40

    // MARK: - Timing
    static let countdownDuration: TimeInterval = 3.0
    static let countdownStepInterval: TimeInterval = 1.0

    // MARK: - Display
    static let targetFrameRate: Int = 30
    static let displaySpeedScale: CGFloat = 360.0 / maxSpeed
}
