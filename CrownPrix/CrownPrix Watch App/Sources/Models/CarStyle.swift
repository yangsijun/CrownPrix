import SwiftUI
import SpriteKit

nonisolated enum HelmetColor: String, Codable, CaseIterable, Identifiable {
    case standard, yellow, white, red, blue, green, orange, pink

    var id: String { rawValue }

    var swiftUIColor: Color {
        switch self {
        case .standard: return Color(white: 0.2)
        case .yellow:   return Color(red: 1.0, green: 0.85, blue: 0.0)
        case .white:    return .white
        case .red:      return .red
        case .blue:     return Color(red: 0.1, green: 0.45, blue: 1.0)
        case .green:    return Color(red: 0.1, green: 0.75, blue: 0.3)
        case .orange:   return .orange
        case .pink:     return Color(red: 1.0, green: 0.4, blue: 0.6)
        }
    }

    var skColor: SKColor { SKColor(swiftUIColor) }
}

nonisolated enum Livery: String, Codable, CaseIterable, Identifiable {
    case plain, stripe, wings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .plain:  return "Plain"
        case .stripe: return "Stripe"
        case .wings:  return "Wings"
        }
    }
}

/// How the player's car looks. The body colour is free; helmet, livery and
/// number are Pro, and stay standard without it whatever was saved before.
/// Both apps compile this file; the last pick on either device wins.
nonisolated struct CarStyle: Codable, Equatable {
    var body: CarColor
    var helmet: HelmetColor
    var livery: Livery
    /// Colour of the livery's stripe or wings.
    var accent: CarColor
    /// 1–99, nil for none.
    var number: Int?

    static let standard = CarStyle(body: .red, helmet: .standard, livery: .plain, accent: .white, number: nil)

    /// This style with the Pro parts reset unless the player has Pro.
    func allowed(isPro: Bool) -> CarStyle {
        guard !isPro else { return self }
        var style = CarStyle.standard
        style.body = body
        return style
    }

    /// The player's own choice, kept even while Pro is not active.
    static var saved: CarStyle {
        get {
            let d = UserDefaults.standard
            let number = d.object(forKey: Keys.number) as? Int
            return CarStyle(
                body: d.string(forKey: Keys.body).flatMap(CarColor.init) ?? standard.body,
                helmet: d.string(forKey: Keys.helmet).flatMap(HelmetColor.init) ?? standard.helmet,
                livery: d.string(forKey: Keys.livery).flatMap(Livery.init) ?? standard.livery,
                accent: d.string(forKey: Keys.accent).flatMap(CarColor.init) ?? standard.accent,
                number: number.flatMap { (1...99).contains($0) ? $0 : nil }
            )
        }
        set { save(newValue, changedAt: Date().timeIntervalSince1970) }
    }

    private static func save(_ newValue: CarStyle, changedAt: TimeInterval) {
        let d = UserDefaults.standard
        d.set(newValue.body.rawValue, forKey: Keys.body)
        d.set(newValue.helmet.rawValue, forKey: Keys.helmet)
        d.set(newValue.livery.rawValue, forKey: Keys.livery)
        d.set(newValue.accent.rawValue, forKey: Keys.accent)
        if let number = newValue.number {
            d.set(number, forKey: Keys.number)
        } else {
            d.removeObject(forKey: Keys.number)
        }
        // Last: an open garage reloads when this moves.
        d.set(changedAt, forKey: changedAtKey)
    }

    // MARK: - Sync between iPhone and Apple Watch

    static let changedAtKey = "carStyle.changedAt"

    /// When the saved style was picked: 0 for one saved before picks were
    /// timed, nil when nothing was ever picked.
    private static var changedAt: TimeInterval? {
        let d = UserDefaults.standard
        if let time = d.object(forKey: changedAtKey) as? Double { return time }
        return d.object(forKey: Keys.body) == nil ? nil : 0
    }

    /// The saved style for the other device, nil when nothing was picked here.
    static var syncPayload: [String: Any]? {
        guard let changedAt else { return nil }
        let style = saved
        return ["body": style.body.rawValue, "helmet": style.helmet.rawValue, "livery": style.livery.rawValue,
                "accent": style.accent.rawValue, "number": style.number ?? 0, "changedAt": changedAt]
    }

    /// Takes the other device's style if it was picked later than ours.
    static func receive(_ payload: [String: Any]) {
        guard let time = payload["changedAt"] as? Double, time > (changedAt ?? -1) else { return }
        let number = payload["number"] as? Int ?? 0
        save(CarStyle(
            body: (payload["body"] as? String).flatMap(CarColor.init) ?? standard.body,
            helmet: (payload["helmet"] as? String).flatMap(HelmetColor.init) ?? standard.helmet,
            livery: (payload["livery"] as? String).flatMap(Livery.init) ?? standard.livery,
            accent: (payload["accent"] as? String).flatMap(CarColor.init) ?? standard.accent,
            number: (1...99).contains(number) ? number : nil
        ), changedAt: time)
    }

    /// Where the number sits along the car, between the cockpit and the front wheels.
    static let numberX: CGFloat = 1.1

    /// The stripe runs nose to engine cover and breaks around the number,
    /// which would be lost on a stripe of its own colour.
    var stripeSpans: [ClosedRange<CGFloat>] {
        number == nil ? [-5.5...6] : [-5.5...(-1.5), 2.3...6]
    }

    /// Light bodies need dark numbers.
    var numberColor: Color { body.needsDarkCheckmark ? .black : .white }

    private enum Keys {
        // The colour picker before 3.0.0 used this key; keep it so a player's
        // colour comes back when they buy Pro.
        static let body = "selectedCarColor"
        static let helmet = "carStyle.helmet"
        static let livery = "carStyle.livery"
        static let accent = "carStyle.accent"
        static let number = "carStyle.number"
    }
}
