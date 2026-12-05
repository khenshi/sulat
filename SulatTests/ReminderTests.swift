import Foundation
import Testing
import UserNotifications
@testable import sulat

@MainActor struct ReminderTests {
    private func enabled() -> ReminderPreferences {
        var value = ReminderPreferences(); value.enabled = true
        for index in value.slots.indices { value.slots[index].enabled = true }
        return value
    }
    @Test func weeklyPlanStaysWithinBudgetIsStableAndContainsOnlyGenericData() throws {
        let settings = enabled(), prefix = "sulat.reflections.tests." + UUID().uuidString + "."
        let requests = try ReminderPlan.build(settings, prefix: prefix)
        #expect(requests.count == 28 && Set(requests.map(\.id)).count == 28)
        #expect(try ReminderPlan.build(settings, prefix: prefix) == requests)
        for request in requests {
            #expect(request.trigger.repeats && request.trigger.dateComponents.timeZone == nil)
            #expect(request.trigger.nextTriggerDate() != nil)
            #expect(ReflectionCatalog.publicPreviews.contains(request.body))
            #expect(ReminderPlan.slot(in: request.id, prefix: prefix) == request.slotID)
            #expect(ReminderPlan.slot(in: request.id, prefix: "foreign.") == nil)
        }
        var off = settings; off.enabled = false
        #expect(try ReminderPlan.build(off, prefix: prefix).isEmpty)
        var overlap = settings; overlap.slots[1].hour = overlap.slots[0].hour
        #expect(throws: (any Error).self) { try overlap.validate() }
        overlap.slots[1].enabled = false; try overlap.validate()
        var invalid = settings; invalid.slots[0].weekdays = []
        #expect(throws: (any Error).self) { try invalid.validate() }
    }
    @Test func nativeCalendarUsesLocalComponentsAndFoundationHandlesDSTAndDateLine() throws {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(identifier: "America/New_York")!
        let before = calendar.date(from: DateComponents(year: 2027, month: 3, day: 13, hour: 23))!
        let gap = try #require(calendar.nextDate(after: before, matching: DateComponents(hour: 2, minute: 30), matchingPolicy: .nextTime))
        #expect(calendar.component(.hour, from: gap) == 3)
        let fall = calendar.date(from: DateComponents(year: 2026, month: 11, day: 1))!
        let first = try #require(calendar.nextDate(after: fall, matching: DateComponents(hour: 1, minute: 30), matchingPolicy: .nextTime, repeatedTimePolicy: .first))
        let last = try #require(calendar.nextDate(after: fall, matching: DateComponents(hour: 1, minute: 30), matchingPolicy: .nextTime, repeatedTimePolicy: .last))
        #expect(last.timeIntervalSince(first) == 3600)
        // This establishes Foundation fixture expectations, not a guarantee about OS banner delivery.
        let instant = Date(timeIntervalSince1970: 1_798_761_600)
        #expect(JournalDay(instant, zone: TimeZone(secondsFromGMT: 14 * 3600)!) != JournalDay(instant, zone: TimeZone(secondsFromGMT: -12 * 3600)!))
    }
    @Test func reconciliationIsIdempotentEditsReplaceAndOffPreservesForeignRequests() async {
        let adapter = ControlledReminders()
        let service = ReminderCoordinator(adapter: adapter, prefix: "test.")
        adapter.foreign = [PendingReminder(id: "other-component", descriptor: nil)]
        var settings = enabled(); service.reconcile(settings); await service.waitUntilSettled()
        #expect(adapter.requests.count == 28 && service.scheduledCount == 28)
        let calls = adapter.addCalls
        service.reconcile(settings); await service.waitUntilSettled(); #expect(adapter.addCalls == calls)
        settings.slots[0].weekdays = [2]; settings.slots[0].minute = 15
        service.reconcile(settings); await service.waitUntilSettled()
        #expect(adapter.requests.count == 22)
        settings.enabled = false; service.reconcile(settings); await service.waitUntilSettled()
        #expect(adapter.requests.isEmpty && adapter.foreign.count == 1 && service.scheduledCount == 0)
    }
    @Test func deniedPermissionAndBudgetFailureNeverAddRequests() async {
        let adapter = ControlledReminders()
        let coordinator = ReminderCoordinator(adapter: adapter, prefix: "test.")
        adapter.access = .denied; coordinator.reconcile(enabled()); await coordinator.waitUntilSettled()
        #expect(adapter.requests.isEmpty && adapter.addCalls == 0)
        #expect(!(await coordinator.authorize()))
        adapter.access = .allowed; adapter.foreign = (0..<21).map { PendingReminder(id: "foreign-\($0)", descriptor: nil) }
        coordinator.reconcile(enabled()); await coordinator.waitUntilSettled()
        #expect(adapter.requests.isEmpty && adapter.addCalls == 0 && coordinator.status.contains("could not"))
    }
    @Test func authorizationIsContextualAndQuietPermissionIsReported() async {
        let adapter = ControlledReminders(), service = ReminderCoordinator(adapter: adapter, prefix: "test.")
        adapter.access = .notDetermined
        service.reconcile(enabled()); await service.waitUntilSettled()
        #expect(adapter.requestCalls == 0 && adapter.requests.isEmpty)
        #expect(await service.authorize()); #expect(adapter.requestCalls == 1)
        adapter.access = .quiet
        service.reconcile(enabled()); await service.waitUntilSettled()
        #expect(service.scheduledCount == 28 && service.status.contains("quietly"))
        adapter.access = .unknown
        service.reconcile(enabled()); await service.waitUntilSettled()
        #expect(adapter.requests.isEmpty)
    }
    @Test func disableWhileAddIsSuspendedCannotResurrectReminders() async {
        let adapter = ControlledReminders(), gate = ReminderTestGate()
        adapter.gate = gate
        let service = ReminderCoordinator(adapter: adapter, prefix: "test.")
        var settings = enabled(); service.reconcile(settings)
        await gate.started()
        settings.enabled = false; service.reconcile(settings)
        await gate.release(); await service.waitUntilSettled()
        #expect(adapter.requests.isEmpty && service.scheduledCount == 0 && service.status == "Reminders are off.")
    }
    @Test func partialAddFailureIsVisibleRetryConvergesAndRoutesAreAllowlisted() async throws {
        let adapter = ControlledReminders(), service = ReminderCoordinator(adapter: adapter, prefix: "test.")
        let settings = enabled(); adapter.failAfter = 2
        service.reconcile(settings); await service.waitUntilSettled()
        #expect(service.status.contains("could not") && adapter.requests.count == 2 && service.scheduledCount == 2)
        adapter.failAfter = nil; service.reconcile(settings); await service.waitUntilSettled()
        #expect(service.scheduledCount == 28)
        service.receive("untrusted://entry/private"); #expect(!service.routeRequested)
        let request = try #require(try ReminderPlan.build(settings, prefix: "test.").first)
        service.receive(request.id); #expect(service.routeRequested && service.routeSlot == request.slotID)
        service.consumeRoute()
        let editor = UUID(); service.editorOpened(editor)
        service.receive(request.id); #expect(service.routeRequested && !service.canPresentRoute)
        service.editorClosed(editor); #expect(service.canPresentRoute)
        service.consumeRoute()
        let owner = UUID(); service.reflectionOpened(owner)
        service.receive(request.id); #expect(!service.routeRequested)
        service.reflectionClosed(owner); service.receive(request.id); #expect(service.routeRequested)
        var off = settings; off.enabled = false; service.reconcile(off); await service.waitUntilSettled()
        service.receive(request.id); #expect(!service.routeRequested)
    }
}
@MainActor private final class ControlledReminders: ReminderAdapter {
    var access = ReminderAuthorization.allowed
    var requests: [String: ReminderRequest] = [:]
    var foreign: [PendingReminder] = []
    var addCalls = 0
    var requestCalls = 0
    var failAfter: Int?
    var gate: ReminderTestGate?
    func permission() async -> ReminderPermission { ReminderPermission(authorization: access) }
    func requestPermission() async throws -> Bool { requestCalls += 1; access = .allowed; return true }
    func pending() async -> [PendingReminder] { foreign + requests.values.map { PendingReminder(id: $0.id, descriptor: $0) } }
    func add(_ request: ReminderRequest) async throws {
        if let gate { self.gate = nil; await gate.wait() }
        if let failAfter, addCalls >= failAfter { throw CocoaError(.fileWriteUnknown) }
        addCalls += 1; requests[request.id] = request
    }
    func remove(_ ids: [String]) async { for id in ids { requests.removeValue(forKey: id) } }
    func removeDelivered(prefix: String) async {}
}
private actor ReminderTestGate {
    var continuation: CheckedContinuation<Void, Never>?
    var observer: CheckedContinuation<Void, Never>?
    func wait() async { await withCheckedContinuation { continuation = $0; observer?.resume(); observer = nil } }
    func started() async { if continuation != nil { return }; await withCheckedContinuation { observer = $0 } }
    func release() { continuation?.resume(); continuation = nil }
}
