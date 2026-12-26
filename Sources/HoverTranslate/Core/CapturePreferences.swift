import Foundation

/// Settings and the capture loop use the same units, ranges and persisted keys.
struct CapturePreferences: Equatable {
    struct Parameter {
        let key: String
        let range: ClosedRange<Double>
        let step: Double
        let fallback: Double

        func read(from defaults: UserDefaults) -> Double {
            guard let number = defaults.object(forKey: key) as? NSNumber,
                  CFGetTypeID(number) != CFBooleanGetTypeID() else { return fallback }
            return valid(number.doubleValue)
        }

        func valid(_ value: Double) -> Double {
            guard range.contains(value), value.isFinite else { return fallback }
            let steps = ((value - range.lowerBound) / step).rounded()
            return min(range.upperBound, range.lowerBound + steps * step)
        }
    }

    static let widthSetting = Parameter(key: "captureWidth", range: 200...800, step: 50, fallback: 400)
    static let heightSetting = Parameter(key: "captureHeight", range: 60...300, step: 20, fallback: 120)
    static let intervalSetting = Parameter(key: "pollInterval", range: 0.1...1, step: 0.1, fallback: 0.2)

    var width: Double { didSet { width = Self.widthSetting.valid(width) } }
    var height: Double { didSet { height = Self.heightSetting.valid(height) } }
    var interval: Double { didSet { interval = Self.intervalSetting.valid(interval) } }
    var size: CGSize { CGSize(width: width, height: height) }

    init(defaults: UserDefaults) {
        width = Self.widthSetting.read(from: defaults)
        height = Self.heightSetting.read(from: defaults)
        interval = Self.intervalSetting.read(from: defaults)
    }

    func save(changesFrom old: Self, to defaults: UserDefaults) {
        if width != old.width { defaults.set(width, forKey: Self.widthSetting.key) }
        if height != old.height { defaults.set(height, forKey: Self.heightSetting.key) }
        if interval != old.interval { defaults.set(interval, forKey: Self.intervalSetting.key) }
    }
}
