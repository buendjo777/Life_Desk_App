import EventKit
import Foundation

/// Where Live mode gets calendar events and adds one on Jose's click. Demo never uses it.
@MainActor
protocol CalendarSource: AnyObject {
    /// Asks for full access once. Returns whether Desk may read the calendar.
    func requestAccess() async -> Bool
    func events(from start: Date, to end: Date) async -> [CalEvent]
    /// Finance's trips: all-day events of two days or more in his iCloud calendars.
    func trips(from start: Date, to end: Date) async -> [CalEvent]
    /// Creates an event with a title and times only. Gives back its id, so Undo can remove it.
    func add(title: String, start: Date, end: Date, allDay: Bool) throws -> String?
    /// Removes an event Desk added itself (Undo). One that is already gone is fine.
    func remove(_ id: String) throws
}

/// EventKit, using the accounts already on the Mac. Desk holds no calendar credentials.
@MainActor
final class EventKitCalendar: CalendarSource {
    private let store = EKEventStore()
    private let queue = DispatchQueue(label: "app.desk.calendar", qos: .userInitiated)

    func requestAccess() async -> Bool {
        if EKEventStore.authorizationStatus(for: .event) == .fullAccess { return true }
        return (try? await store.requestFullAccessToEvents()) ?? false
    }

    func events(from start: Date, to end: Date) async -> [CalEvent] {
        await read { store in
            store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil)).map(Self.event)
        }
    }

    func trips(from start: Date, to end: Date) async -> [CalEvent] {
        await read { store in
            // His own iCloud calendars: no birthdays, no subscribed holiday calendars.
            let calendars = store.calendars(for: .event).filter {
                $0.source.title == "iCloud" && $0.type != .birthday && $0.allowsContentModifications
            }
            guard !calendars.isEmpty else { return [] }
            return store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: calendars))
                .map(Self.event).filter { Self.isLong($0) }
        }
    }

    /// EventKit answers in one go and takes its time over three years of trips, so it is asked away from the main thread.
    private func read(_ work: @escaping (EKEventStore) -> [CalEvent]) async -> [CalEvent] {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return [] }
        // Apple's advice for `events(matching:)` is to call it on another thread; the store itself is made only once.
        nonisolated(unsafe) let store = store, work = work
        return await withCheckedContinuation { answer in
            queue.async { answer.resume(returning: work(store)) }
        }
    }

    nonisolated private static func event(_ event: EKEvent) -> CalEvent {
        CalEvent(id: "\(event.eventIdentifier ?? UUID().uuidString)-\(event.startDate.timeIntervalSince1970)",
                 calendar: event.calendar?.title ?? "", title: event.title ?? "", start: event.startDate,
                 end: event.isAllDay ? allDayEnd(event.endDate, start: event.startDate) : event.endDate,
                 allDay: event.isAllDay, location: event.location)
    }

    /// The midnight after an all-day event's last day, as Desk's own files write it. EventKit ends it a second before that.
    nonisolated static func allDayEnd(_ end: Date, start: Date, _ calendar: Calendar = .current) -> Date {
        let midnight = calendar.startOfDay(for: end)
        return midnight == end && end > start ? end : calendar.date(byAdding: .day, value: 1, to: midnight) ?? end
    }

    /// All day, and two days or more: Saturday and Sunday are a trip.
    nonisolated static func isLong(_ event: CalEvent, _ calendar: Calendar = .current) -> Bool {
        event.allDay && (calendar.dateComponents([.day], from: calendar.startOfDay(for: event.start), to: event.end).day ?? 0) >= 2
    }

    /// Title and times only: no notes, links, locations or attendees. EventKit cannot add
    /// participants at all, so no invitation can leave Jose's account.
    func add(title: String, start: Date, end: Date, allDay: Bool) throws -> String? {
        guard let calendar = store.defaultCalendarForNewEvents else {
            throw Git.Failure(message: "No default calendar to add the event to.")
        }
        let event = EKEvent(eventStore: store)
        event.calendar = calendar
        event.title = title
        event.startDate = start
        event.endDate = end
        event.isAllDay = allDay
        try store.save(event, span: .thisEvent)
        return event.eventIdentifier
    }

    func remove(_ id: String) throws {
        guard let event = store.event(withIdentifier: id) else { return }
        try store.remove(event, span: .thisEvent)
    }
}
