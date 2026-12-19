import SwiftUI

/// One lap against the reference lap: total and sector gaps, and a map
/// coloured by where time was gained or lost.
struct LapAnalysisView: View {
    let lap: LapTrace
    let trackName: String

    @ObservedObject private var store = LapStore.shared

    var body: some View {
        let reference = store.reference(for: lap)
        let comparison = reference.flatMap { LapComparison(lap: lap, reference: $0) }
        List {
            Section {
                HStack(spacing: 14) {
                    if let car = lap.car {
                        LapCarView(style: car, height: 80)
                    }
                    Text(TimeFormatter.format(lap.lapTime))
                        .font(.system(.title2, design: .monospaced, weight: .bold))
                    Spacer()
                    if let comparison {
                        Text(GapFormatter.format(comparison.totalGap))
                            .font(.system(.title3, design: .monospaced, weight: .semibold))
                            .foregroundStyle(gapColor(comparison.totalGap))
                    }
                }
            } footer: {
                if let reference {
                    Text(reference.lapTime <= lap.lapTime
                         ? "Compared with your best lap, \(TimeFormatter.format(reference.lapTime))."
                         : "Your best lap. Compared with your next fastest, \(TimeFormatter.format(reference.lapTime)).")
                } else {
                    Text("Drive another lap here to compare.")
                }
            }

            if let comparison {
                Section("Where the Time Went") {
                    GapMapView(comparison: comparison)
                        .frame(height: 280)
                        .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
                    HStack(spacing: 16) {
                        legend(.green, "Faster")
                        legend(.red, "Slower")
                        legend(.white, "Start")
                        legend(.yellow, "Sector")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }

            Section("Sectors") {
                ForEach(0..<3, id: \.self) { i in
                    HStack {
                        Text("S\(i + 1)")
                            .font(.system(.body, design: .monospaced, weight: .bold))
                        Spacer()
                        Text(sectorText(lap.sectorTimes, i))
                            .font(.system(.body, design: .monospaced))
                        if let gap = comparison?.sectorGaps[i] {
                            Text(GapFormatter.format(gap))
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(gapColor(gap))
                                .frame(width: 64, alignment: .trailing)
                        }
                    }
                }
            }
        }
        .navigationTitle(trackName)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func sectorText(_ times: [Double?], _ i: Int) -> String {
        guard i < times.count, let t = times[i] else { return "--.---" }
        return String(format: "%.3f", t)
    }

    private func gapColor(_ gap: Double) -> Color {
        gap < 0 ? .green : gap > 0 ? .red : .secondary
    }

    private func legend(_ color: Color, _ title: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(title)
        }
    }
}

/// The lap's line, each stretch coloured by time gained (green) or lost (red)
/// against the reference. Game coordinates have y pointing up.
struct GapMapView: View {
    let comparison: LapComparison
    private let stretchCount = LapComparison.minimumPoints

    var body: some View {
        Canvas { context, size in
            let xs = comparison.lap.xs.map(CGFloat.init)
            let ys = comparison.lap.ys.map(CGFloat.init)
            guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() else { return }
            let inset: CGFloat = 28 // room for the sector labels
            let scale = min((size.width - inset * 2) / max(maxX - minX, 1),
                            (size.height - inset * 2) / max(maxY - minY, 1))
            let offsetX = (size.width - (maxX - minX) * scale) / 2
            let offsetY = (size.height - (maxY - minY) * scale) / 2
            func point(_ i: Int) -> CGPoint {
                CGPoint(x: offsetX + (xs[i] - minX) * scale,
                        y: size.height - offsetY - (ys[i] - minY) * scale)
            }

            let changes = comparison.stretchChanges(count: stretchCount)
            // A tenth of a second over one stretch is a big swing at this length.
            let full = 0.1
            let n = xs.count
            for s in 0..<stretchCount {
                let start = s * n / stretchCount
                let end = min((s + 1) * n / stretchCount, n - 1)
                var path = Path()
                path.move(to: point(start))
                for i in start...end where i > start { path.addLine(to: point(i)) }
                let change = changes[s]
                let strength = min(abs(change) / full, 1)
                let color: Color = abs(change) < 0.005
                    ? Color.gray.opacity(0.6)
                    : (change < 0 ? Color.green : Color.red).opacity(0.35 + 0.65 * strength)
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            }

            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            for (index, i) in comparison.sectorStarts.enumerated() {
                // Across the track: perpendicular to its direction here.
                let p = point(i), before = point(max(i - 3, 0)), after = point(min(i + 3, n - 1))
                let dx = after.x - before.x, dy = after.y - before.y
                let length = max(hypot(dx, dy), 0.001)
                var normal = CGVector(dx: -dy / length, dy: dx / length)
                // The label goes on the side facing away from the map's centre.
                if normal.dx * (p.x - center.x) + normal.dy * (p.y - center.y) < 0 {
                    normal = CGVector(dx: -normal.dx, dy: -normal.dy)
                }
                var line = Path()
                line.move(to: CGPoint(x: p.x - normal.dx * 9, y: p.y - normal.dy * 9))
                line.addLine(to: CGPoint(x: p.x + normal.dx * 9, y: p.y + normal.dy * 9))
                context.stroke(line, with: .color(.yellow), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                context.draw(
                    Text("S\(index + 2)").font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(.yellow),
                    at: CGPoint(x: p.x + normal.dx * 20, y: p.y + normal.dy * 20)
                )
            }

            let start = point(0)
            context.fill(Path(ellipseIn: CGRect(x: start.x - 5, y: start.y - 5, width: 10, height: 10)), with: .color(.white))
        }
    }
}
