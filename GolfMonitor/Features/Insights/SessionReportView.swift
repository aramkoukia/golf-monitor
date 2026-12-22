import SwiftUI
import UIKit

struct SessionReportView: View {
    let sessionID: UUID

    @EnvironmentObject private var store: ShotStore
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss
    @State private var shareItem: SessionCardShareItem?

    private var session: PracticeSession? { store.session(id: sessionID) }

    private var report: SessionReportSnapshot? {
        guard let session else { return nil }
        return SessionReportSnapshot.make(session: session, shots: store.shots, sessions: store.sessions,
                                          includeLowConfidenceShots: true)
    }

    private var measuredSessionShots: [Shot] {
        guard let session else { return [] }
        return store.shots.filter { $0.sessionID == session.id && $0.hasLaunchData }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                NightRangeBackground()
                if let session, let report {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(session.title.isEmpty ? "Session report" : session.title)
                                    .font(.title2.bold())
                                Text(session.start, style: .date)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }

                            if measuredSessionShots.isEmpty {
                                ContentUnavailableView("No measured shots",
                                                       systemImage: "figure.golf",
                                                       description: Text("This session does not contain measured launch data."))
                                    .padding(.vertical, 24)
                            } else {
                                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                                    reportCard("Measured shots*", "\(measuredSessionShots.count)", "figure.golf")
                                    if let carry = report.averageCarryYards {
                                        reportCard("Avg carry", formatDistance(yards: carry, settings: settings), "arrow.up.right")
                                    }
                                    if let speed = report.averageBallSpeedMph {
                                        reportCard("Avg ball speed", formatSpeed(mph: speed, settings: settings), "speedometer")
                                    }
                                    if let consistency = report.consistency {
                                        reportCard("Speed consistency", String(format: "%.1f mph", consistency.ballSpeedStandardDeviationMph),
                                                   "chart.xyaxis.line")
                                    }
                                }

                                if let best = report.bestCarryShot {
                                    VStack(alignment: .leading, spacing: 10) {
                                        Text("Best shot").font(.headline)
                                        Text("\(best.club.rawValue) · \(formatDistance(yards: best.carryYards, settings: settings))")
                                            .font(.title3.bold())
                                        Text("\(confidenceText(for: best))*")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        if let thumbnail = store.thumbnail(for: best.id) {
                                            Image(uiImage: thumbnail)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(height: 180)
                                                .clipped()
                                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                        }
                                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                                            reportCard("Ball speed", formatSpeed(mph: best.ballSpeedMph, settings: settings), "speedometer")
                                            reportCard("Launch", String(format: "%.1f°", best.launchAngleDeg), "angle")
                                            if best.clubSpeedMph > 0 {
                                                reportCard("Club speed", formatSpeed(mph: best.clubSpeedMph, settings: settings), "figure.golf")
                                            }
                                            if best.tempoRatio > 0 {
                                                reportCard("Tempo", String(format: "%.1f:1", best.tempoRatio), "metronome")
                                            }
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .insightPanel()
                                }

                                let highCount = measuredSessionShots.filter { !$0.hasQualityFlags }.count
                                let lowCount = measuredSessionShots.count - highCount
                                Text("* \(highCount) high confidence · \(lowCount) low confidence")
                                    .font(.caption)
                                    .foregroundStyle(Theme.Palette.caution)
                                Text("Low-confidence shots are included in this shared card.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding()
                    }
                } else {
                    ContentUnavailableView("Session unavailable", systemImage: "calendar.badge.exclamationmark")
                }
            }
            .navigationTitle("Report")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        shareSessionCard()
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .disabled(session == nil || measuredSessionShots.isEmpty)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(item: $shareItem) { item in
                ShareSheet(items: [item.image])
            }
        }
    }

    private func shareSessionCard() {
        guard let session, !measuredSessionShots.isEmpty else { return }
        let report = SessionReportSnapshot.make(session: session,
                                                shots: store.shots,
                                                sessions: store.sessions,
                                                includeLowConfidenceShots: true)

        let bestText: String?
        let bestConfidenceText: String?
        let bestBallSpeed: String?
        let bestLaunch: String?
        let bestClubSpeed: String?
        let bestTempo: String?
        if let best = report.bestCarryShot {
            bestText = "\(best.club.rawValue) · \(formatDistance(yards: best.carryYards, settings: settings))"
            bestConfidenceText = "\(confidenceText(for: best))*"
            bestBallSpeed = formatSpeed(mph: best.ballSpeedMph, settings: settings)
            bestLaunch = String(format: "%.1f°", best.launchAngleDeg)
            bestClubSpeed = best.clubSpeedMph > 0 ? formatSpeed(mph: best.clubSpeedMph, settings: settings) : nil
            bestTempo = best.tempoRatio > 0 ? String(format: "%.1f:1", best.tempoRatio) : nil
        } else {
            bestText = nil
            bestConfidenceText = nil
            bestBallSpeed = nil
            bestLaunch = nil
            bestClubSpeed = nil
            bestTempo = nil
        }

        let highCount = measuredSessionShots.filter { !$0.hasQualityFlags }.count
        let lowCount = measuredSessionShots.count - highCount
        let thumbnail = report.bestCarryShot.flatMap { store.thumbnail(for: $0.id) }

        let card = SessionShareCard(
            title: session.title.isEmpty ? "Session report" : session.title,
            date: session.start.formatted(date: .abbreviated, time: .omitted),
            measuredShots: "\(measuredSessionShots.count)",
            confidenceSummary: "* \(highCount) high · \(lowCount) low confidence",
            averageCarry: report.averageCarryYards.map { formatDistance(yards: $0, settings: settings) },
            averageSpeed: report.averageBallSpeedMph.map { formatSpeed(mph: $0, settings: settings) },
            consistency: report.consistency.map {
                String(format: "%.1f mph", $0.ballSpeedStandardDeviationMph)
            },
            bestShot: bestText,
            bestConfidence: bestConfidenceText,
            bestBallSpeed: bestBallSpeed,
            bestLaunch: bestLaunch,
            bestClubSpeed: bestClubSpeed,
            bestTempo: bestTempo,
            thumbnail: thumbnail
        )
        let renderer = ImageRenderer(content: card)
        renderer.scale = 1
        guard let image = renderer.uiImage else { return }
        shareItem = SessionCardShareItem(image: image)
    }

    private func confidenceText(for shot: Shot) -> String {
        let level = shot.hasQualityFlags ? "Low confidence" : "High confidence"
        if let quality = shot.trackingQuality {
            return "\(level) · tracking \(Int((quality * 100).rounded()))%"
        }
        return level
    }

    private func reportCard(_ title: String, _ value: String, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon).foregroundStyle(Theme.Palette.plasma)
            Text(title.uppercased()).font(.caption2.bold()).foregroundStyle(.secondary)
            Text(value).font(.headline.monospacedDigit()).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
        .padding()
        .insightPanel()
    }

    private func comparison(_ report: SessionReportSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Change vs last \(report.priorSessionCount) session\(report.priorSessionCount == 1 ? "" : "s")").font(.headline)
            if let change = report.carryChangeYards {
                Text("Carry: \(changeSummary(change, isCarry: true))")
                    .font(.subheadline)
            }
            if let change = report.ballSpeedChangeMph {
                Text("Ball speed: \(changeSummary(change, isCarry: false))")
                    .font(.subheadline)
            }
            Text("Differences within measurement noise are not treated as a confirmed improvement.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .insightPanel()
    }

    private func changeSummary(_ change: Double, isCarry: Bool) -> String {
        if abs(change) < (isCarry ? 2 : 1) {
            return "about the same"
        }
        let sign = change > 0 ? "+" : "−"
        if isCarry {
            return "\(sign)\(formatDistance(yards: abs(change), settings: settings))"
        }
        return "\(sign)\(String(format: "%.1f %@", settings.speedValue(mph: abs(change)), settings.speedUnitLabel))"
    }
}

