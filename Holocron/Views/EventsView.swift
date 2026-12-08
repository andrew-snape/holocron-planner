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
        case "Incursion", "Excursion": return .appGreen
        case "Due date": return .appRed
        case "Special day": return .ink2
        default: return .ink2
        }
    }

    /// "10:50 am to 11:20 am", or "All day".
    static func time(_ e: EventItem) -> String {
        guard !e.isAllDay else { return "All day" }
        return hm(e.end) == nil ? fmtTime(e.start) : "\(fmtTime(e.start)) to \(fmtTime(e.end))"
    }

    /// "10:50" for a month cell, or nothing for an all-day event.
    static func shortTime(_ e: EventItem) -> String {
        guard let v = hm(e.start) else { return "" }
        let h = v / 60 % 12 == 0 ? 12 : v / 60 % 12
        return "\(h):" + (v % 60 < 10 ? "0" : "") + String(v % 60)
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

struct EventsView: View {
    @Environment(AppModel.self) private var model
    /// The first day of the month shown.
    @State private var month = ""
    @State private var selected = ""

    var body: some View {
        let first = month.isEmpty ? Self.firstOfMonth(model.cursor) : month
        let day = selected.isEmpty ? model.cursor : selected
        ScrollView {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 18) {
                    grid(first, selected: day).frame(minWidth: 620, maxWidth: .infinity)
                    side(day).frame(width: 300)
                }
                VStack(alignment: .leading, spacing: 18) {
                    grid(first, selected: day).frame(minWidth: 560)
                    side(day)
                }
            }
            .padding(Space.page)
        }
        .navigationTitle("Events")
        .navigationSubtitle(Self.monthTitle(first))
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button { month = Self.shift(first, -1) } label: { Label("Previous month", systemImage: "chevron.left") }
                    .help("Show the month before")
                Button("This month") {
                    month = Self.firstOfMonth(todayISO())
                    selected = todayISO()
                }
                .help("Show this month")
                Button { month = Self.shift(first, 1) } label: { Label("Next month", systemImage: "chevron.right") }
                    .help("Show the month after")
            }
            ToolbarItem(placement: .primaryAction) {
                Button { model.sheet = .event(id: "", date: day) } label: { Label("Add event", systemImage: "plus") }
                    .buttonStyle(.borderedProminent)
                    .help("Add an event on the selected day")
            }
        }
    }

    // MARK: Month grid

    private func grid(_ first: String, selected: String) -> some View {
        let today = todayISO()
        return VStack(spacing: 6) {
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { i in
                    Text(Cal.weekdayShort[i]).font(.labelSemibold).foregroundStyle(Color.ink2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 6)
                }
            }
            ForEach(Array(Self.weeks(first).enumerated()), id: \.offset) { _, week in
                HStack(spacing: 6) {
                    ForEach(0..<7, id: \.self) { i in
                        cell(week[i], today: today, selected: selected)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func cell(_ d: String?, today: String, selected: String) -> some View {
        if let d {
            let db = model.db
            let list = db.events(on: d)
            let school = db.isSchoolDay(d)
            let off = db.nonTeachingLabel(d)
            let ov = db.overrideOf(d).map { $0.s("type") } ?? ""
            let isSel = d == selected
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(String(Cal.parts(d)?.2 ?? 0))
                        .font(.labelSemibold)
                        .foregroundStyle(d == today ? Color.onAccent : (school ? Color.primary : Color.ink2))
                        .frame(minWidth: 20, minHeight: 20)
                        .background(Circle().fill(d == today ? Color.appBlue : Color.clear))
                    Spacer(minLength: 0)
                }
                if db.isNonTeaching(d) {
                    Text(off.isEmpty ? "Day off" : off).font(.labelMedium).foregroundStyle(Color.appRed).lineLimit(1)
                } else if !ov.isEmpty && ov != "Normal" {
                    Text(ov).font(.label).foregroundStyle(Color.ink2).lineLimit(1)
                }
                ForEach(list.prefix(3)) { e in chip(e) }
                if list.count > 3 {
                    Text("+\(list.count - 3) more").font(.label).foregroundStyle(Color.ink2)
                }
                Spacer(minLength: 0)
            }
            .padding(5)
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
            .background(school ? Color.cardBG : Color.fillFaint)
            .clipShape(RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
                    .stroke(isSel ? Color.appBlue : Color.hairline, lineWidth: isSel ? 2 : 1)
            )
            .contentShape(Rectangle())
            // Single click selects at once; double-click adds. The day is also a button for the keyboard and VoiceOver.
            .simultaneousGesture(TapGesture(count: 2).onEnded { model.sheet = .event(id: "", date: d) })
            .simultaneousGesture(TapGesture().onEnded { self.selected = d })
            .focusable()
            .onKeyPress(.space) { self.selected = d; return .handled }
            .onKeyPress(.return) { model.sheet = .event(id: "", date: d); return .handled }
            .contextMenu {
                Button("Add Event on This Day…") { model.sheet = .event(id: "", date: d) }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(longDate(d) + (list.isEmpty ? "" : ", \(list.count) event\(list.count == 1 ? "" : "s")"))
            .accessibilityAddTraits(isSel ? [.isSelected, .isButton] : .isButton)
            .accessibilityAction { self.selected = d }
        } else {
            Color.clear.frame(maxWidth: .infinity, minHeight: 96)
        }
    }

    private func chip(_ e: EventItem) -> some View {
        let tint = EventStyle.colour(e.kind)
        let t = EventStyle.shortTime(e)
        return Button {
            model.sheet = .event(id: e.rowID, date: e.date)
        } label: {
            HStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 1.5).fill(tint).frame(width: 3)
                Text((t.isEmpty ? "" : t + " ") + EventStyle.title(e))
                    .font(.label)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 1)
            .padding(.trailing, 3)
            .background(tint.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(EventStyle.title(e) + ", " + EventStyle.time(e))
    }

    // MARK: Side column

    private func side(_ day: String) -> some View {
        let db = model.db
        let list = db.events(on: day)
        let today = todayISO()
        let coming = db.events(from: today, through: addDays(today, 13))
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(longDate(day)).font(.hSection)
                    Spacer()
                    Button { model.sheet = .event(id: "", date: day) } label: { Label("Add", systemImage: "plus") }
                        .controlSize(.small)
                        .help("Add an event on this day")
                }
                if db.isNonTeaching(day) {
                    Text(db.nonTeachingLabel(day).isEmpty ? "Day off." : db.nonTeachingLabel(day) + ".")
                        .font(.caption1).foregroundStyle(Color.appRed)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if list.isEmpty {
                    Text("Nothing on. Double-click a day to add an event.").font(.caption1).foregroundStyle(Color.ink2)
                } else {
                    ForEach(list) { e in EventRowView(event: e) }
                }
            }
            .card()

            Text("Next two weeks").font(.body1Semibold).padding(.top, 4)
            if coming.isEmpty {
                Text("Nothing in the next two weeks.").font(.caption1).foregroundStyle(Color.ink2)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(coming.prefix(15)) { e in EventRowView(event: e, showDate: true) }
                    if coming.count > 15 {
                        Text("And \(coming.count - 15) more.").font(.caption1).foregroundStyle(Color.ink2)
                    }
                }
                .card(padding: 12)
            }
        }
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

    static func monthTitle(_ first: String) -> String {
        guard let (y, m, _) = Cal.parts(first), (1...12).contains(m) else { return "" }
        return "\(Cal.monthLong[m - 1]) \(y)"
    }

    /// The month as weeks of seven, Monday first, with nil for days outside the month.
    static func weeks(_ first: String) -> [[String?]] {
        guard let (y, m, _) = Cal.parts(first) else { return [] }
        let next = m == 12 ? Cal.daysFromCivil(y + 1, 1, 1) : Cal.daysFromCivil(y, m + 1, 1)
        let days = Cal.civilFromDays(next - 1).2
        var c: [String?] = Array(repeating: nil, count: dayIdx(first))
        for d in 1...days { c.append(Cal.make(y, m, d)) }
        while c.count % 7 != 0 { c.append(nil) }
        return stride(from: 0, to: c.count, by: 7).map { Array(c[$0..<$0 + 7]) }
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

struct EventSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var eventID: String
    var date: String

    @State private var row: Row = [:]
    @State private var original: Row = [:]
    @State private var allDay = true
    @State private var loaded = false
    @State private var askDelete = false

    private var isNew: Bool { original.s("id").isEmpty }

    var body: some View {
        let db = model.db
        let d = row.s("date").isEmpty ? date : row.s("date")
        let rule = row.s("repeat")
        let problem = self.problem
        SheetFrame(title: isNew ? "Add event" : "Edit event",
                   subtitle: !isNew && !original.s("repeat").isEmpty ? "Changes apply to every date in the series." : longDate(d),
                   dirty: loaded && finished(row, allDay: allDay) != finished(original, allDay: hm(original.s("start")) == nil),
                   confirmTitle: isNew ? "Add event" : "Save",
                   confirmDisabled: problem != nil,
                   onConfirm: save) {
            LineField(label: "Title", text: b("title"), placeholder: "Yard duty (oval)")
            VStack(alignment: .leading, spacing: 4) {
                FieldLabel(text: "Kind")
                Picker("Kind", selection: b("kind")) {
                    // A kind typed by hand that is not on the list is kept and shown, not lost.
                    ForEach(Lists.eventKinds + (Lists.eventKinds.contains(row.s("kind")) ? [] : [row.s("kind")]), id: \.self) { k in
                        Label(k.isEmpty ? "None" : k, systemImage: EventStyle.symbol(k)).tag(k)
                    }
                }
                .labelsHidden()
            }
            VStack(alignment: .leading, spacing: 4) {
                FieldLabel(text: "Date")
                DatePicker("Date", selection: isoBinding({ d }, { nd in
                    row["date"] = nd
                    // A last date now before the first is dropped, so the series runs to the end of term instead.
                    if Cal.parts(row.s("until")) != nil && row.s("until") < nd { row["until"] = "" }
                }), displayedComponents: .date)
                    .labelsHidden()
                    .datePickerStyle(.compact)
            }
            VStack(alignment: .leading, spacing: 8) {
                Toggle("All day", isOn: Binding(get: { allDay }, set: { on in
                    allDay = on
                    if !on && hm(row.s("start")) == nil {
                        row["start"] = "09:00"
                        row["end"] = "09:30"
                    }
                }))
                .toggleStyle(.checkbox)
                if !allDay {
                    HStack(spacing: 12) {
                        DatePicker("Start", selection: time("start"), displayedComponents: .hourAndMinute)
                        DatePicker("End", selection: time("end"), displayedComponents: .hourAndMinute)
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
            VStack(alignment: .leading, spacing: 4) {
                FieldLabel(text: "Repeat")
                Picker("Repeat", selection: b("repeat")) {
                    ForEach(Lists.eventRepeats, id: \.self) { r in Text(EventRepeat.label(r)).tag(r) }
                }
                .labelsHidden()
                if !rule.isEmpty {
                    HStack(spacing: 8) {
                        Text("Until").font(.label).foregroundStyle(Color.ink2)
                        DatePicker("Until", selection: isoBinding({ db.seriesEnd(date: d, until: row.s("until")) },
                                                                  { row["until"] = $0 }),
                                   in: isoBinding({ d }, { _ in }).wrappedValue...,
                                   displayedComponents: .date)
                            .labelsHidden()
                            .datePickerStyle(.compact)
                    }
                    Text(repeatNote(d))
                        .font(.label).foregroundStyle(Color.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            LineField(label: "Note", hint: "Optional", text: b("note"), placeholder: "Bring the first aid bag")
            if let problem {
                Text(problem).font(.label).foregroundStyle(Color.appRed)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !isNew {
                Divider().padding(.top, 4)
                Button("Delete event", role: .destructive) { askDelete = true }
                    .foregroundStyle(Color.appRed)
                    .help("Delete this event")
            }
        }
        .onAppear(perform: load)
        .confirmationDialog(original.s("repeat").isEmpty ? "Delete this event?" : "Delete this event and all its repeats?",
                            isPresented: $askDelete) {
            Button("Delete", role: .destructive) {
                model.db.deleteEvent(original.s("id"))
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You can take it back with Edit, then Undo.")
        }
    }

    // MARK: Fields

    private func b(_ k: String) -> Binding<String> {
        Binding(get: { row.s(k) }, set: { row[k] = $0 })
    }

    /// A time picker over an "HH:mm" cell, snapped to five minutes.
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
                row[k] = String(format: "%02d:%02d", total / 60, total % 60)
            }
        )
    }

    private var problem: String? {
        if row.s("title").trimmed.isEmpty { return "Type a title." }
        if !allDay, let a = hm(row.s("start")), let z = hm(row.s("end")), z <= a { return "The end time needs to be after the start." }
        if !row.s("repeat").isEmpty {
            let d = row.s("date")
            if Cal.parts(row.s("until")) != nil && row.s("until") < d { return "The last date needs to be on or after the first." }
        }
        return nil
    }

    private func repeatNote(_ d: String) -> String {
        let db = model.db
        let end = db.seriesEnd(date: d, until: row.s("until"))
        var probe = finished(row, allDay: allDay)
        probe["id"] = "probe"
        let n = db.expandEvents([probe]).count
        let day = Cal.weekdayLong[dayIdx(d)]
        if n == 0 {
            return "No school days to land on. Check the date is a school day inside a term."
        }
        return "On \(day)s, school days only, so weekends, days off and holidays are skipped. Falls on \(n) day\(n == 1 ? "" : "s") up to \(dLong(end))."
    }

    // MARK: Load and save

    private func load() {
        guard !loaded else { return }
        if !eventID.isEmpty, let r = model.db.eventRow(eventID) {
            original = r
            row = r
        } else if !eventID.isEmpty {
            // Deleted or reloaded away since the list was drawn. Say so instead of opening a blank event.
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
        if out.s("repeat").isEmpty {
            out["until"] = ""
        } else if Cal.parts(out.s("until")) == nil {
            out["until"] = model.db.seriesEnd(date: out.s("date"), until: "")
        }
        return out
    }

    private func save() {
        guard problem == nil else { return }
        model.db.saveEvent(finished(row, allDay: allDay))
        dismiss()
    }
}
