import SwiftUI

struct SessionReportView: View {
    let sessionID: UUID

    @EnvironmentObject private var store: ShotStore
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss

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
                    Button("Done") { dismiss() }
                }
            }
        }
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