private struct SessionCardShareItem: Identifiable {
    let id = UUID()
    let image: UIImage
}

private struct SessionShareCard: View {
    let title: String
    let date: String
    let measuredShots: String
    let confidenceSummary: String
    let averageCarry: String?
    let averageSpeed: String?
    let consistency: String?
    let bestShot: String?
    let bestConfidence: String?
    let bestBallSpeed: String?
    let bestLaunch: String?
    let bestClubSpeed: String?
    let bestTempo: String?
    let thumbnail: UIImage?

    var body: some View {
        ZStack {
            LinearGradient(colors: [
                Color(red: 0.035, green: 0.055, blue: 0.09),
                Color(red: 0.075, green: 0.11, blue: 0.16)
            ], startPoint: .topLeading, endPoint: .bottomTrailing)

            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("GOLF MONITOR")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(red: 0.3, green: 0.95, blue: 0.72))
                    Text(title)
                        .font(.system(size: 68, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                    Text(date)
                        .font(.system(size: 34, weight: .medium))
                        .foregroundStyle(.white.opacity(0.72))
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 24) {
                    cardStat(title: "Measured shots", value: measuredShots)
                    if let averageCarry {
                        cardStat(title: "Average carry", value: averageCarry)
                    }
                    if let averageSpeed {
                        cardStat(title: "Average ball speed", value: averageSpeed)
                    }
                    if let consistency {
                        cardStat(title: "Speed consistency", value: consistency)
                    }
                }
                Text(confidenceSummary)
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.78))

                if let bestShot {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("BEST SHOT")
                            .font(.system(size: 26, weight: .bold))
                            .foregroundStyle(.white.opacity(0.62))
                        Text(bestShot)
                            .font(.system(size: 48, weight: .bold))
                            .foregroundStyle(.white)
                        if let bestConfidence {
                            Text(bestConfidence)
                                .font(.system(size: 26, weight: .medium))
                                .foregroundStyle(.white.opacity(0.72))
                        }
                        if let thumbnail {
                            Image(uiImage: thumbnail)
                                .resizable()
                                .scaledToFill()
                                .frame(height: 260)
                                .clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 20))
                        }
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 18) {
                            if let bestBallSpeed { cardStat(title: "Ball speed", value: bestBallSpeed) }
                            if let bestLaunch { cardStat(title: "Launch", value: bestLaunch) }
                            if let bestClubSpeed { cardStat(title: "Club speed", value: bestClubSpeed) }
                            if let bestTempo { cardStat(title: "Tempo", value: bestTempo) }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(36)
                    .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 28))
                }

                Spacer()

                Text("Low-confidence shots are included for sharing. Distance and launch values are estimates; not a statement of exact performance.")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(.white.opacity(0.58))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(72)
        }
        .frame(width: 1080, height: 1350)
    }

    private func cardStat(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title.uppercased())
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(.white.opacity(0.62))
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Text(value)
                .font(.system(size: 46, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .leading)
        .padding(30)
        .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 28))
    }
}
