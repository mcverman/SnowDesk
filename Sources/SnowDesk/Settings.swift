import Foundation
import CoreGraphics

/// Пользовательские настройки, хранятся в UserDefaults.
final class Settings {
    static let shared = Settings()
    private let d = UserDefaults.standard

    private func bool(_ k: String, _ def: Bool) -> Bool { d.object(forKey: k) as? Bool ?? def }
    private func int(_ k: String, _ def: Int) -> Int { d.object(forKey: k) as? Int ?? def }

    var snowing: Bool { get { bool("snowing", true) } set { d.set(newValue, forKey: "snowing") } }
    /// 0 — лёгкий, 1 — снегопад, 2 — метель
    var intensity: Int { get { int("intensity", 1) } set { d.set(newValue, forKey: "intensity") } }
    /// 0 — штиль, 1 — влево, 2 — вправо, 3 — порывистый
    var wind: Int { get { int("wind", 3) } set { d.set(newValue, forKey: "wind") } }
    var drifts: Bool { get { bool("drifts", true) } set { d.set(newValue, forKey: "drifts") } }
    var garland: Bool { get { bool("garland", true) } set { d.set(newValue, forKey: "garland") } }
    var cursorWind: Bool { get { bool("cursorWind", true) } set { d.set(newValue, forKey: "cursorWind") } }

    static let intensityNames = ["Лёгкий снежок", "Снегопад", "Метель"]
    static let densities: [CGFloat] = [110, 280, 750]
    static let windNames = ["Штиль", "Ветер влево", "Ветер вправо", "Порывистый ветер"]
}
