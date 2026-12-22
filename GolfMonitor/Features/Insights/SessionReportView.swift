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
                                          includeLowConfidenceShots: settings.includeLowConfidenceShots)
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

                            if report.measuredCount == 0 {
                                ContentUnavailableView("No trusted measured shots",
                                                       systemImage: "checkmark.shield",
                                                       description: Text("End the session or adjust Data quality in Profile to include flagged shots."))
                                    .padding(.vertical, 24)
                            } else {
                                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                                    reportCard("Trusted shots", "\(report.measuredCount)", "checkmark.shield")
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
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text("Best shot").font(.headline)
                                        Text("\(best.club.rawValue) · \(formatDistance(yards: best.carryYards, settings: settings))")
                                            .font(.title3.bold())
                                        if let quality = best.trackingQuality {
                                            Text("Tracking confidence \(Int((quality * 100).rounded()))%")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .insightPanel()
                                }

                                VStack(alignment: .leading, spacing: 10) {
                                    Text("Session insights").font(.headline)
                                    ForEach(Array(report.insights.indices), id: \.self) { index in
                                        let insight = report.insights[index]
                                        HStack(alignment: .top, spacing: 8) {
                                            Image(systemName: "sparkles")
                                                .foregroundStyle(Theme.Palette.plasma)
                                            Text(insight)
                                        }
                                        .font(.subheadline)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .insightPanel()

                                if report.priorSessionCount > 0 {
                                    comparison(report)
                                }
                            }

                            if report.excludedCount > 0 {
                                Label("\(report.excludedCount) flagged shot\(report.excludedCount == 1 ? "" : "s") excluded",
                                      systemImage: "exclamationmark.triangle.fill")
                                    .font(.caption)
                                    .foregroundStyle(Theme.Palette.caution)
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
                    .disabled(session == nil || report == nil || report?.measuredCount == 0)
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
        guard let session, let report, report.measuredCount > 0 else { return }

        let bestText: String?
        let bestConfidenceText: String?
        if let best = report.bestCarryShot {
            bestText = "\(best.club.rawValue) · \(formatDistance(yards: best.carryYards, settings: settings))"
            if let quality = best.trackingQuality {
                bestConfidenceText = "Tracking confidence \(Int((quality * 100).rounded()))%"
            } else {
                bestConfidenceText = nil
            }
        } else {
            bestText = nil
            bestConfidenceText = nil
        }

        let card = SessionShareCard(
            title: session.title.isEmpty ? "Session report" : session.title,
            date: session.start.formatted(date: .abbreviated, time: .omitted),
            trustedShots: "\(report.measuredCount)",
            averageCarry: report.averageCarryYards.map { formatDistance(yards: $0, settings: settings) },
            averageSpeed: report.averageBallSpeedMph.map { formatSpeed(mph: $0, settings: settings) },
            consistency: report.consistency.map {
                String(format: "%.1f mph", $0.ballSpeedStandardDeviationMph)
            },
            bestShot: bestText,
            bestConfidence: bestConfidenceText
        )
        let renderer = ImageRenderer(content: card)
        renderer.scale = 1
        guard let image = renderer.uiImage else { return }
        shareItem = SessionCardShareItem(image: image)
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
    let trustedShots: String
    let averageCarry: String?
    let averageSpeed: String?
    let consistency: String?
    let bestShot: String?
    let bestConfidence: String?

    var body: some View {
        ZStack {
            LinearGradient(colors: [
                Color(red: 0.035, green: 0.055, blue: 0.09),
                Color(red: 0.075, green: 0.11, blue: 0.16)
            ], startPoint: .topLeading, endPoint: .bottomTrailing)

            VStack(alignment: .leading, spacing: 52) {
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
                    cardStat(title: "Trusted shots", value: trustedShots)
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
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(36)
                    .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 28))
                }

                Spacer()

                Text("Trusted measured shots only. Distance and launch values are estimates; not a statement of exact performance.")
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
