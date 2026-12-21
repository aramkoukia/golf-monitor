import Foundation

struct SessionReportSnapshot {
    struct ClubConsistency {
        let club: Club
        let count: Int
        let ballSpeedStandardDeviationMph: Double
    }

    let measuredCount: Int
    let excludedCount: Int
    let bestCarryShot: Shot?
    let averageCarryYards: Double?
    let averageBallSpeedMph: Double?
    let consistency: ClubConsistency?
    let priorSessionCount: Int
    let carryChangeYards: Double?
    let ballSpeedChangeMph: Double?
    let insights: [String]

    static func make(session: PracticeSession, shots: [Shot], sessions: [PracticeSession],
                     includeLowConfidenceShots: Bool) -> SessionReportSnapshot {
        let sessionShots = shots.filter { $0.sessionID == session.id && $0.hasLaunchData }
        let usable = sessionShots.filter {
            $0.shouldIncludeInTrends(includeLowConfidenceShots: includeLowConfidenceShots)
        }
        let excluded = sessionShots.count - usable.count
        let averageCarry = average(usable.map(\.carryYards))
        let averageSpeed = average(usable.map(\.ballSpeedMph))
        let best = usable.max { $0.carryYards < $1.carryYards }

        let consistency = Club.allCases.compactMap { club -> ClubConsistency? in
            let clubShots = usable.filter { $0.club == club }
            guard clubShots.count >= 2 else { return nil }
            return ClubConsistency(club: club, count: clubShots.count,
                                   ballSpeedStandardDeviationMph: standardDeviation(clubShots.map(\.ballSpeedMph)))
        }.sorted { lhs, rhs in
            if lhs.count != rhs.count { return lhs.count > rhs.count }
            return lhs.club.bagOrder < rhs.club.bagOrder
        }.first

        let priorSessions = sessions
            .filter { $0.id != session.id && $0.start < session.start }
            .sorted { $0.start > $1.start }
            .prefix(5)
        let priorShots = priorSessions.flatMap { prior in
            shots.filter {
                $0.sessionID == prior.id && $0.hasLaunchData &&
                $0.shouldIncludeInTrends(includeLowConfidenceShots: includeLowConfidenceShots)
            }
        }
        let priorAverageCarry = average(priorShots.map(\.carryYards))
        let priorAverageSpeed = average(priorShots.map(\.ballSpeedMph))

        var insights: [String] = []
        if let best {
            insights.append("Best measured carry was \(Int(best.carryYards.rounded())) yards with a \(best.club.rawValue).")
        } else {
            insights.append("No trusted measured shots were available for this session.")
        }
        if let consistency {
            insights.append("\(consistency.club.rawValue) ball speed was consistent within \(String(format: "%.1f", consistency.ballSpeedStandardDeviationMph)) mph standard deviation across \(consistency.count) shots.")
        } else {
            insights.append("Hit at least two quality shots with the same club to see a repeatability summary.")
        }
        if let averageCarry, let priorAverageCarry, !priorSessions.isEmpty, !priorShots.isEmpty {
            let change = averageCarry - priorAverageCarry
            let direction = abs(change) < 2 ? "was about the same as" : (change > 0 ? "was higher than" : "was lower than")
            insights.append("Average carry \(direction) the last \(priorSessions.count) session\(priorSessions.count == 1 ? "" : "s") by \(Int(abs(change).rounded())) yards.")
        } else if let averageSpeed {
            insights.append("Average measured ball speed was \(Int(averageSpeed.rounded())) mph.")
        } else {
            insights.append("Record more measured shots in a future session to build a comparison.")
        }

        return SessionReportSnapshot(
            measuredCount: usable.count,
            excludedCount: excluded,
            bestCarryShot: best,
            averageCarryYards: averageCarry,
            averageBallSpeedMph: averageSpeed,
            consistency: consistency,
            priorSessionCount: priorSessions.count,
            carryChangeYards: averageCarry.flatMap { current in priorAverageCarry.map { current - $0 } },
            ballSpeedChangeMph: averageSpeed.flatMap { current in priorAverageSpeed.map { current - $0 } },
            insights: Array(insights.prefix(3))
        )
    }

    private static func average(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }

    private static func standardDeviation(_ values: [Double]) -> Double {
        guard values.count > 1, let mean = average(values) else { return 0 }
        let variance = values.reduce(0) { $0 + pow($1 - mean, 2) } / Double(values.count)
        return sqrt(variance)
    }
}
