import XCTest
import UIKit
@testable import GolfMonitor

final class CoreModelTests: XCTestCase {

    func testRepeatabilityScoreCombinesAvailableMetricsAndFindsLimitingMetric() {
        let shots = (0..<12).map { index in
            Shot(date: Date(timeIntervalSince1970: Double(index * 60)), club: .iron7,
                 ballSpeedMph: index < 6 ? 100 : 100,
                 clubSpeedMph: 88,
                 launchAngleDeg: index < 6 ? 16 : 16 + Double(index - 5),
                 carryYards: 160, apexYards: 30, hangTimeS: 6, smashFactor: 1.36,
                 tempoRatio: index < 6 ? 3 : 3.1, offlineYards: 0)
        }

        let snapshot = RepeatabilitySnapshot.make(shots: shots, sessions: [], club: .iron7,
                                                  range: .all)

        XCTAssertNotNil(snapshot.score)
        XCTAssertEqual(snapshot.metricScores.filter { $0.count >= 6 }.count, 3)
        XCTAssertEqual(snapshot.limitingMetric, .launchAngle)
        XCTAssertEqual(snapshot.confidence, .low)
    }

    func testRepeatabilityScoreNeedsTwoMetricsWithSixShots() {
        let shots = (0..<6).map { index in
            Shot(club: .iron7, ballSpeedMph: 100 + Double(index),
                 clubSpeedMph: 88, launchAngleDeg: 16, carryYards: 160,
                 apexYards: 30, hangTimeS: 6, smashFactor: 1.36,
                 tempoRatio: 3, offlineYards: 0)
        }

        let snapshot = RepeatabilitySnapshot.make(shots: shots, sessions: [], club: .iron7,
                                                  range: .all)

        XCTAssertTrue(snapshot.hasEnoughData)
        XCTAssertNotNil(snapshot.score)
    }

    func testRepeatabilityLastSessionRangeFiltersSessionShots() {
        let sessions = (0..<6).map { index in
            PracticeSession(start: Date(timeIntervalSince1970: Double(index * 100)))
        }
        let shots = sessions.flatMap { session in
            (0..<2).map { _ in
                Shot(club: .iron7, ballSpeedMph: 100, clubSpeedMph: 88,
                     launchAngleDeg: 16, carryYards: 160, apexYards: 30,
                     hangTimeS: 6, smashFactor: 1.36, tempoRatio: 3,
                     offlineYards: 0, sessionID: session.id)
            }
        }

        let snapshot = RepeatabilitySnapshot.make(shots: shots, sessions: sessions, club: .iron7,
                                                  range: .last5Sessions)
        XCTAssertEqual(snapshot.metricScores.first(where: { $0.metric == .ballSpeed })?.count, 10)
    }

    func testProgressTrendReportsClearChangeBeyondNoiseAndVariation() {
        let shots = (0..<12).map { index in
            Shot(date: Date(timeIntervalSince1970: Double(index * 60)), club: .iron7,
                 ballSpeedMph: index < 6 ? 100 : 120,
                 clubSpeedMph: 88, launchAngleDeg: 16, carryYards: 160,
                 apexYards: 30, hangTimeS: 6, smashFactor: 1.36, tempoRatio: 3,
                 offlineYards: 0)
        }

        let snapshot = ProgressTrendSnapshot.make(shots: shots, club: .iron7, metric: .ballSpeed)

        XCTAssertEqual(snapshot.points.count, 8)
        if case .clearChange(let direction, let difference) = snapshot.verdict {
            XCTAssertEqual(direction, "higher")
            XCTAssertGreaterThan(difference, 15)
        } else {
            XCTFail("Expected a clear increase")
        }
    }

    func testProgressTrendNeedsEnoughShots() {
        let shots = (0..<5).map { index in
            Shot(date: Date(timeIntervalSince1970: Double(index * 60)), club: .iron7,
                 ballSpeedMph: 100 + Double(index), clubSpeedMph: 88,
                 launchAngleDeg: 16, carryYards: 160, apexYards: 30,
                 hangTimeS: 6, smashFactor: 1.36, tempoRatio: 3, offlineYards: 0)
        }

        let snapshot = ProgressTrendSnapshot.make(shots: shots, club: .iron7, metric: .ballSpeed)

        XCTAssertEqual(snapshot.verdict, .insufficient)
    }

    func testProgressTrendFiltersByRange() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var shots = (0..<6).map { index in
            Shot(date: now.addingTimeInterval(-Double(index + 1) * 24 * 60 * 60), club: .iron7,
                 ballSpeedMph: 100 + Double(index), clubSpeedMph: 88, launchAngleDeg: 16,
                 carryYards: 160, apexYards: 30, hangTimeS: 6, smashFactor: 1.36,
                 tempoRatio: 3, offlineYards: 0)
        }
        shots.append(Shot(date: now.addingTimeInterval(-120 * 24 * 60 * 60), club: .iron7,
                          ballSpeedMph: 90, clubSpeedMph: 88, launchAngleDeg: 16,
                          carryYards: 160, apexYards: 30, hangTimeS: 6, smashFactor: 1.36,
                          tempoRatio: 3, offlineYards: 0))

