import SwiftUI

// MARK: - How each kind of event looks

enum EventStyle {
    static func symbol(_ kind: String) -> String {
        switch kind {
        case "Assembly": return "megaphone"
        case "Staff meeting": return "person.3"
        case "Yard duty": return "figure.walk"
        case "Incursion": return "sparkles"
        case "Excursion": return "bus"
        case "Camp": return "tent"
        case "Parent meeting": return "bubble.left.and.bubble.right"
        case "Due date": return "flag"
        case "Special day": return "star"
        default: return "calendar"
        }
    }

    static func colour(_ kind: String) -> Color {
        switch kind {
        case "Assembly", "Staff meeting", "Parent meeting": return .appBlue
        case "Yard duty": return .appAmber
        case "Incursion", "Excursion", "Camp": return .appGreen
        case "Due date": return .appRed
        case "Special day": return .ink2
        default: return .ink2
        }
    }

    /// "10:50 am to 11:20 am", or "All day".
    static func time(_ e: EventItem) -> String {
        if e.isMultiDay { return "\(shortDate(e.firstDate)) to \(shortDate(e.lastDate))" }
        guard !e.isAllDay else { return "All day" }
        return hm(e.end) == nil ? fmtTime(e.start) : "\(fmtTime(e.start)) to \(fmtTime(e.end))"
    }

    /// "10:50" for a month cell, or nothing for an all-day event.
    static func shortTime(_ e: EventItem) -> String {
        guard let v = hm(e.start) else { return "" }
        let h = v / 60 % 12 == 0 ? 12 : v / 60 % 12
        return "\(h):" + (v % 60 < 10 ? "0" : "") + String(v % 60)
    }

    /// "7 pm" or "4:45 pm", as Apple's Calendar shows times in a month.
    static func compactTime(_ t: String) -> String {
        guard let v = hm(t) else { return "" }
        let h = v / 60, m = v % 60
        let h12 = h % 12 == 0 ? 12 : h % 12
        return (m == 0 ? "\(h12)" : "\(h12):" + (m < 10 ? "0" : "") + String(m)) + (h < 12 ? " am" : " pm")
    }

    /// The title, or the kind when no title was typed.
    static func title(_ e: EventItem) -> String {
        e.title.trimmed.isEmpty ? (e.kind.isEmpty ? "Event" : e.kind) : e.title
    }
}

// MARK: - One event in a list

struct EventRowView: View {
    @Environment(AppModel.self) private var model
    var event: EventItem
    var showDate = false
    @State private var askDelete = false

