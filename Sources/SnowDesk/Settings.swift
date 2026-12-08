import Foundation
import CoreGraphics

/// Пользовательские настройки. Всё хранится в UserDefaults и переживает перезапуск.
final class Settings {
    static let shared = Settings()
    private let d = UserDefaults.standard

    private func bool(_ k: String, _ def: Bool) -> Bool { d.object(forKey: k) as? Bool ?? def }
    private func int(_ k: String, _ def: Int, _ count: Int) -> Int {
        let v = d.object(forKey: k) as? Int ?? def
        return max(0, min(count - 1, v))
    }

    // MARK: Снег

    var snowing: Bool { get { bool("snowing", true) } set { d.set(newValue, forKey: "snowing") } }
    var intensity: Int { get { int("intensity", 1, Settings.intensityNames.count) } set { d.set(newValue, forKey: "intensity") } }
    var flakeSize: Int { get { int("flakeSize", 1, Settings.flakeSizeNames.count) } set { d.set(newValue, forKey: "flakeSize") } }
    var fallSpeed: Int { get { int("fallSpeed", 1, Settings.fallSpeedNames.count) } set { d.set(newValue, forKey: "fallSpeed") } }
    var wind: Int { get { int("wind", 3, Settings.windNames.count) } set { d.set(newValue, forKey: "wind") } }
    var windStrength: Int { get { int("windStrength", 1, Settings.windStrengthNames.count) } set { d.set(newValue, forKey: "windStrength") } }
    var driftHeight: Int { get { int("driftHeight", 1, Settings.driftHeightNames.count) } set { d.set(newValue, forKey: "driftHeight") } }
    var drifts: Bool { get { bool("drifts", true) } set { d.set(newValue, forKey: "drifts") } }
    var cursorWind: Bool { get { bool("cursorWind", true) } set { d.set(newValue, forKey: "cursorWind") } }
    var cursorDrifts: Bool { get { bool("cursorDrifts", true) } set { d.set(newValue, forKey: "cursorDrifts") } }
    var clickSnowballs: Bool { get { bool("clickSnowballs", true) } set { d.set(newValue, forKey: "clickSnowballs") } }
    var groundHeight: Int { get { int("groundHeight", 2, Settings.groundHeightNames.count) } set { d.set(newValue, forKey: "groundHeight") } }

    // MARK: Гирлянда

    var garland: Bool { get { bool("garland", true) } set { d.set(newValue, forKey: "garland") } }
    var garlandScheme: Int { get { int("garlandScheme", 0, Settings.garlandSchemeNames.count) } set { d.set(newValue, forKey: "garlandScheme") } }
    var garlandMode: Int { get { int("garlandMode", 1, Settings.garlandModeNames.count) } set { d.set(newValue, forKey: "garlandMode") } }
    var garlandSpeed: Int { get { int("garlandSpeed", 1, Settings.garlandSpeedNames.count) } set { d.set(newValue, forKey: "garlandSpeed") } }
    var garlandBrightness: Int { get { int("garlandBrightness", 2, Settings.garlandBrightnessNames.count) } set { d.set(newValue, forKey: "garlandBrightness") } }

    // MARK: Гномики

    var gnomes: Bool { get { bool("gnomes", true) } set { d.set(newValue, forKey: "gnomes") } }
    var gnomeFrequency: Int { get { int("gnomeFrequency", 1, Settings.gnomeFrequencyNames.count) } set { d.set(newValue, forKey: "gnomeFrequency") } }

    // MARK: Варианты

    static let intensityNames = ["Лёгкий снежок", "Снегопад", "Метель", "Буран"]
    static let densities: [CGFloat] = [110, 280, 750, 1300]

    static let flakeSizeNames = ["Мелкие", "Обычные", "Крупные", "Хлопья"]
    static let flakeSizes: [CGFloat] = [0.65, 1, 1.4, 1.9]

    static let fallSpeedNames = ["Медленно", "Обычно", "Быстро", "Очень быстро"]
    static let fallSpeeds: [CGFloat] = [0.55, 1, 1.5, 2.2]

    static let windNames = ["Штиль", "Ветер влево", "Ветер вправо", "Порывистый ветер"]
    static let windStrengthNames = ["Слабый", "Средний", "Сильный"]
    static let windStrengths: [CGFloat] = [0.5, 1, 2]

    static let driftHeightNames = ["Тонкий слой", "Средние", "Высокие", "Огромные"]
    /// Предельная высота сугроба на окне.
    static let driftHeights: [CGFloat] = [12, 30, 48, 75]

    static let groundHeightNames = ["Без сугробов", "Низкие", "Средние", "Высокие", "Огромные"]
    /// Предельная высота сугробов внизу экрана. Они лежат над Dock, поэтому его не закрывают.
    static let groundHeights: [CGFloat] = [0, 16, 36, 60, 100]

    static let garlandSchemeNames = ["Разноцветная", "Тёплый белый", "Холодный голубой", "Красно-зелёная", "Золотая", "Розово-фиолетовая"]
    static let garlandModeNames = ["Горит постоянно", "Мерцание", "Бегущие огни", "Дыхание", "Попеременно", "Волна"]
    static let garlandSpeedNames = ["Медленно", "Обычно", "Быстро"]
    static let garlandSpeeds: [CGFloat] = [0.5, 1, 2]
    static let garlandBrightnessNames = ["25 %", "50 %", "75 %", "100 %"]
    static let garlandBrightness: [CGFloat] = [0.25, 0.5, 0.75, 1]

    static let gnomeFrequencyNames = ["Редко (раз в 8–12 мин)", "Иногда (раз в 3–7 мин)", "Часто (раз в 1,5–3 мин)"]
    static let gnomeIntervals: [ClosedRange<Double>] = [480...720, 200...400, 90...180]
}
