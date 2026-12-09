import Foundation

// MARK: - Events
//
// Things that happen inside a school day: assemblies, yard duty, meetings, excursions. One row in
// events.csv is one event, or a series when `repeat` is set. A series runs on the weekday of `date`,
// every week, or only in Week A or Week B, up to `until` (or to the end of that term when `until` is
// empty). A repeat lands on school days only, so it skips weekends, days off and the gaps between
// terms. A one-off event shows on its date whatever kind of day it is. An all-day event with a
// `last_date` after `date` (a camp, say) runs every day from one to the other, weekends included,
// and does not repeat.

/// One event on one date. A repeating row gives one of these for each date it falls on.
struct EventItem: Identifiable, Equatable {
    /// The row's id in events.csv. The same for every date of a series.
    var rowID: String
    var date: String
    var start: String
    var end: String
    var title: String
    var kind: String
    var note: String
    var repeatRule: String
    var until: String
    /// The first and last day of a multi-day event. Both equal `date` for a one-day event.
    var firstDate: String = ""
    var lastDate: String = ""

    var id: String { rowID + "|" + date }
    var isMultiDay: Bool { !lastDate.isEmpty && lastDate > firstDate }
    var isAllDay: Bool { hm(start) == nil }
    var repeats: Bool { !repeatRule.isEmpty }
    /// Minutes after midnight, for sorting. Multi-day events come first, then all-day, then by time.
    var sortMinutes: Int { isMultiDay ? -2 : (hm(start) ?? -1) }
}

enum EventRepeat {
    /// What a `repeat` value means, in words.
    static func label(_ rule: String) -> String {
        switch rule {
        case "weekly": return "Every week"
        case "weekA": return "Every Week A"
        case "weekB": return "Every Week B"
        default: return "Does not repeat"
        }
    }
}

extension Database {
    /// The events on a date, in time order with all-day events first.
    func events(on date: String) -> [EventItem] {
        watch(.terms); watch(.nonteaching)
        return index(.events).eventsByDate[date] ?? []
    }

    func hasEvents(_ date: String) -> Bool { !events(on: date).isEmpty }

    /// Every event from one date to another, both included, in date and time order.
    func events(from a: String, through b: String) -> [EventItem] {
        Cal.dates(from: a, through: b).flatMap { events(on: $0) }
    }

    func eventRow(_ id: String) -> Row? {
        rows(.events).first { $0.s("id") == id }
    }

    /// The last date a series could fall on: `until` when it is a date on or after the first, otherwise
    /// the end of the first date's term, otherwise the first date itself.
    func seriesEnd(date: String, until: String) -> String {
        if Cal.parts(until) != nil, until >= date { return until }
        return termOf(date)?.end ?? date
    }

    /// Builds the index of events by date. Reads the tables straight from memory, so it can run while
    /// the lookup index is being built.
    func expandEvents(_ rows: [Row]) -> [String: [EventItem]] {
        var out: [String: [EventItem]] = [:]
        for r in rows {
            let first = r.s("date")
            guard Cal.parts(first) != nil, !r.s("title").trimmed.isEmpty || !r.s("kind").isEmpty else { continue }
            let rule = Lists.eventRepeats.contains(r.s("repeat")) ? r.s("repeat") : ""
            let last = r.s("last_date")
            let span = hm(r.s("start")) == nil && Cal.parts(last) != nil && last > first
            func item(_ d: String) -> EventItem {
                EventItem(rowID: r.s("id"), date: d, start: r.s("start"), end: r.s("end"),
                          title: r.s("title"), kind: r.s("kind"), note: r.s("note"),
                          repeatRule: span ? "" : rule, until: span ? "" : r.s("until"),
                          firstDate: first, lastDate: span ? last : first)
            }
            if span {
                for d in Cal.dates(from: first, through: last) { out[d, default: []].append(item(d)) }
                continue
            }
            if rule.isEmpty {
                out[first, default: []].append(item(first))
                continue
            }
            guard let a = Cal.dayNumber(first), let b = Cal.dayNumber(seriesEnd(date: first, until: r.s("until"))) else { continue }
            var n = a
            // A series is kept to the same span every loop over dates uses.
            while n <= b && n - a < Cal.maxSpan {
                let d = Cal.fromDayNumber(n)
                n += 7
                guard isSchoolDay(d) else { continue }
                if rule == "weekA" && weekLetter(d) != "A" { continue }
                if rule == "weekB" && weekLetter(d) != "B" { continue }
                out[d, default: []].append(item(d))
            }
        }
        for (d, list) in out {
            out[d] = list.sorted {
                $0.sortMinutes != $1.sortMinutes ? $0.sortMinutes < $1.sortMinutes
                    : $0.firstDate != $1.firstDate ? $0.firstDate < $1.firstDate
                    : $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
            }
        }
        return out
    }

    /// Adds an event, or changes the one with the same id. Blank times mean all day. Undo takes it back,
    /// because the Events popover saves when it closes, as Apple's Calendar does.
    func saveEvent(_ row: Row) {
        var r = row
        if r.s("id").isEmpty { r["id"] = uid() }
        let id = r.s("id")
        let exists = rows(.events).contains(where: { $0.s("id") == id })
        withUndo(exists ? "Change Event" : "Add Event", done: exists ? "Event changed" : "Event added", tables: [.events]) {
            if exists {
                update(.events, where: { $0.s("id") == id }) { old in
                    for k in TableName.events.header { old[k] = r.s(k) }
                }
            } else {
                var clean: Row = [:]
                for k in TableName.events.header { clean[k] = r.s(k) }
                append(.events, clean)
            }
            touch(.events)
        }
    }

    /// Deletes an event and every date of its series. Undo puts it back.
    func deleteEvent(_ id: String) {
        deleteRow(.events, id: id)
    }
}