    var body: some View {
        let tint = EventStyle.colour(event.kind)
        Button {
            model.sheet = .event(id: event.rowID, date: event.date)
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: EventStyle.symbol(event.kind))
                    .font(.body1Semibold)
                    .foregroundStyle(tint)
                    .frame(width: 22, height: 22)
                    .background(tint.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: Radius.tiny, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(EventStyle.title(event)).font(.bodyLargeSemibold)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(detail).font(.label).foregroundStyle(Color.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                    if !event.note.trimmed.isEmpty {
                        Text(event.note).font(.caption1).foregroundStyle(Color.ink2).lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Change this event")
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the event to change it")
        .contextMenu {
            Button("Edit Event…") { model.sheet = .event(id: event.rowID, date: event.date) }
            Button("Copy Details") { model.copyText(EventStyle.title(event) + ", " + longDate(event.date) + ", " + EventStyle.time(event), toast: "Copied") }
            Divider()
            Button("Delete…", role: .destructive) { askDelete = true }
        }
        .confirmationDialog(event.repeats ? "Delete this event and all its repeats?" : "Delete this event?",
                            isPresented: $askDelete) {
            Button("Delete", role: .destructive) { model.db.deleteEvent(event.rowID) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You can take it back with Edit, then Undo.")
        }
    }

    private var detail: String {
        var parts: [String] = []
        if showDate { parts.append("\(Cal.weekdayShort[dayIdx(event.date)]) \(shortDate(event.date))") }
        parts.append(EventStyle.time(event))
        if event.repeats { parts.append(EventRepeat.label(event.repeatRule)) }
        else if !event.kind.isEmpty && event.kind != "Other" { parts.append(event.kind) }
        return parts.joined(separator: " · ")
    }
}

// MARK: - The Events screen

/// Which event popover is open, and what it is anchored to (a day cell or an event in it).
struct EventTarget: Equatable {
    var eventID: String
    var date: String
    var anchor: String
}

/// A whole-day label from Settings (a day off or a day type), shown at the top of a day like a holiday.
private struct DayBadge: Identifiable {
    var id: String
    var title: String
    var tint: Color
    var symbol: String
}

/// A month laid out like Apple's Calendar: the month name large, a full-width grid with hairlines, weekends
/// shaded, days from the months either side in grey, all-day events as tinted bars and timed events with
/// a coloured line and the time. Click a day to select it, double-click to add an event, click an event to
/// change it. Arrow keys move the selection and Return adds an event on it.
struct EventsView: View {
    @Environment(AppModel.self) private var model
    /// The first day of the month shown.
    @State private var month = ""
    @State private var selected = ""
    @State private var editing: EventTarget? = nil
    /// The day whose full list is open from "2 more".
    @State private var listing: String? = nil
    @FocusState private var gridFocused: Bool
    /// When an event was last clicked, so a double-click on an event does not also add a new one.
    @State private var lastEventClick = Date.distantPast

    private static let minRow: CGFloat = 96

    var body: some View {
        let first = month.isEmpty ? Self.firstOfMonth(model.cursor) : month
        let day = selected.isEmpty ? model.cursor : selected
        let weeks = Self.weeks(first)
        VStack(spacing: 0) {
            header(first)
            weekdayRow
            Divider()
            GeometryReader { geo in
                let rows = CGFloat(max(1, weeks.count))
                let rowH = max(Self.minRow, (geo.size.height - (rows - 1)) / rows)
                ScrollView(.vertical) {
                    VStack(spacing: 1) {
                        ForEach(weeks, id: \.self) { week in
                            HStack(spacing: 1) {
                                ForEach(Array(week.enumerated()), id: \.element) { col, d in
                                    cell(d, col: col, first: first, selected: day, height: rowH)
                                }
                            }
                            .frame(height: rowH)
                        }
                    }
                    .background(Color.hairline)
                }
                .scrollDisabled(rowH * rows <= geo.size.height + 1)
            }
            .focusable()
            .focused($gridFocused)
            .focusEffectDisabled()
            .onMoveCommand { dir in move(dir, from: day, first: first) }
            .onKeyPress(.return) {
                editing = EventTarget(eventID: "", date: day, anchor: "c-" + day)
                return .handled
            }
        }
        .background(Color.cardBG)
        // A popover's day or event is gone once the month changes, so nothing stays marked as open.
        .onChange(of: month) { _, _ in editing = nil; listing = nil }
        .navigationTitle("Events")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { editing = EventTarget(eventID: "", date: day, anchor: "c-" + day) } label: {
                    Label("Add event", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
                .help("Add an event on the selected day")
            }
        }
    }

    // MARK: Header

    private func header(_ first: String) -> some View {
        let (y, m, _) = Cal.parts(first) ?? Cal.todayParts
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(Cal.monthLong[max(0, min(11, m - 1))]).font(.system(size: 30, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
            Text(String(y)).font(.system(size: 30, weight: .regular)).lineLimit(1).minimumScaleFactor(0.7)
            Spacer()
            HStack(spacing: 6) {
                Button { month = Self.shift(first, -1) } label: {
                    Image(systemName: "chevron.left").frame(width: 14)
                }
                .keyboardShortcut(.leftArrow, modifiers: .command)
                .accessibilityLabel("Previous month")
                .help("Show the month before (Cmd+Left)")
                Button("Today") {
                    month = Self.firstOfMonth(todayISO())
                    selected = todayISO()
                }
                .help("Show this month")
                Button { month = Self.shift(first, 1) } label: {
                    Image(systemName: "chevron.right").frame(width: 14)
                }
                .keyboardShortcut(.rightArrow, modifiers: .command)
                .accessibilityLabel("Next month")
                .help("Show the month after (Cmd+Right)")
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
        }
        .accessibilityElement(children: .contain)
        .padding(.horizontal, Space.page)
        .padding(.top, 14)
        .padding(.bottom, 6)
    }

    private var weekdayRow: some View {
        HStack(spacing: 1) {
            ForEach(0..<7, id: \.self) { i in
                Text(Cal.weekdayShort[i])
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(i >= 5 ? Color.ink2 : Color.primary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 8)
            }
        }
        .padding(.bottom, 6)
    }

    // MARK: One day

    @ViewBuilder
    private func cell(_ d: String, col: Int, first: String, selected: String, height: CGFloat) -> some View {
        let db = model.db
        let list = db.events(on: d)
        let badges = dayBadges(d)
        let inMonth = d.hasPrefix(String(first.prefix(7)))
        let isSel = d == selected
        // How many bars fit under the date, keeping one line for "2 more" when they do not all fit.
        let room = max(0, Int((height - 30) / 21))
        // Multi-day events go first so a camp's bar lines up from day to day, then days off, then the rest.
        let spans = list.filter(\.isMultiDay)
        let rest = list.filter { !$0.isMultiDay }
        let total = badges.count + list.count
        let shown = total > room ? max(0, room - 1) : total
        let spanCount = min(spans.count, shown)
        let badgeCount = min(badges.count, shown - spanCount)
        let eventCount = shown - spanCount - badgeCount
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Spacer(minLength: 0)
                dayNumber(d, inMonth: inMonth)
            }
            .padding(.trailing, 4)
            .padding(.bottom, 1)
            ForEach(spans.prefix(spanCount)) { e in chip(e, col: col) }
            ForEach(badges.prefix(badgeCount)) { b in
                allDayBar(title: b.title, tint: b.tint, symbol: b.symbol)
                    .help(b.title)
                    .accessibilityLabel(b.title)
            }
            ForEach(rest.prefix(eventCount)) { e in chip(e, col: col) }
            if total > shown {
                Button("\(total - shown) more") { listing = d }
                    .buttonStyle(.plain)
                    .font(.body1Medium)
                    .foregroundStyle(Color.ink2)
                    .padding(.leading, 4)
                    .help("Show everything on this day")
                    .popover(isPresented: Binding(get: { listing == d }, set: { if !$0 && listing == d { listing = nil } }),
                             arrowEdge: col >= 5 ? .leading : .trailing) {
                        dayList(d, badges: badges, events: list)
                    }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 3)
        .padding(.top, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(col >= 5 ? Color.appBG : Color.cardBG)
        .overlay(isSel ? Color.appBlue.opacity(0.14) : Color.clear)
        .overlay(Rectangle().strokeBorder(isSel ? Color.appBlue : Color.clear, lineWidth: 2))
        .contentShape(Rectangle())
        // Single click selects at once; double-click adds, unless an event is already open.
        .simultaneousGesture(TapGesture(count: 2).onEnded {
            guard Date().timeIntervalSince(lastEventClick) > 0.6 else { return }
            editing = EventTarget(eventID: "", date: d, anchor: "c-" + d)
        })
        .simultaneousGesture(TapGesture().onEnded {
            self.selected = d
            gridFocused = true
        })
        .popover(isPresented: anchored("c-" + d), arrowEdge: col >= 5 ? .leading : .trailing) {
            EventEditor(eventID: "", date: d, popover: true)
        }
        .contextMenu {
            Button("New Event on \(Cal.weekdayLong[dayIdx(d)]) \(shortDate(d))…") {
                editing = EventTarget(eventID: "", date: d, anchor: "c-" + d)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(longDate(d) + (total == 0 ? "" : ", \(total) item\(total == 1 ? "" : "s")"))
        .accessibilityAddTraits(isSel ? [.isSelected, .isButton] : .isButton)
        .accessibilityAction(named: "Select day") { self.selected = d }
        .accessibilityAction(named: "Add event") { editing = EventTarget(eventID: "", date: d, anchor: "c-" + d) }
    }

    @ViewBuilder
    private func dayNumber(_ d: String, inMonth: Bool) -> some View {
        let (_, m, n) = Cal.parts(d) ?? (0, 1, 1)
        let text = n == 1 ? "\(n) \(Cal.monthShort[max(0, min(11, m - 1))])" : String(n)
        if d == todayISO() {
            Text(text)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.onAccent)
                .padding(.horizontal, 7)
                .frame(minWidth: 26, minHeight: 26)
                .background(Capsule().fill(Color.appBlue))
        } else {
            Text(text)
                .font(.system(size: 15, weight: n == 1 ? .semibold : .regular))
                .foregroundStyle(inMonth ? Color.primary : Color.primary.opacity(0.45))
                .frame(minHeight: 26)
        }
    }

    /// Days off and day types from Settings, shown as all-day bars at the top of the day.
    private func dayBadges(_ d: String) -> [DayBadge] {
        let db = model.db
        var out: [DayBadge] = []
        if db.isNonTeaching(d) {
            let l = db.nonTeachingLabel(d)
            out.append(DayBadge(id: "nt", title: l.isEmpty ? "Day off" : l, tint: .appRed, symbol: "star.fill"))
        }
        if let t = db.overrideOf(d)?.s("type"), !t.isEmpty, t != "Normal" {
            out.append(DayBadge(id: "ov", title: t, tint: .appGreen, symbol: t == "Camp" ? "tent" : "flag.fill"))
        }
        return out
    }

    // MARK: Bars

    /// A tinted all-day bar. A day in the middle of a multi-day event joins the bars either side, and shows
    /// its title only on the first day and at the start of each week, as Apple's Calendar does.
    private func allDayBar(title: String, tint: Color, symbol: String, showTitle: Bool = true,
                           joinLeading: Bool = false, joinTrailing: Bool = false, strong: Bool = false) -> some View {
        let r = Radius.tiny - 2
        return HStack(spacing: 4) {
            if showTitle {
                Image(systemName: symbol)
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(Color.onAccent)
                    .frame(width: 14, height: 14)
                    .background(Circle().fill(tint))
                Text(title)
                    .font(.labelMedium)
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 3)
        .frame(height: 19)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: joinLeading ? 0 : r, bottomLeadingRadius: joinLeading ? 0 : r,
                                   bottomTrailingRadius: joinTrailing ? 0 : r, topTrailingRadius: joinTrailing ? 0 : r,
                                   style: .continuous)
                .fill(tint.opacity(strong ? 0.32 : 0.18))
        )
        .padding(.leading, joinLeading ? -3 : 0)
        .padding(.trailing, joinTrailing ? -3 : 0)
    }

    private func timedBar(_ e: EventItem, tint: Color) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 1.5).fill(tint).frame(width: 3, height: 14)
            Text(EventStyle.title(e))
                .font(.label)
                .foregroundStyle(Color.primary)
                .lineLimit(1)
            Spacer(minLength: 2)
            Text(EventStyle.compactTime(e.start))
                .font(.small)
                .foregroundStyle(Color.ink2)
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.horizontal, 3)
        .frame(height: 19)
    }

    private func chip(_ e: EventItem, col: Int) -> some View {
        let tint = EventStyle.colour(e.kind)
        let anchor = "e-" + e.id
        return Button {
            lastEventClick = Date()
            selected = e.date
            editing = EventTarget(eventID: e.rowID, date: e.date, anchor: anchor)
        } label: {
            Group {
                if e.isAllDay {
                    let starts = e.date == e.firstDate || dayIdx(e.date) == 0
                    allDayBar(title: EventStyle.title(e), tint: tint, symbol: EventStyle.symbol(e.kind),
                              showTitle: starts,
                              joinLeading: e.isMultiDay && e.date > e.firstDate && dayIdx(e.date) != 0,
                              joinTrailing: e.isMultiDay && e.date < e.lastDate && dayIdx(e.date) != 6,
                              strong: editing?.anchor == anchor)
                } else {
                    timedBar(e, tint: tint)
                        .background(editing?.anchor == anchor ? tint.opacity(0.25) : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: Radius.tiny - 2, style: .continuous))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(EventStyle.title(e) + ", " + EventStyle.time(e))
        .accessibilityLabel(EventStyle.title(e) + ", " + (e.kind.isEmpty ? "" : e.kind + ", ") + EventStyle.time(e))
        .popover(isPresented: anchored(anchor), arrowEdge: col >= 5 ? .leading : .trailing) {
            EventEditor(eventID: e.rowID, date: e.date, popover: true)
        }
    }

    /// Everything on one day, opened from "2 more".
    private func dayList(_ d: String, badges: [DayBadge], events: [EventItem]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(longDate(d)).font(.hSection).padding(.bottom, 4)
            ForEach(badges) { b in allDayBar(title: b.title, tint: b.tint, symbol: b.symbol) }
            ForEach(events) { e in
                Button {
                    listing = nil
                    // The list closes first, then the event opens in a sheet, so two popovers never overlap.
                    DispatchQueue.main.async { model.sheet = .event(id: e.rowID, date: e.date) }
                } label: {
                    Group {
                        if e.isAllDay {
                            allDayBar(title: EventStyle.title(e), tint: EventStyle.colour(e.kind), symbol: EventStyle.symbol(e.kind))
                        } else {
                            timedBar(e, tint: EventStyle.colour(e.kind))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .frame(width: 260, alignment: .leading)
    }

    // MARK: Selection

    private func anchored(_ anchor: String) -> Binding<Bool> {
        Binding(get: { editing?.anchor == anchor },
                set: { if !$0 && editing?.anchor == anchor { editing = nil } })
    }

    private func move(_ dir: MoveCommandDirection, from day: String, first: String) {
        let step: Int
        switch dir {
        case .left: step = -1
        case .right: step = 1
        case .up: step = -7
        case .down: step = 7
        @unknown default: step = 0
        }
        let next = addDays(day, step)
        selected = next
        if !next.hasPrefix(String(first.prefix(7))) { month = Self.firstOfMonth(next) }
    }

    // MARK: Dates

    static func firstOfMonth(_ d: String) -> String {
        let (y, m, _) = Cal.parts(d) ?? Cal.todayParts
        return Cal.make(y, m, 1)
    }

    static func shift(_ first: String, _ n: Int) -> String {
        guard let (y, m, _) = Cal.parts(first) else { return first }
        var ny = y, nm = m + n
        while nm < 1 { nm += 12; ny -= 1 }
        while nm > 12 { nm -= 12; ny += 1 }
        return Cal.make(ny, nm, 1)
    }

    /// The month as weeks of seven, Monday first, filled out with days from the months either side.
    static func weeks(_ first: String) -> [[String]] {
        guard let (y, m, _) = Cal.parts(first), let start = Cal.dayNumber(mondayOf(first)) else { return [] }
        let next = m == 12 ? Cal.daysFromCivil(y + 1, 1, 1) : Cal.daysFromCivil(y, m + 1, 1)
        let rows = (next - start + 6) / 7
        return (0..<rows).map { r in (0..<7).map { Cal.fromDayNumber(start + r * 7 + $0) } }
    }
}

// MARK: - Today's events, in the Today side panel

struct EventsPanel: View {
    @Environment(AppModel.self) private var model
    var date: String

    var body: some View {
        let db = model.db
        let next = addDays(date, dayIdx(date) == 4 ? 3 : (dayIdx(date) == 5 ? 2 : 1))
        let now = db.events(on: date)
        let later = db.events(on: next)
        let isToday = date == todayISO()
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Events").font(.body1Semibold)
                Spacer()
                Button { model.sheet = .event(id: "", date: date) } label: {
                    Image(systemName: "plus").frame(minWidth: 28, minHeight: 28).contentShape(Rectangle()).padding(-5)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.appBlue)
                .accessibilityLabel("Add event")
                .help("Add an event on this day")
            }
            VStack(alignment: .leading, spacing: 8) {
                if now.isEmpty && later.isEmpty {
                    Text("Nothing on.").font(.caption1).foregroundStyle(Color.ink2)
                } else {
                    if now.isEmpty {
                        Text(isToday ? "Nothing on today." : "Nothing on this day.").font(.caption1).foregroundStyle(Color.ink2)
                    }
                    ForEach(now) { e in EventRowView(event: e) }
                    if !later.isEmpty {
                        Text(isToday && next == addDays(date, 1) ? "Tomorrow" : Cal.weekdayLong[dayIdx(next)])
                            .font(.labelSemibold).foregroundStyle(Color.ink2)
                            .padding(.top, now.isEmpty ? 0 : 4)
                        ForEach(later) { e in EventRowView(event: e) }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(padding: 10)
        }
    }
}

// MARK: - Add or change an event

/// The event editor in a sheet (from Today and lists), keeping Save and Cancel buttons.
struct EventSheet: View {
    var eventID: String
    var date: String
    var body: some View { EventEditor(eventID: eventID, date: date, popover: false) }
}

/// Adds or changes an event. In a popover (the Events screen) it saves when it closes, as Apple's
/// Calendar does, and Undo takes the change back. In a sheet it has Save and Cancel.
struct EventEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var eventID: String
    var date: String
    var popover: Bool

    @State private var row: Row = [:]
    @State private var original: Row = [:]
    @State private var allDay = true
    @State private var loaded = false
    @State private var askDelete = false
    @State private var confirmingDelete = false
    /// Set once the popover has saved or deleted, so closing it does not save again.
    @State private var finishedUp = false
    /// The class folder open when the editor opened. Closing never saves into a different class.
    @State private var folderAtLoad = ""
    @FocusState private var titleFocused: Bool

    private var isNew: Bool { original.s("id").isEmpty }
    /// An all-day event whose last day is after its first, such as a camp.
    private var multiDay: Bool { allDay && Cal.parts(row.s("last_date")) != nil && row.s("last_date") > day }
    private var day: String { row.s("date").isEmpty ? date : row.s("date") }
    private var dirty: Bool {
        loaded && finished(row, allDay: allDay) != finished(original, allDay: hm(original.s("start")) == nil)
    }

    var body: some View {
        Group {
            if popover { popoverBody } else { sheetBody }
        }
        .onAppear(perform: load)
        // A camp is a whole-day thing, so choosing it switches All day on.
        .onChange(of: row.s("kind")) { _, k in if k == "Camp" { allDay = true } }
        .confirmationDialog(original.s("repeat").isEmpty ? "Delete this event?" : "Delete this event and all its repeats?",
                            isPresented: $askDelete) {
            Button("Delete", role: .destructive) {
                finishedUp = true
                model.db.deleteEvent(original.s("id"))
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You can take it back with Edit, then Undo.")
        }
    }

    // MARK: Layouts

    private var sheetBody: some View {
        SheetFrame(title: isNew ? "Add event" : "Edit event",
                   subtitle: !isNew && !original.s("repeat").isEmpty ? "Changes apply to every date in the series." : longDate(day),
                   dirty: dirty,
                   confirmTitle: isNew ? "Add event" : "Save",
                   confirmDisabled: problem != nil,
                   onConfirm: save) {
            LineField(label: "Title", text: b("title"), placeholder: "Yard duty (oval)")
            fields
            notes
            if !isNew {
                Divider().padding(.top, 4)
                Button("Delete event", role: .destructive) { askDelete = true }
                    .foregroundStyle(Color.appRed)
                    .help("Delete this event")
            }
        }
    }

    private var popoverBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Title", text: b("title"))
                .textFieldStyle(.plain)
                .font(.system(size: 17, weight: .semibold))
                .focused($titleFocused)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(Color.fillFaint)
                .clipShape(RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
                .onSubmit { done() }
            if !isNew && !original.s("repeat").isEmpty {
                Text("Changes apply to every date in the series.").font(.label).foregroundStyle(Color.ink2)
            }
            fields
            notes
            // Delete asks inside the popover, so no second window opens over it.
            if confirmingDelete {
                VStack(alignment: .leading, spacing: 8) {
                    Text(original.s("repeat").isEmpty ? "Delete this event?" : "Delete this event and all its repeats?")
                        .font(.body1Semibold)
                    Text("You can take it back with Edit, then Undo.").font(.label).foregroundStyle(Color.ink2)
                    HStack {
                        Spacer()
                        Button("Cancel") { confirmingDelete = false }
                        Button("Delete", role: .destructive) {
                            finishedUp = true
                            model.db.deleteEvent(original.s("id"))
                            dismiss()
                        }
                        .foregroundStyle(Color.appRed)
                    }
                }
                .padding(10)
                .background(Color.appRed.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
            } else {
                HStack {
                    if !isNew {
                        Button("Delete") { confirmingDelete = true }
                            .foregroundStyle(Color.appRed)
                            .help("Delete this event")
                    }
                    Spacer()
                    Button(isNew ? "Add event" : "Done") { done() }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(problem != nil)
                }
            }
        }
        .padding(16)
        .frame(width: 360)
        .onAppear { if isNew { titleFocused = true } }
        // Closing the popover by clicking away keeps the change, as in Apple's Calendar.
        .onDisappear {
            guard !finishedUp, dirty else { return }
            // Only save into the class the editor was opened in, and never over a row that was deleted,
            // reloaded or changed somewhere else while the popover was open.
            guard model.folder.url.path == folderAtLoad else { return }
            if !isNew && model.db.eventRow(original.s("id")) != original {
                model.showToast("The event changed while it was open, so your edit was not saved")
                return
            }
            var r = row
            // A title cleared on an existing event keeps its old title, so the other changes are not lost.
            if !isNew && r.s("title").trimmed.isEmpty { r["title"] = original.s("title") }
            row = r
            guard problem == nil else { return }
            model.db.saveEvent(finished(r, allDay: allDay))
        }
    }

    /// Date, time, repeat and kind, as labelled rows.
    private var fields: some View {
        let db = model.db
        let d = day
        let rule = row.s("repeat")
        return Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 10) {
            GridRow {
                label("Date")
                HStack(spacing: 12) {
                    DatePicker("Date", selection: isoBinding({ d }, { nd in
                        // A multi-day event keeps its length when its first day moves.
                        if multiDay { row["last_date"] = addDays(row.s("last_date"), daysBetween(d, nd)) }
                        row["date"] = nd
                        // A last date now before the first is dropped, so the series runs to the end of term instead.
                        if Cal.parts(row.s("until")) != nil && row.s("until") < nd { row["until"] = "" }
                    }), displayedComponents: .date)
                        .labelsHidden()
                        .datePickerStyle(.compact)
                    Toggle("All day", isOn: Binding(get: { allDay }, set: { on in
                        allDay = on
                        if !on && hm(row.s("start")) == nil {
                            row["start"] = "09:00"
                            row["end"] = "09:30"
                        }
                    }))
                    .toggleStyle(.checkbox)
                    .fixedSize()
                }
            }
            if allDay {
                GridRow(alignment: .firstTextBaseline) {
                    label("To")
                    VStack(alignment: .leading, spacing: 4) {
                        DatePicker("Last day", selection: isoBinding({ multiDay ? row.s("last_date") : d },
                                                                     { row["last_date"] = $0 > d ? $0 : "" }),
                                   in: isoBinding({ d }, { _ in }).wrappedValue...,
                                   displayedComponents: .date)
                            .labelsHidden()
                            .datePickerStyle(.compact)
                        if multiDay {
                            let n = daysBetween(d, row.s("last_date")) + 1
                            Text("Runs every day for \(n) days, \(shortDate(d)) to \(shortDate(row.s("last_date"))). It does not repeat.")
                                .font(.label).foregroundStyle(Color.ink2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            if !allDay {
                GridRow(alignment: .firstTextBaseline) {
                    label("Time")
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            DatePicker("Start", selection: time("start"), displayedComponents: .hourAndMinute)
                                .labelsHidden()
                            Text("to").font(.label).foregroundStyle(Color.ink2)
                            DatePicker("End", selection: time("end"), displayedComponents: .hourAndMinute)
                                .labelsHidden()
                        }
                        if !db.periods.isEmpty {
                            Menu("Use bell times") {
                                ForEach(db.periods) { p in
                                    Button("\(p.name), \(fmtTime(p.start)) to \(fmtTime(p.end))") {
                                        row["start"] = p.start
                                        row["end"] = p.end
                                    }
                                }
                            }
                            .fixedSize()
                            .help("Use the times of a period")
                        }
                    }
                }
            }
            if !multiDay {
            GridRow {
                label("Repeat")
                Picker("Repeat", selection: b("repeat")) {
                    ForEach(Lists.eventRepeats, id: \.self) { r in Text(EventRepeat.label(r)).tag(r) }
                }
                .labelsHidden()
                .fixedSize()
            }
            }
            if !rule.isEmpty && !multiDay {
                GridRow(alignment: .firstTextBaseline) {
                    label("Until")
                    VStack(alignment: .leading, spacing: 4) {
                        DatePicker("Until", selection: isoBinding({ db.seriesEnd(date: d, until: row.s("until")) },
                                                                  { row["until"] = $0 }),
                                   in: isoBinding({ d }, { _ in }).wrappedValue...,
                                   displayedComponents: .date)
                            .labelsHidden()
                            .datePickerStyle(.compact)
                        Text(repeatNote(d))
                            .font(.label).foregroundStyle(Color.ink2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            GridRow {
                label("Kind")
                Picker("Kind", selection: b("kind")) {
                    // A kind typed by hand that is not on the list is kept and shown, not lost.
                    ForEach(Lists.eventKinds + (Lists.eventKinds.contains(row.s("kind")) ? [] : [row.s("kind")]), id: \.self) { k in
                        Label(k.isEmpty ? "None" : k, systemImage: EventStyle.symbol(k)).tag(k)
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
        }
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Add a note", text: b("note"), axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(1...3)
            if let p = problem, !(popover && p == Self.needsTitle) {
                Text(p).font(.label).foregroundStyle(Color.appRed)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func label(_ t: String) -> some View {
        Text(t).font(.labelSemibold).foregroundStyle(Color.ink2).gridColumnAlignment(.trailing)
    }

    // MARK: Fields

    private func b(_ k: String) -> Binding<String> {
        Binding(get: { row.s(k) }, set: { row[k] = $0 })
    }

    /// A time picker over an "HH:mm" cell, snapped to five minutes. Moving the start keeps the length.
    private func time(_ k: String) -> Binding<Date> {
        Binding(
            get: {
                let v = hm(row.s(k)) ?? 540
                return Calendar.current.date(from: DateComponents(year: 2000, month: 1, day: 1, hour: v / 60, minute: v % 60)) ?? Date()
            },
            set: { d in
                let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                let m = ((c.minute ?? 0) + 2) / 5 * 5
                let total = min(23 * 60 + 55, (c.hour ?? 0) * 60 + m)
                if k == "start", let a = hm(row.s("start")), let z = hm(row.s("end")), z > a {
                    let end = min(23 * 60 + 55, total + (z - a))
                    row["end"] = String(format: "%02d:%02d", end / 60, end % 60)
                }
                row[k] = String(format: "%02d:%02d", total / 60, total % 60)
            }
        )
    }

    private static let needsTitle = "Type a title."

    private var problem: String? {
        if row.s("title").trimmed.isEmpty { return Self.needsTitle }
        if !allDay, let a = hm(row.s("start")), let z = hm(row.s("end")), z <= a { return "The end time needs to be after the start." }
        if !row.s("repeat").isEmpty, Cal.parts(row.s("until")) != nil, row.s("until") < day {
            return "The last date needs to be on or after the first."
        }
        return nil
    }

    private func repeatNote(_ d: String) -> String {
        let db = model.db
        let end = db.seriesEnd(date: d, until: row.s("until"))
        var probe = finished(row, allDay: allDay)
        probe["id"] = "probe"
        let n = db.expandEvents([probe]).values.reduce(0) { $0 + $1.count }
        if n == 0 { return "No school days to land on. Check the date is a school day inside a term." }
        return "On \(Cal.weekdayLong[dayIdx(d)])s, school days only. Falls on \(n) day\(n == 1 ? "" : "s") up to \(dLong(end))."
    }

    // MARK: Load and save

    private func load() {
        guard !loaded else { return }
        folderAtLoad = model.folder.url.path
        if !eventID.isEmpty, let r = model.db.eventRow(eventID) {
            original = r
            row = r
        } else if !eventID.isEmpty {
            // Deleted or reloaded away since the list was drawn. Say so instead of opening a blank event.
            finishedUp = true
            model.showToast("That event is no longer there")
            dismiss()
            return
        } else {
            row = ["date": date, "kind": "Other", "repeat": ""]
            original = row
        }
        allDay = hm(row.s("start")) == nil
        loaded = true
    }

    /// The row as it would be saved: trimmed, times cleared for all day, `until` filled for a series.
    private func finished(_ r: Row, allDay: Bool) -> Row {
        var out: Row = [:]
        for k in TableName.events.header { out[k] = r.s(k).trimmingCharacters(in: .whitespaces) }
        if out.s("date").isEmpty { out["date"] = date }
        if allDay { out["start"] = ""; out["end"] = "" }
        // Only an all-day event can run over several days, and then it does not repeat.
        if !allDay || Cal.parts(out.s("last_date")) == nil || out.s("last_date") <= out.s("date") {
            out["last_date"] = ""
        } else {
            out["repeat"] = ""
        }
        if out.s("repeat").isEmpty {
            out["until"] = ""
        } else if Cal.parts(out.s("until")) == nil {
            out["until"] = model.db.seriesEnd(date: out.s("date"), until: "")
        }
        return out
    }

    /// Popover: save if anything changed, then close.
    private func done() {
        guard problem == nil else { return }
        if dirty {
            if !isNew && model.db.eventRow(original.s("id")) != original {
                model.showToast("The event changed while it was open, so your edit was not saved")
            } else {
                model.db.saveEvent(finished(row, allDay: allDay))
            }
        }
        finishedUp = true
        dismiss()
    }

    /// Sheet: Save.
    private func save() {
        guard problem == nil else { return }
        model.db.saveEvent(finished(row, allDay: allDay))
        finishedUp = true
        dismiss()
    }
}
