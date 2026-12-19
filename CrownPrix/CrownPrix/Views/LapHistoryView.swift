import SwiftUI

/// Pro: every lap driven on a track, with a link to its analysis.
/// Laps are recorded for everyone, so the history is complete on purchase.
struct LapHistoryView: View {
    let trackId: String
    let trackName: String

    @ObservedObject private var store = LapStore.shared
    @ObservedObject private var pro = ProStore.shared

    var body: some View {
        let laps = store.laps(for: trackId)
        Group {
            if !pro.isPro {
                locked(lapCount: laps.count)
            } else if laps.isEmpty {
                ContentUnavailableView(
                    "No Laps Yet",
                    systemImage: "stopwatch",
                    description: Text("Laps you finish on your Apple Watch appear here.")
                )
            } else {
                list(laps)
            }
        }
        .navigationTitle(trackName)
    }

    private func list(_ laps: [LapTrace]) -> some View {
        let fastest = store.fastestLap(for: trackId)
        return List {
            Section {
                ForEach(laps) { lap in
                    NavigationLink {
                        LapAnalysisView(lap: lap, trackName: trackName)
                    } label: {
                        row(lap, fastest: fastest)
                    }
                }
            } header: {
                Text("My Laps")
            } footer: {
                if laps.count < LapTrace.keptLatest {
                    Text("\(laps.count) laps")
                } else {
                    Text("\(laps.count) laps. Your \(LapTrace.keptFastest) fastest and \(LapTrace.keptLatest) latest laps on each circuit are kept.")
                }
            }
        }
    }

    private func row(_ lap: LapTrace, fastest: LapTrace?) -> some View {
        HStack(spacing: 12) {
            if let car = lap.car {
                LapCarView(style: car, height: 44)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(TimeFormatter.format(lap.lapTime))
                    .font(.system(.body, design: .monospaced, weight: .semibold))
                Text(lap.date, format: .dateTime.month().day().hour().minute())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let fastest {
                if fastest.id == lap.id {
                    Text("BEST")
                        .font(.system(.caption, design: .monospaced, weight: .bold))
                        .foregroundStyle(.purple)
                } else {
                    Text(GapFormatter.format(lap.lapTime - fastest.lapTime))
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.red)
                }
            }
        }
    }

    private func locked(lapCount: Int) -> some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Lap Analysis", systemImage: "map")
                        .font(.headline)
                    Text("See every lap you drive here, and where on the track you gain or lose time against your best.")
                        .foregroundStyle(.secondary)
                    if lapCount > 0 {
                        Text("\(lapCount) laps already saved")
                            .font(.subheadline.weight(.semibold))
                    }
                }
                .padding(.vertical, 4)
            }
            Section {
                NavigationLink {
                    ProView()
                } label: {
                    Label("Unlock with Crown Prix Pro", systemImage: "crown.fill")
                        .foregroundStyle(.red)
                }
            }
        }
    }
}

/// The car of one lap, on the garage's grey so the dark wheels show.
struct LapCarView: View {
    let style: CarStyle
    let height: CGFloat

    var body: some View {
        CarPreviewView(style: style)
            .frame(width: height * 0.45, height: height)
            .padding(height * 0.1)
            .background(RoundedRectangle(cornerRadius: height * 0.18).fill(Color(white: 0.35)))
            .accessibilityHidden(true)
    }
}

enum GapFormatter {
    /// "+0.412" / "-1.205"
    static func format(_ gap: Double) -> String {
        String(format: "%+.3f", gap)
    }
}
