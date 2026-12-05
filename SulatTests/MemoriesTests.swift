import CoreLocation
import CryptoKit
import Foundation
import Security
import Testing
@testable import sulat

@MainActor struct MemoriesTests {
    @Test func locationValidationRoundingAndAntimeridianBounds() throws {
        let rounded = JournalPoint(latitude: 14.599512, longitude: 120.984222).rounded
        #expect(rounded == JournalPoint(latitude: 14.6, longitude: 120.984))
        var value = EntryLocation(label: "Synthetic place", point: rounded, source: .manual, capturedAt: Date())
        try value.validate()
        for invalid in [JournalPoint(latitude: 91, longitude: 0), JournalPoint(latitude: .infinity, longitude: 0), JournalPoint(latitude: 1.123456, longitude: 0)] {
            value.point = invalid; #expect(throws: (any Error).self) { try value.validate() }
        }
        #expect(JournalPoint(latitude: 0, longitude: 180).rounded.longitude == -180)
        #expect(JournalPoint(latitude: -0.0001, longitude: -0.0001).rounded.label == "0.000, 0.000")
        let bounds = JournalMapBounds.fit([JournalPoint(latitude: 1, longitude: 179.9), JournalPoint(latitude: 2, longitude: -179.9)])
        #expect(abs(bounds.longitude) > 179 && bounds.longitudeDelta < 1)
        let one = JournalMapBounds.fit([rounded]); #expect(one.latitudeDelta > 0 && one.longitudeDelta > 0)
        try EntryLocation(label: "Label only").validate()
        #expect(throws: (any Error).self) { try EntryLocation().validate() }
    }
    @Test func oneShotFixRejectsStaleInvalidAndFutureValues() {
        let now = Date()
        func fix(_ age: Double, accuracy: Double = 20000) -> CLLocation {
            CLLocation(coordinate: CLLocationCoordinate2D(latitude: 0, longitude: 179.9), altitude: 0, horizontalAccuracy: accuracy, verticalAccuracy: -1, timestamp: now.addingTimeInterval(-age))
        }
        #expect(EntryLocationCapture.validFix(fix(30), now: now))
        #expect(!EntryLocationCapture.validFix(fix(121), now: now))
        #expect(!EntryLocationCapture.validFix(fix(-31), now: now))
        #expect(!EntryLocationCapture.validFix(fix(1, accuracy: -1), now: now))
    }
    @Test func metadataPersistsEncryptedDuplicatesIndependentlyAndFailedWritesDoNotChangeProjectionRevision() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let service = "sulat.tests.m5." + UUID().uuidString
        defer {
            SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service] as CFDictionary)
            try? FileManager.default.removeItem(at: root)
        }
        let session = JournalSession(directory: root, service: service)
        await session.start(); session.enroll(); await session.recover(try #require(session.recoveryCode))
        #expect(session.status == .ready)
        var entry = JournalEntry(); entry.body = "Synthetic memory"; entry.milestone = true
        entry.location = EntryLocation(label: "Synthetic private location", point: JournalPoint(latitude: 1.234, longitude: 5.678), source: .manual, capturedAt: Date())
        let before = session.revision
        entry = try session.saveEntry(entry, emotion: nil, draft: false)
        #expect(session.revision > before)
        let revision = session.revision
        var invalid = entry; invalid.location?.point = JournalPoint(latitude: 100, longitude: 0)
        #expect(throws: (any Error).self) { try session.saveEntry(invalid, emotion: nil, draft: false) }
        #expect(session.revision == revision && session.entries.first?.location == entry.location)
        try session.duplicate(entry)
        let copy = try #require(session.active.first { $0.id != entry.id })
        #expect(copy.location == entry.location && copy.milestone && copy.createdAt != entry.createdAt)
        let reopened = JournalSession(directory: root, service: service); await reopened.start()
        #expect(reopened.status == .ready)
        #expect(reopened.entries.first { $0.id == entry.id }?.location == entry.location)
        let bytes = try Data(contentsOf: root.appendingPathComponent("journal.store"))
        #expect(bytes.range(of: Data("Synthetic private location".utf8)) == nil)
        #expect(reopened.analyticsInput(allowedEntryIDs: []).entries.isEmpty)
        var metadataOnly = JournalEntry(); metadataOnly.location = EntryLocation(label: "Synthetic"); metadataOnly.milestone = true
        #expect(throws: (any Error).self) { try reopened.saveEntry(metadataOnly, emotion: nil, draft: false) }
    }
    @Test func olderPayloadMissingMetadataDefaultsWithoutInventingLocation() throws {
        var old = JournalEntry(); old.body = "Synthetic old payload"
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as? [String: Any])
        object.removeValue(forKey: "location"); object.removeValue(forKey: "milestoneFlag")
        let decoded = try JSONDecoder().decode(JournalEntry.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(decoded.location == nil && !decoded.milestone && decoded.id == old.id && decoded.body == old.body)
    }
    @Test func preferencesDefaultOffAndAppearanceResetDoesNotChangeConsent() {
        let name = "sulat.tests.m5.preferences." + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let first = AppPreferences(defaults: defaults)
        #expect(!first.showStreaks && !first.allowMaps)
        first.showStreaks = true; first.allowMaps = true; first.resetAppearance()
        let reopened = AppPreferences(defaults: defaults)
        #expect(reopened.showStreaks && reopened.allowMaps)
    }
    @Test func builtPermissionDefaultsUseTypedReducedAccuracyAndContextualPurpose() throws {
        #expect(Bundle.main.object(forInfoDictionaryKey: "NSLocationDefaultAccuracyReduced") as? Bool == true)
        let purpose = try #require(Bundle.main.object(forInfoDictionaryKey: "NSLocationWhenInUseUsageDescription") as? String)
        #expect(!purpose.isEmpty)
        #expect(Bundle.main.object(forInfoDictionaryKey: "NSLocationAlwaysAndWhenInUseUsageDescription") == nil)
    }
    @Test func oldComputationCannotPublishAfterNewSelectionOrClear() async throws {
        let gate = ProjectionTestGate()
        let projection = JournalProjection { input, key in
            if key.revision == 1 { await gate.wait() }
            return try AnalyticsReport.build(input, period: key.period, today: key.today)
        }
        let day = JournalDay(year: 2026, month: 11, day: 30)
        func key(_ revision: Int) -> ProjectionKey { ProjectionKey(revision: revision, period: .recent(7, today: day), today: day, zone: "GMT", ready: true, active: true, includeFuture: false) }
        let input = AnalyticsInput(entries: [], moods: [], allowed: [])
        let old = Task { await projection.refresh(input: input, key: key(1)) }
        await gate.started()
        await projection.refresh(input: input, key: key(2))
        await gate.release(); await old.value
        #expect(projection.key == key(2))
        projection.clear(); #expect(projection.report == nil && projection.key == nil)
        let secondGate = ProjectionTestGate()
        let hidden = JournalProjection { input, key in
            await secondGate.wait()
            return try AnalyticsReport.build(input, period: key.period, today: key.today)
        }
        let inFlight = Task { await hidden.refresh(input: input, key: key(3)) }
        await secondGate.started(); hidden.clear(); await secondGate.release(); await inFlight.value
        #expect(hidden.report == nil && hidden.key == nil)
    }
}
private actor ProjectionTestGate {
    private var waiting: CheckedContinuation<Void, Never>?
    private var observer: CheckedContinuation<Void, Never>?
    func wait() async { await withCheckedContinuation { waiting = $0; observer?.resume(); observer = nil } }
    func started() async { if waiting != nil { return }; await withCheckedContinuation { observer = $0 } }
    func release() { waiting?.resume(); waiting = nil }
}
