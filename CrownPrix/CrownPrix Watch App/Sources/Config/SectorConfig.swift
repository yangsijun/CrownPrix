import Foundation

enum SectorConfig {
    struct TrackLayout {
        let startOffset: Double
        let sector1End: Double
        let sector2End: Double
    }

    // Every track SVG starts on its start line (bacinger geometry with the
    // start and sector lines carried over from the earlier telemetry data),
    // so startOffset is 0. Istanbul and Madrid still use even thirds.
    static func layout(for trackId: String) -> TrackLayout {
        switch trackId {
        case "albertpark":        return TrackLayout(startOffset: 0.00, sector1End: 0.332, sector2End: 0.680)
        case "shanghai":          return TrackLayout(startOffset: 0.00, sector1End: 0.272, sector2End: 0.695)
        case "suzuka":            return TrackLayout(startOffset: 0.00, sector1End: 0.330, sector2End: 0.671)
        case "bahrain":           return TrackLayout(startOffset: 0.00, sector1End: 0.300, sector2End: 0.685)
        case "jeddah":            return TrackLayout(startOffset: 0.00, sector1End: 0.331, sector2End: 0.663)
        case "miami":             return TrackLayout(startOffset: 0.00, sector1End: 0.325, sector2End: 0.662)
        case "gillesvilleneuve":  return TrackLayout(startOffset: 0.00, sector1End: 0.353, sector2End: 0.681)
        case "monaco":            return TrackLayout(startOffset: 0.00, sector1End: 0.278, sector2End: 0.649)
        case "catalunya":         return TrackLayout(startOffset: 0.00, sector1End: 0.335, sector2End: 0.681)
        case "redbull":           return TrackLayout(startOffset: 0.00, sector1End: 0.334, sector2End: 0.678)
        case "silverstone":       return TrackLayout(startOffset: 0.00, sector1End: 0.313, sector2End: 0.708)
        case "spa":               return TrackLayout(startOffset: 0.00, sector1End: 0.293, sector2End: 0.688)
        case "hungaroring":       return TrackLayout(startOffset: 0.00, sector1End: 0.329, sector2End: 0.673)
        case "zandvoort":         return TrackLayout(startOffset: 0.00, sector1End: 0.296, sector2End: 0.681)
        case "monza":             return TrackLayout(startOffset: 0.00, sector1End: 0.353, sector2End: 0.678)
        case "madring":           return TrackLayout(startOffset: 0.00, sector1End: 0.338, sector2End: 0.665)
        case "baku":              return TrackLayout(startOffset: 0.00, sector1End: 0.237, sector2End: 0.639)
        case "marinabay":         return TrackLayout(startOffset: 0.00, sector1End: 0.294, sector2End: 0.737)
        case "americas":          return TrackLayout(startOffset: 0.00, sector1End: 0.236, sector2End: 0.642)
        case "hermanosrodriguez": return TrackLayout(startOffset: 0.00, sector1End: 0.300, sector2End: 0.687)
        case "interlagos":        return TrackLayout(startOffset: 0.00, sector1End: 0.244, sector2End: 0.725)
        case "lasvegas":          return TrackLayout(startOffset: 0.00, sector1End: 0.453, sector2End: 0.742)
        case "losail":            return TrackLayout(startOffset: 0.00, sector1End: 0.351, sector2End: 0.691)
        case "abudhabi":          return TrackLayout(startOffset: 0.00, sector1End: 0.273, sector2End: 0.626)
        case "portimao":          return TrackLayout(startOffset: 0.00, sector1End: 0.310, sector2End: 0.670)
        case "sepang":            return TrackLayout(startOffset: 0.00, sector1End: 0.350, sector2End: 0.689)
        case "imola":             return TrackLayout(startOffset: 0.00, sector1End: 0.366, sector2End: 0.691)
        // Istanbul's source has no sector data: equal thirds by distance.
        case "istanbul":          return TrackLayout(startOffset: 0.00, sector1End: 0.333, sector2End: 0.666)
        #if DEBUG
        case "dev":               return TrackLayout(startOffset: 0.00, sector1End: 0.299, sector2End: 0.683)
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
