import Foundation

struct JournalPoint: Codable, Equatable, Hashable, Sendable {
    var latitude: Double
    var longitude: Double
    var rounded: Self {
        var value = Self(latitude: (latitude * 1000).rounded() / 1000, longitude: (longitude * 1000).rounded() / 1000)
        if value.latitude == 0 { value.latitude = 0 }
        if value.longitude == 0 { value.longitude = 0 }
        if value.longitude == 180 { value.longitude = -180 }
        return value
    }
    var label: String { String(format: "%.3f, %.3f", locale: Locale(identifier: "en_US_POSIX"), latitude, longitude) }
    func validate() throws {
        guard latitude.isFinite, longitude.isFinite, (-90...90).contains(latitude), (-180...180).contains(longitude), self == rounded else { throw JournalLibrary.Failure.invalidData }
    }
}
struct EntryLocation: Codable, Equatable, Sendable {
    enum Source: String, Codable, Sendable { case labelOnly, manual, device }
    var label = ""
    var point: JournalPoint?
    var source: Source = .labelOnly
    var capturedAt: Date?
    var accuracy: Double?
    var title: String { label.isEmpty ? "Saved place" : label }
    func validate() throws {
        guard label == label.trimmingCharacters(in: .whitespacesAndNewlines), label.utf8.count <= 512,
              !label.isEmpty || point != nil, capturedAt?.timeIntervalSince1970.isFinite != false,
              accuracy.map({ $0.isFinite && $0 >= 0 }) != false else { throw JournalLibrary.Failure.invalidData }
        try point?.validate()
        if source == .labelOnly { guard point == nil, capturedAt == nil, accuracy == nil else { throw JournalLibrary.Failure.invalidData } }
        else { guard point != nil, capturedAt != nil else { throw JournalLibrary.Failure.invalidData } }
        if source != .device && accuracy != nil { throw JournalLibrary.Failure.invalidData }
    }
}
