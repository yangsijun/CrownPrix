import Foundation

enum SectorConfig {
    struct TrackLayout {
        let startOffset: Double
        let sector1End: Double
        let sector2End: Double
    }

    // Timing line and sector lines from real qualifying position data (see
    // docs/dev-circuits.md). startOffset is 0 where the SVG already starts
    // within about 50 m of the timing line. Sepang keeps the F1 2022 game's
    // lines: no recent qualifying data exists.
    static func layout(for trackId: String) -> TrackLayout {
        switch trackId {
        case "albertpark":        return TrackLayout(startOffset: 0.00, sector1End: 0.331, sector2End: 0.602)
        case "shanghai":          return TrackLayout(startOffset: 0.00, sector1End: 0.261, sector2End: 0.549)
        case "suzuka":            return TrackLayout(startOffset: 0.00, sector1End: 0.379, sector2End: 0.814)
        case "bahrain":           return TrackLayout(startOffset: 0.00, sector1End: 0.332, sector2End: 0.739)
        case "jeddah":            return TrackLayout(startOffset: 0.00, sector1End: 0.340, sector2End: 0.673)
        case "miami":             return TrackLayout(startOffset: 0.974, sector1End: 0.337, sector2End: 0.685)
        case "gillesvilleneuve":  return TrackLayout(startOffset: 0.00, sector1End: 0.251, sector2End: 0.572)
        case "monaco":            return TrackLayout(startOffset: 0.045, sector1End: 0.319, sector2End: 0.740)
        case "catalunya":         return TrackLayout(startOffset: 0.00, sector1End: 0.348, sector2End: 0.728)
        case "redbull":           return TrackLayout(startOffset: 0.00, sector1End: 0.285, sector2End: 0.673)
        case "silverstone":       return TrackLayout(startOffset: 0.00, sector1End: 0.309, sector2End: 0.728)
        case "spa":               return TrackLayout(startOffset: 0.00, sector1End: 0.326, sector2End: 0.726)
        case "hungaroring":       return TrackLayout(startOffset: 0.00, sector1End: 0.398, sector2End: 0.747)
        case "zandvoort":         return TrackLayout(startOffset: 0.00, sector1End: 0.347, sector2End: 0.689)
        case "monza":             return TrackLayout(startOffset: 0.00, sector1End: 0.325, sector2End: 0.639)
        case "madring":           return TrackLayout(startOffset: 0.96, sector1End: 0.340, sector2End: 0.720)
        case "baku":              return TrackLayout(startOffset: 0.00, sector1End: 0.341, sector2End: 0.672)
        case "marinabay":         return TrackLayout(startOffset: 0.00, sector1End: 0.333, sector2End: 0.701)
        case "americas":          return TrackLayout(startOffset: 0.00, sector1End: 0.303, sector2End: 0.714)
        case "hermanosrodriguez": return TrackLayout(startOffset: 0.00, sector1End: 0.450, sector2End: 0.797)
        case "interlagos":        return TrackLayout(startOffset: 0.00, sector1End: 0.289, sector2End: 0.736)
        case "lasvegas":          return TrackLayout(startOffset: 0.00, sector1End: 0.274, sector2End: 0.550)
        case "losail":            return TrackLayout(startOffset: 0.955, sector1End: 0.387, sector2End: 0.680)
        case "abudhabi":          return TrackLayout(startOffset: 0.00, sector1End: 0.230, sector2End: 0.676)
        case "portimao":          return TrackLayout(startOffset: 0.00, sector1End: 0.318, sector2End: 0.671)
        case "sepang":            return TrackLayout(startOffset: 0.00, sector1End: 0.350, sector2End: 0.689)
        case "imola":             return TrackLayout(startOffset: 0.00, sector1End: 0.364, sector2End: 0.691)
        case "istanbul":          return TrackLayout(startOffset: 0.965, sector1End: 0.365, sector2End: 0.747)
        #if DEBUG
        case "dev":               return TrackLayout(startOffset: 0.00, sector1End: 0.332, sector2End: 0.739)
        #endif
        default:                  return TrackLayout(startOffset: 0.00, sector1End: 0.333, sector2End: 0.667)
        }
    }

    static func boundaries(for trackId: String, segmentCount: Int) -> [Int] {
        let l = layout(for: trackId)
        return [
            Int(Double(segmentCount) * l.sector1End),
            Int(Double(segmentCount) * l.sector2End)
        ]
    }
}
