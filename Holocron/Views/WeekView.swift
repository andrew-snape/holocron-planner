import SwiftUI
import AppKit

struct WeekView: View {
    @Environment(AppModel.self) private var model
    @State private var viewport: CGFloat = 900
    @AppStorage(PrintWeek.intentionsKey) private var printIntentions = true

    var body: some View {
        let db = model.db
        let mon = model.shownMonday
        let wk = db.weekLetter(mon) ?? "A"
        let tm = db.termOf(mon)
        let lead = tm.map { "Term \($0.term) Week \(db.termWeek(mon) ?? 0)" } ?? "Outside term"
        let subjects = db.timetableSubjects

        let colWidth = max(150, (viewport - 20 - WeekGrid.labelW - 4 * 5) / 5)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Type in a slot, press Return to open the plan, drag to swap, right-click for more.")
                    .font(.label).foregroundStyle(Color.ink2).fixedSize(horizontal: false, vertical: true)
                ScrollView(.horizontal, showsIndicators: true) {
                    WeekGrid(mon: mon, wk: wk, colW: colWidth)
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { viewport = $0 }
                .padding(10)
                .background(Color.fillFaint)
                .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            }
            .padding(24)
        }
        .navigationTitle(lead)
        .navigationSubtitle("\(shortDate(mon)) to \(shortDate(addDays(mon, 4))) · Week \(wk)")
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button { model.weekMonday = addDays(mon, -7) } label: { Label("Last Week", systemImage: "chevron.left") }
                    .help("Go to the week before")
                Button("This Week") { model.weekMonday = nil }
                    .help("Go to this week")
                Button { model.weekMonday = addDays(mon, 7) } label: { Label("Next Week", systemImage: "chevron.right") }
                    .help("Go to the next week")
            }
            ToolbarItemGroup(placement: .primaryAction) {
                Picker("Subject", selection: Binding(get: { model.weekFilter }, set: { model.weekFilter = $0 })) {
                    Text("All subjects").tag("")
                    ForEach(subjects, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
                .help("Show one subject or all of them")
                Menu {
                    Button("Print Week...") { PrintWeek.open(model: model) }
                    Button("Save as PDF...") { PrintWeek.save(model: model) }
                    Divider()
                    Toggle("Include learning intentions", isOn: $printIntentions)
                } label: {
                    Label("Print", systemImage: "printer")
                }
                .help("Print this week on one A4 page, or save it as a PDF")
            }
        }
    }
}

struct WeekGrid: View {
    @Environment(AppModel.self) private var model
    var mon: String
    var wk: String
    var colW: CGFloat
    static let labelW: CGFloat = 96

    var body: some View {
        let db = model.db
        let ps = db.periods
        Grid(alignment: .topLeading, horizontalSpacing: 4, verticalSpacing: 4) {
            GridRow {
                Color.clear.frame(width: WeekGrid.labelW, height: 1)
                ForEach(0..<5, id: \.self) { i in
                    let d = addDays(mon, i)
                    let isToday = d == todayISO()
                    HStack(spacing: 5) {
                        Text(Cal.weekdayLong[i]).font(.caption1Semibold)
                        Text(shortDate(d)).font(.label)
                    }
                    .foregroundStyle(isToday ? Color.onAccent : Color.primary)
                    .padding(.vertical, 3)
                    .padding(.horizontal, 9)
                    .background(isToday ? Color.appBlue : Color.clear)
                    .clipShape(Capsule())
                    .frame(width: colW, alignment: .leading)
                }
            }
            // The week's events under each day's name, when Events is on and the week has any.
            if model.isEnabled(.events), (0..<5).contains(where: { db.hasEvents(addDays(mon, $0)) }) {
                GridRow {
                    Color.clear.frame(width: WeekGrid.labelW, height: 1)
                    ForEach(0..<5, id: \.self) { i in
                        WeekEventList(date: addDays(mon, i))
                            .frame(width: colW, alignment: .topLeading)
                    }
                }
            }
            ForEach(Array(ps.enumerated()), id: \.element.id) { idx, p in
                GridRow {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.name).font(.caption1Semibold)
                        Text("\(fmtTime(p.start)) to \(fmtTime(p.end))").font(.system(size: 11.5, design: .rounded)).foregroundStyle(Color.ink2)
                    }
                    .frame(width: WeekGrid.labelW, alignment: .leading)
                    .padding(.top, 6)
                    ForEach(0..<5, id: \.self) { di in
                        SlotCell(date: addDays(mon, di), day: di, wk: wk, period: p, colW: colW)
                    }
                }
                if idx + 1 < ps.count, mins(p.end, ps[idx + 1].start) > 0 {
                    let label = breakLabel(from: p.end, to: ps[idx + 1].start)
                    GridRow {
                        Text("\(fmtTime(p.end)) to \(fmtTime(ps[idx + 1].start))")
                            .font(.system(size: 10.5, design: .rounded)).foregroundStyle(Color.ink3)
                            .frame(width: WeekGrid.labelW, alignment: .leading)
                        HStack(spacing: 10) {
                            Text(label).font(.small).foregroundStyle(Color.ink3)
                            Rectangle().fill(Color.rule).frame(height: 0.5)
                        }
                        .padding(.horizontal, 8)
                        .gridCellColumns(5)
                    }
                }
            }
        }
    }
}