        let recent = ProgressTrendSnapshot.make(shots: shots, club: .iron7,
                                                metric: .ballSpeed, range: .days30, now: now)
        let allTime = ProgressTrendSnapshot.make(shots: shots, club: .iron7,
                                                 metric: .ballSpeed, range: .all, now: now)

        XCTAssertEqual(recent.baselineCount + recent.recentCount, 6)
        XCTAssertEqual(allTime.baselineCount + allTime.recentCount, 7)
    }

    func testProgressPersonalBestUsesTargetTempo() {
        let shots = [
            Shot(club: .iron7, ballSpeedMph: 100, clubSpeedMph: 88, launchAngleDeg: 16,
                 carryYards: 160, apexYards: 30, hangTimeS: 6, smashFactor: 1.36,
                 tempoRatio: 2.7, offlineYards: 0),
            Shot(club: .iron7, ballSpeedMph: 100, clubSpeedMph: 88, launchAngleDeg: 16,
                 carryYards: 160, apexYards: 30, hangTimeS: 6, smashFactor: 1.36,
                 tempoRatio: 3.1, offlineYards: 0)
        ]

        XCTAssertEqual(ProgressTrendSnapshot.personalBest(shots: shots, club: .iron7, metric: .tempo), 3.1)
    }

    func testQualityGateFlagsLowTrackingAndImplausibleSmash() {
        let lowTracking = Shot(club: .iron7, ballSpeedMph: 120, clubSpeedMph: 88,
                               launchAngleDeg: 16, carryYards: 165, apexYards: 30,
                               hangTimeS: 6, smashFactor: 1.36, tempoRatio: 3,
                               offlineYards: 0, trackingQuality: 0.3)
        XCTAssertTrue(lowTracking.qualityReasons.contains("Low tracking confidence"))
        XCTAssertFalse(lowTracking.shouldIncludeInTrends(includeLowConfidenceShots: false))
        XCTAssertTrue(lowTracking.shouldIncludeInTrends(includeLowConfidenceShots: true))

        let implausible = Shot(club: .driver, ballSpeedMph: 150, clubSpeedMph: 102,
                               launchAngleDeg: 12, carryYards: 240, apexYards: 30,
                               hangTimeS: 6.5, smashFactor: 1.9, tempoRatio: 3,
                               offlineYards: 4)
        XCTAssertTrue(implausible.qualityReasons.contains("Smash factor outside expected range"))
    }

    func testSessionReportUsesTrustedShotsAndReportsInsights() {
        let session = PracticeSession(start: Date(timeIntervalSince1970: 200), title: "Test session",
                                      cameraView: .faceOn)
        let trusted = (0..<3).map { index in
            Shot(club: .iron7, ballSpeedMph: 118 + Double(index), clubSpeedMph: 88,
                 launchAngleDeg: 16, carryYards: 160 + Double(index * 2), apexYards: 30,
                 hangTimeS: 6, smashFactor: 1.36, tempoRatio: 3, offlineYards: 0,
                 sessionID: session.id)
        }
        var flagged = Shot(club: .iron7, ballSpeedMph: 200, clubSpeedMph: 88,
                           launchAngleDeg: 16, carryYards: 300, apexYards: 30,
                           hangTimeS: 6, smashFactor: 1.36, tempoRatio: 3,
                           offlineYards: 0, sessionID: session.id)
        flagged.trackingQuality = 0.2

        let report = SessionReportSnapshot.make(session: session, shots: trusted + [flagged],
                                                sessions: [session], includeLowConfidenceShots: false)
        XCTAssertEqual(report.measuredCount, 3)
        XCTAssertEqual(report.excludedCount, 1)
        XCTAssertEqual(report.insights.count, 3)
        XCTAssertNotNil(report.consistency)
        XCTAssertEqual(report.bestCarryShot?.carryYards, 164, accuracy: 0.001)
    }

    /// A shots.json written by v1 of the app must still load.
    func testDecodesV1ShotJSON() throws {
        let v1 = """
        [{"id":"6B1E6E8A-3C54-4E0B-9C61-7C8F8D6B7A10","date":700000000,"club":"7 Iron",
          "ballSpeedMph":118.2,"clubSpeedMph":86.1,"launchAngleDeg":17.4,"carryYards":161.5,
          "apexYards":29.0,"hangTimeS":6.1,"smashFactor":1.37,"tempoRatio":3.1,"offlineYards":-2.5,
          "notes":"flushed"}]
        """
        let shots = try JSONDecoder().decode([Shot].self, from: Data(v1.utf8))
        XCTAssertEqual(shots.count, 1)
        let s = shots[0]
        XCTAssertEqual(s.club, .iron7)
        XCTAssertEqual(s.ballSpeedMph, 118.2, accuracy: 1e-9)
        XCTAssertEqual(s.notes, "flushed")
        XCTAssertEqual(s.cameraView, .faceOn)
        XCTAssertEqual(s.source, .live)
        XCTAssertFalse(s.hasMedia)
        XCTAssertNil(s.sessionID)
        XCTAssertTrue(s.tags.isEmpty)
    }

    func testUnsessionedLegacyShotsAreMigratedToImportedSessions() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let legacyShots = (0..<3).map { index in
            Shot(date: Date(timeIntervalSince1970: 700000000 + Double(index * 60)),
                 club: .iron7, ballSpeedMph: 118, clubSpeedMph: 86,
                 launchAngleDeg: 17, carryYards: 160, apexYards: 29,
                 hangTimeS: 6, smashFactor: 1.37, tempoRatio: 3.1,
                 offlineYards: -2)
        }
        let shotsData = try JSONEncoder().encode(legacyShots)
        try shotsData.write(to: directory.appendingPathComponent("shots.json"), options: .atomic)

        let store = ShotStore(rootDirectory: directory)

        XCTAssertEqual(store.sessions.count, 1)
        XCTAssertEqual(store.sessions.first?.title, "Imported session")
        XCTAssertEqual(store.shots.compactMap(\.sessionID).count, legacyShots.count)
        XCTAssertTrue(store.shots.allSatisfy { $0.sessionID == store.sessions.first?.id })
    }

    func testShotRoundTripKeepsV2Fields() throws {
        var shot = Shot(club: .driver, ballSpeedMph: 150, clubSpeedMph: 102, launchAngleDeg: 12,
                        carryYards: 240, apexYards: 30, hangTimeS: 6.5, smashFactor: 1.47,
                        tempoRatio: 3.0, offlineYards: 4)
        shot.cameraView = .downTheLine
        shot.swingScore = 81
        shot.tags = ["range", "new driver"]
        shot.practice = PracticeContext(gameID: "combine", targetCarryYards: 150, points: 7)
        let decoded = try JSONDecoder().decode(Shot.self, from: JSONEncoder().encode(shot))
        XCTAssertEqual(decoded, shot)
    }

    func testStoreMediaLifecycle() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let store = ShotStore(rootDirectory: root)
        let session = store.startSession(cameraView: .faceOn)
        let clip = root.appendingPathComponent("tmp.mov")
        try Data("fake".utf8).write(to: clip)
        let analysis = SwingAnalysis(fps: 240, frameWidth: 720, frameHeight: 1280, duration: 2,
                                     cameraView: .faceOn, handedness: .right)
        let thumb = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { _ in }
        let saved = store.addShot(Shot(club: .iron7, ballSpeedMph: 120, clubSpeedMph: 88, launchAngleDeg: 16,
                                       carryYards: 165, apexYards: 30, hangTimeS: 6, smashFactor: 1.36,
                                       tempoRatio: 3, offlineYards: 0),
                                  clipURL: clip, analysis: analysis, thumbnail: thumb)
        XCTAssertTrue(saved.hasMedia)
        XCTAssertEqual(saved.sessionID, session.id)
        XCTAssertNotNil(store.clipURL(for: saved.id))
        XCTAssertNotNil(store.thumbnailURL(for: saved.id))
        XCTAssertFalse(FileManager.default.fileExists(atPath: clip.path), "clip should be moved, not copied")

        // Reload from disk.
        let reloaded = ShotStore(rootDirectory: root)
        XCTAssertEqual(reloaded.shots.first?.id, saved.id)
        XCTAssertEqual(reloaded.analysis(for: saved.id)?.fps, 240)
        XCTAssertEqual(reloaded.sessions.first?.id, session.id)

        reloaded.delete(ids: [saved.id])
        XCTAssertNil(reloaded.clipURL(for: saved.id))
        XCTAssertTrue(reloaded.shots.isEmpty)
    }

    func testPoseSampleFlatteningAndLookup() {
        let pose = PoseSample(t: 0.5, points: [.leftWrist: (CGPoint(x: 0.25, y: 0.75), 0.9)])
        XCTAssertEqual(pose.joints.count, BodyJoint.allCases.count * 3)
        XCTAssertEqual(pose.point(.leftWrist)?.x ?? 0, 0.25, accuracy: 1e-6)
        XCTAssertNil(pose.point(.rightWrist))
        var a = SwingAnalysis(fps: 240, frameWidth: 1, frameHeight: 1, duration: 1, cameraView: .faceOn, handedness: .right)
        a.poses = [0.0, 0.1, 0.2, 0.3].map { PoseSample(t: $0, joints: []) }
        XCTAssertEqual(a.pose(at: 0.26)?.t, 0.3)
        XCTAssertEqual(a.pose(at: 0.14)?.t, 0.1)
        XCTAssertEqual(a.pose(at: -1)?.t, 0.0)
        XCTAssertEqual(a.pose(at: 9)?.t, 0.3)
    }
}
