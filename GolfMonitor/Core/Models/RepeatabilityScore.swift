import Foundation

enum RepeatabilityMetric: String, CaseIterable, Identifiable, Equatable {
    case ballSpeed
    case launchAngle
    case tempo

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ballSpeed: return "Ball speed"
        case .launchAngle: return "Launch angle"
        case .tempo: return "Tempo"
        }
    }

    var unit: String {
        switch self {
        case .ballSpeed: return "mph"
        case .launchAngle: return "°"
        case .tempo: return ":1"
        }
    }

    var referenceCoefficientOfVariation: Double {
        switch self {
        case .ballSpeed: return 0.05
        case .launchAngle: return 0.15
        case .tempo: return 0.10
        }
    }

    func value(from shot: Shot) -> Double? {
        let value: Double
        switch self {
        case .ballSpeed:
            value = shot.ballSpeedMph
        case .launchAngle:
            guard shot.hasLaunchData else { return nil }
            value = shot.launchAngleDeg
        case .tempo:
            value = shot.tempoRatio
        }
        guard value.isFinite, value > 0 else { return nil }
        return value
    }
}

enum RepeatabilityRange: String, CaseIterable, Identifiable {
    case last5Sessions
    case last10Sessions
    case all

    var id: String { rawValue }

    var title: String {
        switch self {
        case .last5Sessions: return "Last 5 sessions"
        case .last10Sessions: return "Last 10 sessions"
        case .all: return "All sessions"
        }
    }

    var sessionLimit: Int? {
        switch self {
        case .last5Sessions: return 5
        case .last10Sessions: return 10
        case .all: return nil
        }
    }
}

enum RepeatabilityConfidence: String, Equatable {
    case low
    case moderate
    case high

    var title: String {
        switch self {
        case .low: return "Low"
        case .moderate: return "Moderate"
        case .high: return "High"
        }
    }
}

struct RepeatabilityMetricScore: Identifiable {
    let metric: RepeatabilityMetric
    let count: Int
    let coefficientOfVariation: Double
    let score: Int

    var id: String { metric.rawValue }
}

struct RepeatabilitySnapshot {
    let score: Int?
    let metricScores: [RepeatabilityMetricScore]
    let limitingMetric: RepeatabilityMetric?
    let confidence: RepeatabilityConfidence?

    var hasEnoughData: Bool {
        metricScores.filter { $0.count >= 6 }.count >= 2
    }

    static func make(shots: [Shot], sessions: [PracticeSession], club: Club,
                     range: RepeatabilityRange) -> RepeatabilitySnapshot {
        let rangeShots: [Shot]
        if let limit = range.sessionLimit {
            let sessionIDs = Set(sessions.sorted { $0.start > $1.start }.prefix(limit).map(\.id))
            rangeShots = shots.filter { shot in
                guard let sessionID = shot.sessionID else { return false }
                return sessionIDs.contains(sessionID)
            }
        } else {
            rangeShots = shots
        }

        let clubShots = rangeShots.filter { $0.club == club }
        let metricScores = RepeatabilityMetric.allCases.compactMap { metric -> RepeatabilityMetricScore? in
            let values = clubShots.compactMap { metric.value(from: $0) }
            guard values.count >= 2 else { return nil }
            let mean = values.reduce(0, +) / Double(values.count)
            guard mean > 0 else { return nil }
            let variance = values.reduce(0) { $0 + pow($1 - mean, 2) } / Double(values.count)
            let cv = sqrt(variance) / mean
            let rawScore = 100 * (1 - cv / metric.referenceCoefficientOfVariation)
            let score = Int(max(0, min(100, rawScore)).rounded())
            return RepeatabilityMetricScore(metric: metric, count: values.count,
                                            coefficientOfVariation: cv, score: score)
        }

        let scoreMetrics = metricScores.filter { $0.count >= 6 }
        guard scoreMetrics.count >= 2 else {
            return RepeatabilitySnapshot(score: nil, metricScores: metricScores,
                                         limitingMetric: nil, confidence: nil)
        }
        let score = Int((Double(scoreMetrics.map(\.score).reduce(0, +)) / Double(scoreMetrics.count)).rounded())
        let limiting = scoreMetrics.min { $0.score < $1.score }?.metric
        let minimumCount = scoreMetrics.map(\.count).min() ?? 0
        let confidence: RepeatabilityConfidence
        if minimumCount >= 20 {
            confidence = .high
        } else if minimumCount >= 10 {
            confidence = .moderate
        } else {
            confidence = .low
        }
        return RepeatabilitySnapshot(score: score, metricScores: metricScores,
                                     limitingMetric: limiting, confidence: confidence)
    }
}