/// A day's events in the Week grid, under the day's name: up to three, then "2 more". Click one to change it.
struct WeekEventList: View {
    @Environment(AppModel.self) private var model
    var date: String

    var body: some View {
        let list = model.db.events(on: date)
        VStack(alignment: .leading, spacing: 3) {
            ForEach(list.prefix(3)) { e in
                let tint = EventStyle.colour(e.kind)
                Button { model.sheet = .event(id: e.rowID, date: e.date) } label: {
                    HStack(spacing: 4) {
                        Image(systemName: EventStyle.symbol(e.kind))
                            .font(.tiny)
                            .foregroundStyle(tint)
                            .frame(width: 14)
                        if !e.isAllDay {
                            Text(EventStyle.compactTime(e.start)).font(.small).foregroundStyle(Color.ink2).lineLimit(1).layoutPriority(-1)
                        }
                        Text(EventStyle.title(e)).font(.label).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(tint.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: Radius.tiny, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(EventStyle.title(e) + ", " + EventStyle.time(e))
                .accessibilityLabel(EventStyle.title(e) + ", " + EventStyle.time(e))
            }
            if list.count > 3 {
                Button {
                    model.nav = .events
                } label: {
                    Text("and \(list.count - 3) more")
                        .padding(.leading, 5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .font(.label)
                .foregroundStyle(Color.ink2)
                .help("Open Events to see them all")
                .accessibilityLabel("\(list.count - 3) more events, open Events")
            }
        }
    }
}

struct SlotCell: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    var date: String
    var day: Int
    var wk: String
    var period: Period
    var colW: CGFloat
    @FocusState private var focused: Bool
    /// True while a lesson is being dragged over this slot, so the swap target is clear.
    @State private var targeted = false

    var body: some View {
        let db = model.db
        // Holidays, days off and camps show a quiet note instead of the timetable. A lesson or
        // one-off change already saved for that date still shows, so nothing is hidden.
        if let note = db.dayNote(date), db.content(date, period.period).isEmpty, !db.isMoved(date, period.period) {
            DayOffCell(date: date, day: day, period: period, colW: colW, note: note,
                       isFirst: period.period == db.periods.first?.period)
        } else {
            slot
        }
    }

    @ViewBuilder private var slot: some View {
        let db = model.db
        let pn = period.period
        let subj = db.plannedSubject(date, pn, fallbackWeek: wk)
        let moved = db.isMoved(date, pn)
        let info = db.subjectInfo(subj)
        let tone = subj.isEmpty ? Tone.unset : db.tone(forSubject: subj)
        let dim = !model.weekFilter.isEmpty && subj != model.weekFilter
        let c = db.content(date, pn)
        let ref = SlotRef(week: wk, day: day, per: pn, date: date)

        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Circle().fill(tone.barColor).frame(width: 8, height: 8)
                Text(subj.isEmpty ? "Not set" : subj)
                    .font(.labelSemibold)
                    .foregroundStyle(tone.inkColor)
                    .lineLimit(1)
                if moved { Circle().fill(Color.appAmber).frame(width: 5, height: 5).help("Changed for this date") }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
            .onTapGesture { model.sheet = .change(date: date, per: pn) }
            .draggable(ref)
            .help("Click to change, drag onto another slot to swap")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(subj.isEmpty ? "Not set" : subj), \(Cal.weekdayLong[day]), period \(pn)")
            .accessibilityValue(moved ? "Changed for this date" : "")
            .accessibilityHint("Drag onto another lesson to swap")
            .accessibilityAddTraits(.isButton)

            if info.isRelease {
                Text("Release").font(.footnote).foregroundStyle(tone.inkColor.opacity(0.75))
                Spacer(minLength: 0)
            } else {
                TextField("Summary", text: Binding(
                    get: { db.content(date, pn).summary },
                    set: { db.setSummary(date, pn, subj, $0) }
                ), axis: .vertical)
                    .focused($focused)
                    // Return opens the full plan. Shift+Return still starts a new line.
                    .onKeyPress(.return, phases: .down) { press in
                        guard !press.modifiers.contains(.shift), !subj.isEmpty, !info.isRelease else { return .ignored }
                        model.sheet = .plan(date: date, per: pn, edit: !c.hasPlan)
                        return .handled
                    }
                    .lineLimit(2...6)
                    .textFieldStyle(.plain)
                    .font(.label)
                    .padding(.vertical, 5)
                    .padding(.horizontal, 7)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .background(Color.veil.opacity(focused ? 1 : (c.summary.isEmpty ? 0.4 : 0.8)))
                    .clipShape(RoundedRectangle(cornerRadius: Radius.block, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: Radius.block, style: .continuous)
                        .stroke(focused ? tone.barColor : Color.clear, lineWidth: 1.5))
                    .disabled(subj.isEmpty)
                if !subj.isEmpty {
                    HStack {
                        Spacer()
                        if let link = firstLink(in: c.summary) {
                            Button { NSWorkspace.shared.open(link) } label: {
                                Image(systemName: "link").font(.smallSemibold)
                                    .frame(minWidth: 28, minHeight: 28)
                                    .contentShape(Rectangle())
                                    .padding(-5)
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(tone.inkColor)
                            .help("Open \(link.host ?? "link")")
                            .accessibilityLabel("Open link")
                        }
                        Button {
                            model.sheet = .plan(date: date, per: pn, edit: !c.hasPlan)
                        } label: {
                            HStack(spacing: 4) {
                                // A full plan is a filled dot. A summary on its own is a hollow one.
                                if c.hasPlan {
                                    Circle().fill(tone.barColor).frame(width: 6, height: 6)
                                } else if !c.summary.isEmpty {
                                    Circle().stroke(tone.barColor, lineWidth: 1.2).frame(width: 6, height: 6)
                                }
                                Text("Plan").font(.system(size: 11, weight: c.hasPlan ? .semibold : .medium))
                            }
                            .padding(.vertical, 3)
                            .padding(.horizontal, 8)
                            .background(Color.veil.opacity(c.hasPlan ? 1 : 0.62))
                            .clipShape(RoundedRectangle(cornerRadius: Radius.block, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: Radius.block, style: .continuous).stroke(Color.hairline, lineWidth: 0.5))
                            .frame(minWidth: 28, minHeight: 28)
                            .contentShape(Rectangle())
                            .padding(-5)
                        }
                        .buttonStyle(.plain)
                        .accessibilityValue(c.hasPlan ? "Has a plan" : "No plan")
                    }
                }
            }
        }
        .padding(8)
        .frame(width: colW, alignment: .topLeading)
        .frame(minHeight: 92, maxHeight: .infinity, alignment: .topLeading)
        .background(tintedBlock(tone, release: info.isRelease))
        .overlay((date == todayISO() ? Color.appBlue.opacity(0.07) : Color.clear).allowsHitTesting(false))
        .clipShape(RoundedRectangle(cornerRadius: Radius.inset, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.inset, style: .continuous)
            .stroke(Color.appBlue, lineWidth: targeted ? 3 : 0))
        .scaleEffect(targeted ? 1.02 : 1)
        .animation(.easeOut(duration: 0.12), value: targeted)
        .opacity(dim ? 0.4 : 1)
        .contextMenu {
            Button(c.hasPlan ? "Open Plan" : "Plan Lesson…") { model.sheet = .plan(date: date, per: pn, edit: !c.hasPlan) }
                .disabled(subj.isEmpty || info.isRelease)
            Button("Change Subject…") { model.sheet = .change(date: date, per: pn) }
            Button("Move or Push Lessons…") { model.sheet = .move(date: date, per: pn) }
                .disabled(subj.isEmpty)
            Divider()
            Button("Show on Class Screen") { openWindow(id: "classscreen", value: ClassTarget(date: date, per: pn, board: false)) }
                .disabled(subj.isEmpty || info.isRelease)
        }
        .dropDestination(for: SlotRef.self) { items, _ in
            guard let a = items.first, a != ref else { return false }
            model.sheet = .swap(a: a, b: ref)
            return true
        } isTargeted: { targeted = $0 }
    }
}

/// A Week grid slot on a day with no timetable: the holidays, a day off, or a camp or carnival.
/// The first period names the day. Change Subject still puts a lesson on it for that date.
struct DayOffCell: View {
    @Environment(AppModel.self) private var model
    var date: String
    var day: Int
    var period: Period
    var colW: CGFloat
    var note: String
    var isFirst: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.fill
            if isFirst {
                Text(note)
                    .font(.labelSemibold)
                    .foregroundStyle(Color.ink2)
                    .lineLimit(3)
                    .padding(8)
            }
        }
        .frame(width: colW, alignment: .topLeading)
        .frame(minHeight: 92, maxHeight: .infinity, alignment: .topLeading)
        .overlay((date == todayISO() ? Color.appBlue.opacity(0.07) : Color.clear).allowsHitTesting(false))
        .clipShape(RoundedRectangle(cornerRadius: Radius.inset, style: .continuous))
        .contextMenu {
            Button("Change Subject…") { model.sheet = .change(date: date, per: period.period) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(note), \(Cal.weekdayLong[day]), period \(period.period)")
    }
}
