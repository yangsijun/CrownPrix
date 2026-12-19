import SwiftUI
import SpriteKit

enum HelmetColor: String, CaseIterable, Identifiable {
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

enum Livery: String, CaseIterable, Identifiable {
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
struct CarStyle: Equatable {
    var body: CarColor
    var helmet: HelmetColor
    var livery: Livery
    /// Colour of the livery's stripe or wings.
    var accent: CarColor
    /// 1–99, nil for none.
    var number: Int?

    static let standard = CarStyle(body: .red, helmet: .standard, livery: .plain, accent: .white, number: nil)

    /// What races and previews use.
    static var active: CarStyle {
        saved.allowed(isPro: ProStore.isProCached)
    }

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
        set {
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
        }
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
