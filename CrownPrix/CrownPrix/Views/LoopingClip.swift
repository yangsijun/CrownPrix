import AVFoundation
import SwiftUI

/// A silent bundled clip that repeats. With Reduce Motion on it stays on its
/// first frame.
struct LoopingClip: View {
    let name: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var isVisible = false

    var body: some View {
        ClipPlayer(name: name, isPlaying: isVisible && scenePhase == .active && !reduceMotion)
            .onAppear { isVisible = true }
            .onDisappear { isVisible = false }
            .accessibilityHidden(true)
    }
}

private struct ClipPlayer: UIViewRepresentable {
    let name: String
    let isPlaying: Bool

    func makeUIView(context: Context) -> PlayerView { PlayerView(name: name) }

    func updateUIView(_ view: PlayerView, context: Context) {
        isPlaying ? view.player.play() : view.player.pause()
    }

    final class PlayerView: UIView {
        let player = AVQueuePlayer()
        private var looper: AVPlayerLooper?

        override static var layerClass: AnyClass { AVPlayerLayer.self }

        init(name: String) {
            super.init(frame: .zero)
            // Never interrupt the player's own music.
            try? AVAudioSession.sharedInstance().setCategory(.ambient)
            player.isMuted = true
            player.preventsDisplaySleepDuringVideoPlayback = false
            if let url = Bundle.main.url(forResource: name, withExtension: "mp4") {
                looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
            }
            let layer = layer as! AVPlayerLayer
            layer.player = player
            layer.videoGravity = .resizeAspectFill
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
    }
}
