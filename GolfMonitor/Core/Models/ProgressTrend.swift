import Foundation

enum ProgressMetric: String, CaseIterable, Identifiable {
    case ballSpeed
    case launch
    case carry
    case tempo

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ballSpeed: return "Ball speed"
        case .launch: return "Launch"
        case .carry: return "Carry"
        case .tempo: return "Tempo"
        }
    }

    var unit: String {
        switch self {
        case .ballSpeed: return "mph"
        case .launch: return "°"
        case .carry: return "yd"
        case .tempo: return ":1"
        }
    }

    var expectedNoise: Double {
        switch self {
        case .ballSpeed: return 3
        case .launch: return 2
        case .carry: return 10
        case .tempo: return 0.15
        }
    }

    func value(from shot: Shot) -> Double? {
        let value: Double
        switch self {
        case .ballSpeed:
            value = shot.ballSpeedMph
        case .launch:
            guard shot.hasLaunchData else { return nil }
            value = shot.launchAngleDeg
        case .carry:
            guard shot.hasLaunchData else { return nil }
            value = shot.carryYards
        case .tempo:
            value = shot.tempoRatio
        }
        guard value.isFinite && value > 0 else { return nil }
        return value
    }

    func format(_ value: Double) -> String {
        switch self {
        case .launch:
            return String(format: "%.1f°", value)
        case .tempo:
            return String(format: "%.2f:1", value)
        default:
            return String(format: "%.1f %@", value, unit)
        }
    }
}

enum ProgressRange: String, CaseIterable, Identifiable {
    case days30
    case days90
    case all

    var id: String { rawValue }

    var title: String {
        switch self {
        case .days30: return "30 days"
        case .days90: return "90 days"
        case .all: return "All time"
        }
    }

    func includes(_ date: Date, relativeTo now: Date) -> Bool {
        switch self {
        case .all:
            return true
        case .days30, .days90:
            let days = self == .days30 ? 30 : 90
            guard let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: now) else { return true }
            return date >= cutoff
        }
    }
}

struct ProgressTrendPoint: Identifiable {
    let date: Date
    let median: Double
    let lower: Double
    let upper: Double

    var id: Date { date }
}

enum ProgressChangeVerdict: Equatable {
    case insufficient
    case clearChange(direction: String, difference: Double)
    case noClearChange

    var title: String {
        switch self {
        case .insufficient: return "Not enough data"
        case .clearChange(let direction, _): return "Likely real change · \(direction)"
        case .noClearChange: return "No clear change yet"
        }
    }
}

struct ProgressTrendSnapshot {
    let points: [ProgressTrendPoint]
    let verdict: ProgressChangeVerdict
    let baselineCount: Int
    let recentCount: Int

    static func make(shots: [Shot], club: Club, metric: ProgressMetric,
                     range: ProgressRange = .all, now: Date = Date()) -> ProgressTrendSnapshot {
        let values = shots
            .filter { $0.club == club }
            .filter { range.includes($0.date, relativeTo: now) }
            .sorted { $0.date < $1.date }
            .compactMap { shot -> (date: Date, value: Double)? in
                guard let value = metric.value(from: shot) else { return nil }
                return (shot.date, value)
            }

        let window = 5
        var points: [ProgressTrendPoint] = []
        if values.count >= window {
            for index in (window - 1)..<values.count {
                let windowValues = values[(index - window + 1)...index].map(\.value)
                let median = percentile(windowValues, 0.5)
                let deviations = windowValues.map { abs($0 - median) }
                let mad = percentile(deviations, 0.5)
                let band = max(mad * 1.4826, metric.expectedNoise * 0.25)
                points.append(ProgressTrendPoint(date: values[index].date,
                                                 median: median,
                                                 lower: median - band,
                                                 upper: median + band))
            }
        }

        guard values.count >= 6 else {
            return ProgressTrendSnapshot(points: points, verdict: .insufficient,
                                         baselineCount: 0, recentCount: 0)
        }

        let split = values.count / 2
        let baseline = Array(values.prefix(split)).map(\.value)
        let recent = Array(values.suffix(values.count - split)).map(\.value)
        let delta = mean(recent) - mean(baseline)
        let uncertainty = metric.expectedNoise +
            1.645 * sqrt(variance(baseline) / Double(baseline.count) +
                         variance(recent) / Double(recent.count))

        let verdict: ProgressChangeVerdict
        if abs(delta) > uncertainty {
            let direction = delta > 0 ? "higher" : "lower"
            verdict = .clearChange(direction: direction, difference: delta)
        } else {
            verdict = .noClearChange
        }

        return ProgressTrendSnapshot(points: points, verdict: verdict,
                                     baselineCount: baseline.count, recentCount: recent.count)
    }

    private static func mean(_ values: [Double]) -> Double {
        values.reduce(0, +) / Double(values.count)
    }

    private static func variance(_ values: [Double]) -> Double {
        guard values.count > 1 else { return 0 }
        let average = mean(values)
        return values.reduce(0) { $0 + pow($1 - average, 2) } / Double(values.count - 1)
    }

    private static func percentile(_ values: [Double], _ fraction: Double) -> Double {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return 0 }
        let index = fraction * Double(sorted.count - 1)
        let lower = Int(floor(index))
        let upper = Int(ceil(index))
        if lower == upper { return sorted[lower] }
        let weight = index - Double(lower)
        return sorted[lower] * (1 - weight) + sorted[upper] * weight
    }
}

extension ProgressTrendSnapshot {
    static func personalBest(shots: [Shot], club: Club, metric: ProgressMetric) -> Double? {
        let values = shots.filter { $0.club == club }.compactMap { metric.value(from: $0) }
        guard !values.isEmpty else { return nil }
        switch metric {
        case .tempo:
            return values.min { abs($0 - 3.0) < abs($1 - 3.0) }
        case .ballSpeed, .launch, .carry:
            return values.max()
        }
    }

    static func personalBestDescription(_ value: Double, metric: ProgressMetric) -> String {
        "All-time personal best: \(metric.format(value))"
    }
}
