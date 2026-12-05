import Foundation
import SwiftData
import SwiftUI
import CryptoKit
import Testing
@testable import sulat

@MainActor
struct FoundationTests {
    @Test func preferencesPersistAndReset() throws {
        let name = "SulatTests-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let preferences = AppPreferences(defaults: defaults)
        #expect(preferences.theme == .warmPaper)
        #expect(preferences.appearance == .system)
        #expect(!preferences.completedOnboarding)
        preferences.theme = .ocean
        preferences.appearance = .dark
        preferences.completedOnboarding = true
        let reopened = AppPreferences(defaults: defaults)
        #expect(reopened.theme == .ocean)
        #expect(reopened.appearance == .dark)
        #expect(reopened.completedOnboarding)
        reopened.resetAppearance()
        #expect(AppPreferences(defaults: defaults).theme == .warmPaper)
        #expect(AppPreferences(defaults: defaults).appearance == .system)
        #expect(AppPreferences(defaults: defaults).completedOnboarding)
        defaults.set("unknown", forKey: "theme")
        defaults.set("unknown", forKey: "appearance")
        #expect(AppPreferences(defaults: defaults).theme == .warmPaper)
        #expect(AppPreferences(defaults: defaults).appearance == .system)
    }

    @Test func themeForegroundPairsMeetContrast() {
        for theme in JournalTheme.allCases {
            for dark in [false, true] {
                let p = theme.palette(dark: dark)
                for background in [p.background, p.surface] {
                    for foreground in [p.text, p.secondary, p.primary, p.destructive] {
                        #expect(contrast(foreground, background) >= 4.5,
                                "\(theme.title), dark=\(dark), foreground=\(foreground.hex)")
                    }
                    #expect(contrast(p.focus, background) >= 3)
                }
                #expect(contrast(p.onPrimary, p.primary) >= 4.5)
            }
        }
    }

    private func contrast(_ a: ThemeColor, _ b: ThemeColor) -> Double {
        func luminance(_ c: ThemeColor) -> Double {
            var channels: [Double] = []
            for shift: UInt32 in [16, 8, 0] {
                let value = Double((c.hex >> shift) & 255) / 255.0
                let linear = value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
                channels.append(linear)
            }
            return channels[0] * 0.2126 + channels[1] * 0.7152 + channels[2] * 0.0722
        }
        let x = luminance(a), y = luminance(b)
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    @Test func encryptedFixtureSurvivesReopenAndAdditiveMigration() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("fixture.store")
        let id = UUID()
        let key = SymmetricKey(size: .bits256)
        let plaintext = Data("SULAT_SYNTHETIC_FIXTURE_NOT_PERSONAL_DATA".utf8)
        let aad = Data(id.uuidString.utf8)
        let sealed = try #require(AES.GCM.seal(plaintext, using: key, authenticating: aad).combined)
        try writeFixture(url: url, id: id, payload: sealed)
        try readFixture(url: url, id: id, payload: sealed)
        // Exercise a real versioned store, not an in-memory container.
        let schema = Schema(versionedSchema: FixtureV2.self)
        let container = try LocalStore.open(schema: schema, migrationPlan: FixtureMigration.self, at: url)
        let rows = try container.mainContext.fetch(FetchDescriptor<FixtureV2.Envelope>())
        let row = try #require(rows.first)
        #expect(rows.count == 1)
        #expect(row.id == id)
        #expect(row.format == 1)
        #expect(try AES.GCM.open(AES.GCM.SealedBox(combined: row.payload), using: key, authenticating: aad) == plaintext)
        for file in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
            #expect(try Data(contentsOf: file).range(of: plaintext) == nil)
        }
        var tampered = sealed
        tampered[tampered.count - 1] ^= 1
        #expect(throws: (any Error).self) {
            try AES.GCM.open(AES.GCM.SealedBox(combined: tampered), using: key, authenticating: aad)
        }
        #expect(throws: (any Error).self) {
            try AES.GCM.open(AES.GCM.SealedBox(combined: sealed), using: SymmetricKey(size: .bits256), authenticating: aad)
        }
        #expect(throws: (any Error).self) {
            try AES.GCM.open(AES.GCM.SealedBox(combined: sealed), using: key, authenticating: Data(UUID().uuidString.utf8))
        }
    }

    private func writeFixture(url: URL, id: UUID, payload: Data) throws {
        let container = try LocalStore.open(schema: Schema(versionedSchema: FixtureV1.self), at: url)
        container.mainContext.autosaveEnabled = false
        container.mainContext.insert(FixtureV1.Envelope(id: id, payload: payload))
        try container.mainContext.save()
    }

    private func readFixture(url: URL, id: UUID, payload: Data) throws {
        let container = try LocalStore.open(schema: Schema(versionedSchema: FixtureV1.self), at: url)
        let rows = try container.mainContext.fetch(FetchDescriptor<FixtureV1.Envelope>())
        #expect(rows.count == 1)
        #expect(rows.first?.id == id)
        #expect(rows.first?.payload == payload)
    }

    @Test func initializationFailurePreservesExistingFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let sentinel = Data("synthetic-existing-file".utf8)
        try sentinel.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(throws: (any Error).self) {
            try LocalStore.open(schema: Schema(versionedSchema: FixtureV1.self), at: url.appendingPathComponent("cannot-create.store"))
        }
        #expect(try Data(contentsOf: url) == sentinel)
    }

    @Test func readOnlySaveFailureIsSurfaced() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("readonly.store")
        let id = UUID(), payload = Data([1, 2, 3])
        try writeFixture(url: url, id: id, payload: payload)
        let container = try LocalStore.open(schema: Schema(versionedSchema: FixtureV1.self), at: url, allowsSave: false)
        container.mainContext.autosaveEnabled = false
        container.mainContext.insert(FixtureV1.Envelope(id: UUID(), payload: Data([4])))
        #expect(throws: (any Error).self) { try container.mainContext.save() }
        container.mainContext.rollback()
        try readFixture(url: url, id: id, payload: payload)
    }
}

// Synthetic validation schemas stay in the test target. Neither is the production journal schema.
enum FixtureV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(1, 0, 0) }
    static var models: [any PersistentModel.Type] { [Envelope.self] }
    @Model final class Envelope {
        var id: UUID = UUID()
        var payload: Data = Data()
        init(id: UUID, payload: Data) { self.id = id; self.payload = payload }
    }
}

enum FixtureV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(2, 0, 0) }
    static var models: [any PersistentModel.Type] { [Envelope.self] }
    @Model final class Envelope {
        var id: UUID = UUID()
        var payload: Data = Data()
        var format: Int = 1
        init(id: UUID, payload: Data) { self.id = id; self.payload = payload }
    }
}

enum FixtureMigration: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [FixtureV1.self, FixtureV2.self] }
    static var stages: [MigrationStage] { [.lightweight(fromVersion: FixtureV1.self, toVersion: FixtureV2.self)] }
}
