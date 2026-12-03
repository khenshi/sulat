import Foundation
import Observation
import UserNotifications

enum ReminderAuthorization: String, Sendable { case notDetermined, denied, allowed, quiet, unknown }
struct ReminderPermission: Sendable {
    var authorization: ReminderAuthorization
    var alerts = true
    var sound = true
}
struct PendingReminder: Sendable {
    let id: String
    let descriptor: ReminderRequest?
}
@MainActor protocol ReminderAdapter: AnyObject {
    func permission() async -> ReminderPermission
    func requestPermission() async throws -> Bool
    func pending() async -> [PendingReminder]
    func add(_ request: ReminderRequest) async throws
    func remove(_ ids: [String]) async
    func removeDelivered(prefix: String) async
}
@MainActor final class NativeReminderAdapter: ReminderAdapter {
    private let center = UNUserNotificationCenter.current()
    func permission() async -> ReminderPermission {
        let value = await center.notificationSettings()
        let state: ReminderAuthorization
        switch value.authorizationStatus {
        case .notDetermined: state = .notDetermined
        case .denied: state = .denied
        case .authorized: state = .allowed
        case .provisional, .ephemeral: state = .quiet
        @unknown default: state = .unknown
        }
        return ReminderPermission(authorization: state, alerts: value.alertSetting == .enabled, sound: value.soundSetting == .enabled)
    }
    func requestPermission() async throws -> Bool { try await center.requestAuthorization(options: [.alert, .sound]) }
    func pending() async -> [PendingReminder] {
        await center.pendingNotificationRequests().map { request in
            var descriptor: ReminderRequest?
            // Parse only our payload shape; foreign requests count toward budget but are never changed.
            if let slotText = request.content.userInfo["slot"] as? String, let slot = UUID(uuidString: slotText),
               request.content.userInfo["route"] as? String == "reflection",
               request.content.title == "Sulat", ReflectionCatalog.publicPreviews.contains(request.content.body), request.content.subtitle.isEmpty, request.content.threadIdentifier.isEmpty, request.content.categoryIdentifier.isEmpty, request.content.badge == nil, request.content.attachments.isEmpty,
               request.content.userInfo.count == 2,
               let trigger = request.trigger as? UNCalendarNotificationTrigger, trigger.repeats,
               let weekday = trigger.dateComponents.weekday, let hour = trigger.dateComponents.hour, let minute = trigger.dateComponents.minute,
               trigger.dateComponents.timeZone == nil, trigger.dateComponents.year == nil, trigger.dateComponents.month == nil, trigger.dateComponents.day == nil {
                descriptor = ReminderRequest(id: request.identifier, slotID: slot, weekday: weekday, hour: hour, minute: minute,
                                             body: request.content.body, sound: request.content.sound != nil)
            }
            return PendingReminder(id: request.identifier, descriptor: descriptor)
        }
    }
    func add(_ request: ReminderRequest) async throws {
        let content = UNMutableNotificationContent()
        content.title = "Sulat"; content.body = request.body
        content.userInfo = ["route": "reflection", "slot": request.slotID.uuidString]
        if request.sound { content.sound = .default }
        try await center.add(UNNotificationRequest(identifier: request.id, content: content, trigger: request.trigger))
    }
    #if DEBUG
    func addIsolatedTest(prefix: String) async throws -> String {
        let slot = UUID(), id: String
        id = prefix + slot.uuidString + ".1"
        let content = UNMutableNotificationContent(); content.title = "Sulat"; content.body = ReflectionCatalog.publicPreviews[0]
        content.userInfo = ["route": "reflection", "slot": slot.uuidString]
        try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 30, repeats: false)))
        return id
    }
    #endif
    func remove(_ ids: [String]) async { if !ids.isEmpty { center.removePendingNotificationRequests(withIdentifiers: ids) } }
    func removeDelivered(prefix: String) async {
        let ids = await center.deliveredNotifications().map(\.request.identifier).filter { $0.hasPrefix(prefix) }
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }
}
#if DEBUG
@MainActor final class TestReminderAdapter: ReminderAdapter {
    private let defaults: UserDefaults?
    var authorization: ReminderAuthorization {
        didSet { defaults?.set(authorization.rawValue, forKey: "testNotificationAuthorization") }
    }
    init(defaults: UserDefaults? = nil) {
        self.defaults = defaults
        authorization = ReminderAuthorization(rawValue: defaults?.string(forKey: "testNotificationAuthorization") ?? "") ?? .notDetermined
    }
    var requests: [String: ReminderRequest] = [:]
    func permission() async -> ReminderPermission { ReminderPermission(authorization: authorization) }
    func requestPermission() async throws -> Bool { authorization = .allowed; return true }
    func pending() async -> [PendingReminder] { requests.values.map { PendingReminder(id: $0.id, descriptor: $0) } }
    func add(_ request: ReminderRequest) async throws { requests[request.id] = request }
    func remove(_ ids: [String]) async { for id in ids { requests.removeValue(forKey: id) } }
    func removeDelivered(prefix: String) async {}
}
#endif
@MainActor @Observable final class ReminderCoordinator {
    let prefix: String
    private let adapter: any ReminderAdapter
    private var desired = ReminderPreferences()
    private var generation = 0
    private var worker: Task<Void, Never>?
    private(set) var status = "Reminders are off."
    private(set) var scheduledCount = 0
    private(set) var nextDate: Date?
    private(set) var permission = ReminderPermission(authorization: .notDetermined)
    private var openReflections: Set<UUID> = []
    private var openEditors: Set<UUID> = []
    func editorOpened(_ owner: UUID) { openEditors.insert(owner) }
    func editorClosed(_ owner: UUID) { openEditors.remove(owner) }
    var canPresentRoute: Bool { routeRequested && openEditors.isEmpty }
    func reflectionOpened(_ owner: UUID) { openReflections.insert(owner) }
    func reflectionClosed(_ owner: UUID) { openReflections.remove(owner) }
    var hasOpenReflection: Bool { !openReflections.isEmpty }
    private(set) var routeRequested = false
    private(set) var routeSlot: UUID?
    init(adapter: any ReminderAdapter, prefix: String = ReminderPlan.productionPrefix) { self.adapter = adapter; self.prefix = prefix }
    func reconcile(_ preferences: ReminderPreferences) {
        desired = preferences; generation += 1
        if !preferences.enabled { routeRequested = false; routeSlot = nil }
        guard worker == nil else { return }
        worker = Task { [weak self] in
            guard let self else { return }
            while true {
                let token = generation, settings = desired
                await apply(settings, token: token)
                if generation == token { break }
            }
            worker = nil
        }
    }
    func waitUntilSettled() async { await worker?.value }
    func authorize() async -> Bool {
        let current = await adapter.permission()
        do {
            switch current.authorization {
            case .notDetermined: return try await adapter.requestPermission()
            case .allowed, .quiet: return true
            case .denied, .unknown: status = "Notifications are off in iOS Settings."; return false
            }
        } catch { status = "Notification permission could not be checked. Try again."; return false }
    }
    func receive(_ identifier: String) {
        guard desired.enabled, !hasOpenReflection, let slot = ReminderPlan.slot(in: identifier, prefix: prefix) else { return }
        if !routeRequested { routeSlot = slot; routeRequested = true }
    }
    #if DEBUG
    private var isolatedRequestIDs: Set<String> = []
    private(set) var testDeliveryStatus = ""
    var supportsIsolatedTest: Bool { prefix.hasPrefix("sulat.reflections.tests.") && adapter is NativeReminderAdapter }
    func sendIsolatedTest() async {
        guard supportsIsolatedTest, desired.enabled, let native = adapter as? NativeReminderAdapter else { return }
        let token = generation
        guard await adapter.pending().count < 48, token == generation else { testDeliveryStatus = "Test capacity unavailable."; return }
        do {
            let id = try await native.addIsolatedTest(prefix: prefix)
            guard token == generation else { await adapter.remove([id]); return }
            isolatedRequestIDs.insert(id)
            testDeliveryStatus = "Isolated test reminder queued."
        } catch { testDeliveryStatus = "Test reminder could not be queued." }
    }
    #endif
    func consumeRoute() { routeRequested = false; routeSlot = nil }
    private func isScheduledRequest(_ id: String) -> Bool {
        #if DEBUG
        // Keep the native delivery fixture through draft autosaves; disable still removes the entire test namespace.
        if isolatedRequestIDs.contains(id) { return false }
        #endif
        return id.hasPrefix(prefix)
    }
    private func apply(_ settings: ReminderPreferences, token: Int) async {
        let access = await adapter.permission()
        guard generation == token else { return }
        permission = access
        let existing = await adapter.pending()
        guard generation == token else { return }
        let owned = existing.filter { isScheduledRequest($0.id) }
        let allowed = access.authorization == .allowed || access.authorization == .quiet
        guard settings.enabled && allowed else {
            await adapter.remove(existing.filter { $0.id.hasPrefix(prefix) }.map(\.id)); await adapter.removeDelivered(prefix: prefix)
            guard generation == token else { return }
            let remaining = await adapter.pending()
            guard generation == token else { return }
            scheduledCount = remaining.filter { $0.id.hasPrefix(prefix) }.count; nextDate = nil
            status = scheduledCount > 0 ? "Some reminders could not be removed. Retry." : !settings.enabled ? "Reminders are off." : "Notifications are off in iOS Settings."
            return
        }
        do {
            let requests = try ReminderPlan.build(settings, prefix: prefix)
            guard existing.count - owned.count + requests.count <= 48 else { throw ReminderPreferences.Failure.budget }
            guard requests.allSatisfy({ $0.trigger.nextTriggerDate() != nil }) else { throw ReminderPreferences.Failure.invalid }
            let ids = Set(requests.map(\.id))
            let obsolete = owned.filter { !ids.contains($0.id) }.map(\.id)
            await adapter.remove(obsolete)
            guard generation == token else { return }
            for request in requests {
                if owned.first(where: { $0.id == request.id })?.descriptor == request { continue }
                try await adapter.add(request)
                if generation != token { await adapter.remove([request.id]); return }
            }
            let readback = await adapter.pending()
            guard generation == token else { return }
            let actual = readback.filter { isScheduledRequest($0.id) }
            scheduledCount = actual.count
            guard readback.count <= 48 else {
                await adapter.remove(actual.map(\.id)); scheduledCount = 0; nextDate = nil
                status = "Notification capacity changed. Reminders were removed; retry when capacity is available."; return
            }
            guard actual.count == requests.count, requests.allSatisfy({ request in actual.contains { $0.id == request.id && $0.descriptor == request } }) else {
                status = "Some reminders were not registered. Retry scheduling."; return
            }
            nextDate = requests.compactMap { $0.trigger.nextTriggerDate() }.min()
            let qualifier = access.authorization == .quiet || !access.alerts ? " Alerts may be delivered quietly by iOS." : ""
            status = (requests.isEmpty ? "No reminder times are enabled." : "Reminders scheduled.") + qualifier + (settings.sound && !access.sound ? " Sounds are off in iOS." : "")
        } catch {
            guard generation == token else { return }
            status = "Reminders could not be fully scheduled. Check times, overlaps and available notification capacity, then retry."
            let actual = await adapter.pending()
            guard generation == token else { return }
            scheduledCount = actual.filter { $0.id.hasPrefix(prefix) }.count; nextDate = nil
        }
    }
}
