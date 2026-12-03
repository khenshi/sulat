import Foundation
import UserNotifications

struct ReminderSlot: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    var enabled = false
    var hour: Int
    var minute = 0
    var weekdays: Set<Int> = Set(1...7)
    var categories: Set<ReflectionCategory>
    var timeLabel: String { String(format: "%02d:%02d", hour, minute) }
}
struct ReminderPreferences: Codable, Equatable, Sendable {
    var version = 1
    var enabled = false
    var sound = false
    var slots = [ReminderSlot(hour: 8, categories: [.morning]), ReminderSlot(hour: 14, categories: [.afternoon]),
                 ReminderSlot(hour: 20, categories: [.evening]), ReminderSlot(hour: 21, categories: [.reminder])]
    func validate() throws {
        guard version == 1, slots.count <= 4, Set(slots.map(\.id)).count == slots.count else { throw Failure.invalid }
        var times: Set<String> = []
        for slot in slots {
            guard (0...23).contains(slot.hour), (0...59).contains(slot.minute), !slot.weekdays.isEmpty,
                  slot.weekdays.isSubset(of: Set(1...7)), !slot.categories.isEmpty else { throw Failure.invalid }
            if slot.enabled {
                for weekday in slot.weekdays {
                    guard times.insert("\(weekday)-\(slot.hour)-\(slot.minute)").inserted else { throw Failure.overlap }
                }
            }
        }
    }
    enum Failure: Error { case invalid, overlap, budget }
}
struct ReminderRequest: Equatable, Sendable {
    let id: String, slotID: UUID, weekday: Int, hour: Int, minute: Int, body: String, sound: Bool
    var trigger: UNCalendarNotificationTrigger {
        // Unspecified timezone/calendar uses the device's local calendar matching.
        UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: hour, minute: minute, weekday: weekday), repeats: true)
    }
}
enum ReminderPlan {
    static let productionPrefix = "sulat.reflections.v1."
    static func build(_ preferences: ReminderPreferences, prefix: String) throws -> [ReminderRequest] {
        try preferences.validate()
        guard preferences.enabled else { return [] }
        return preferences.slots.filter(\.enabled).flatMap { slot in
            slot.weekdays.sorted().map { weekday in
                let seed = Int(slot.id.uuid.0) + weekday
                return ReminderRequest(id: prefix + slot.id.uuidString + "." + String(weekday), slotID: slot.id,
                    weekday: weekday, hour: slot.hour, minute: slot.minute,
                    body: ReflectionCatalog.publicPreviews[seed % ReflectionCatalog.publicPreviews.count], sound: preferences.sound)
            }
        }.sorted { $0.id < $1.id }
    }
    static func slot(in identifier: String, prefix: String) -> UUID? {
        guard identifier.hasPrefix(prefix) else { return nil }
        let parts = identifier.dropFirst(prefix.count).split(separator: ".")
        guard parts.count == 2, let day = Int(parts[1]), (1...7).contains(day) else { return nil }
        return UUID(uuidString: String(parts[0]))
    }
}
