import SwiftUI
import AppKit

// MARK: - Students: list on the left, detail on the right

struct StudentsView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var narrow = false

    /// The roster, narrowed by the search field. Matches any part of the full name or the house.
    private var roster: [Student] {
        let all = model.db.roster
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return all }
        return all.filter { $0.fullName.localizedCaseInsensitiveContains(q) || $0.house.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        GeometryReader { geo in
            if model.db.roster.isEmpty {
                noStudents
            } else if geo.size.width < 660 {
                compact
            } else {
                wide
            }
        }
        .onGeometryChange(for: Bool.self) { $0.size.width < 660 } action: { narrow = $0 }
        .navigationTitle("Students")
        .navigationSubtitle(studentCount)
        .toolbar {
            // The empty screen and the narrow layout have their own Add student button.
            if !model.db.roster.isEmpty && !narrow {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Add student…") { model.sheet = .newStudent }
                        Button("Add class list…") { model.sheet = .classList }
                    } label: {
                        Label("Add student", systemImage: "plus")
                    } primaryAction: {
                        model.sheet = .newStudent
                    }
                    .help("Add a student. Click the arrow to paste a class list.")
                    .accessibilityHint("Menu with Add class list")
                    .disabled(model.detailsHidden)
                }
            }
        }
        .modifier(StudentSearch(query: $query, active: !model.db.roster.isEmpty && !narrow))
        .onChange(of: query) { _, _ in
            // Keep the detail pane on someone who is in the filtered list.
            if let sel = model.selectedStudent, !roster.contains(where: { $0.id == sel }), let first = roster.first {
                model.selectedStudent = first.id
            }
        }
        .onAppear {
            let db = model.db
            if model.selectedStudent == nil || db.student(model.selectedStudent ?? "") == nil {
                model.selectedStudent = db.roster.first?.id
            }
        }
    }

    private var studentCount: String {
        let n = model.db.roster.count
        return n == 0 ? "" : "\(n) student\(n == 1 ? "" : "s")"
    }

    private var noStudents: some View {
        VStack(spacing: 14) {
            EmptyNote(title: "No students yet", message: "Paste your class list or add students one at a time. Then you can log notes, mark work and build report packs.",
                      actionTitle: "Add class list") { model.sheet = .classList }
            Button("Add one student") { model.sheet = .newStudent }
                .buttonStyle(.link)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var wide: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(roster) { s in
                            StudentListRow(student: s, selected: model.selectedStudent == s.id)
                                .onTapGesture { model.selectedStudent = s.id }
                                .accessibilityElement(children: .combine)
                                .accessibilityAddTraits(model.selectedStudent == s.id ? [.isButton, .isSelected] : .isButton)
                                .contextMenu {
                                    Button("Log Note…") { model.sheet = .quick(ids: [s.id]) }
                                    Button("SSG or Report Pack…") { model.sheet = .pack(studentID: s.id) }
                                    Button("Copy Notes as Text") { model.copyText(model.db.timelineText(s.id)) }
                                    Divider()
                                    Button("Record Interview…") { model.sheet = .interview(sid: s.id) }
                                }
                        }
                        if roster.isEmpty {
                            Text("No match for \u{201C}\(query)\u{201D}")
                                .font(.body1).foregroundStyle(Color.ink2)
                                .padding(.top, 20)
                        }
                    }
                    .padding(8)
                }
            }
            .frame(width: 236)
            .background(Color.fillFaint)
            Divider()
            detail
        }
    }

    /// Narrow windows (split screen): a menu of names above the detail instead of the list.
    private var compact: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Picker("", selection: Binding(get: { model.selectedStudent ?? "" },
                                              set: { model.selectedStudent = $0 })) {
                    ForEach(model.db.roster) { s in Text(s.fullName).tag(s.id) }
                }
                .labelsHidden()
                Spacer(minLength: 0)
                Menu {
                    Button("Add student…") { model.sheet = .newStudent }
                    Button("Add class list…") { model.sheet = .classList }
                } label: {
                    Image(systemName: "plus")
                } primaryAction: {
                    model.sheet = .newStudent
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Add a student. Click the arrow to paste a class list.")
                .accessibilityLabel("Add student")
                .accessibilityHint("Menu with Add class list")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            Divider()
            detail
        }
    }

    @ViewBuilder
    private var detail: some View {
        let db = model.db
        Group {
            if let sid = model.selectedStudent, db.student(sid) != nil {
                StudentDetail(sid: sid).id(sid)
            } else {
                VStack {
                    EmptyNote(title: "No student selected", message: "Choose a name on the left.")
                        .padding(40)
                    Spacer()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The toolbar search field, shown only when the list it filters is on screen.
private struct StudentSearch: ViewModifier {
    @Binding var query: String
    var active: Bool

    func body(content: Content) -> some View {
        if active {
            content.searchable(text: $query, placement: .toolbar, prompt: "Search students")
        } else {
            content
        }
    }
}

struct StudentListRow: View {
    var student: Student
    var selected: Bool

    var body: some View {
        HStack(spacing: 10) {
            Avatar(student: student, size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(student.fullName).font(.system(size: 13.5, weight: .medium)).lineLimit(1)
                if !student.roles.isEmpty {
                    Text(student.roles).font(.small).foregroundStyle(Color.ink2).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 8)
        .background(selected ? Color.appBlue.opacity(0.14) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
        .contentShape(Rectangle())
    }
}

enum StudentTab: String, CaseIterable, Identifiable {
    case summary = "Summary"
    case notes = "Notes"
    case assess = "Assessment"
    case plan = "ILP and NCCD"
    case interviews = "Interviews"
    case work = "Work"
    case report = "Report"
    case details = "Details"
    var id: String { rawValue }

    /// The icon and colour that mark this tab. The selected tab glows in its own colour.
    var icon: String {
        switch self {
        case .summary: return "person.text.rectangle"
        case .notes: return "pencil"
        case .interviews: return "mic"
        case .assess: return "checkmark.seal"
        case .plan: return "doc.text"
        case .work: return "photo.on.rectangle"
        case .report: return "doc.richtext"
        case .details: return "info.circle"
        }
    }

    var colour: Color {
        switch self {
        case .summary, .notes, .report, .interviews: return .appBlue
        case .assess, .work: return .appGreen
        case .plan: return .weekB
        case .details: return .ink2
        }
    }

    /// The tables whose entries for this student are counted on the tab.
    var countedTables: [TableName] {
        switch self {
        case .notes: return [.lessonnotes, .wellbeing, .behaviour]
        case .assess: return [.assessments]
        case .plan: return [.plannotes]
        case .interviews: return [.interviews]
        case .work: return [.work]
        case .summary, .report, .details: return []
        }
    }
}

struct StudentDetail: View {
    @Environment(AppModel.self) private var model
    var sid: String
    @State private var tab: StudentTab = .summary

    var body: some View {
        let db = model.db
        if let s = db.student(sid) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header(s)
                    FlowLayout(spacing: 6) {
                        ForEach(StudentTab.allCases) { t in
                            let on = tab == t
                            Button { tab = t } label: {
                                Label {
                                    let n = db.entryCount(t.countedTables, student: sid)
                                    Text(n > 0 ? "\(t.rawValue) \(n)" : t.rawValue)
                                } icon: {
                                    // Selected tabs use their own colour and a filled icon, so the selection
                                    // does not rely on colour alone.
                                    Image(systemName: t.icon)
                                        .symbolVariant(on ? .fill : .none)
                                        .foregroundStyle(on ? t.colour : Color.ink2)
                                }
                                .font(.body1Medium)
                                .foregroundStyle(Color.primary)
                                .padding(.vertical, 5)
                                .padding(.horizontal, 12)
                                .background(on ? Color.cardBG : Color.fill)
                                .clipShape(Capsule())
                                .overlay(Capsule().stroke(on ? t.colour : Color.clear, lineWidth: 1.5))
                                .shadow(color: on ? t.colour.opacity(0.35) : .clear, radius: 4)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(t.countedTables.isEmpty ? t.rawValue : "\(t.rawValue), \(db.entryCount(t.countedTables, student: sid)) entries")
                            .accessibilityAddTraits(on ? .isSelected : [])
                            .animation(.easeInOut(duration: 0.15), value: on)
                        }
                    }
                    switch tab {
                    case .summary: SummaryTab(sid: sid)
                    case .notes: NotesTab(sid: sid)
                    case .interviews: InterviewsTab(sid: sid)
                    case .assess: AssessTab(sid: sid)
                    case .plan: PlanNotesTab(sid: sid)
                    case .work: StudentWorkTab(sid: sid)
                    case .report: ReportTab(sid: sid)
                    case .details: DetailsTab(sid: sid)
                    }
                }
                .padding(24)
            }
        }
    }

    @ViewBuilder
    private func header(_ s: Student) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 16) {
                Avatar(student: s, size: 76, enlargeable: true)
                headerText(s)
                Spacer(minLength: 0)
                headerButtons.layoutPriority(1)
            }
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 14) {
                    Avatar(student: s, size: 64, enlargeable: true)
                    headerText(s)
                }
                headerButtons
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()

        let flags: [(String, String)] = [("Adjustments", s.adjustments), ("NCCD", s.nccd), ("Medical", s.medical)]
            .filter { !$0.1.isEmpty }
        if !flags.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(flags, id: \.0) { f in
                    HStack(alignment: .top, spacing: 8) {
                        Text(f.0).font(.labelSemibold).foregroundStyle(Color.ink2).frame(width: 90, alignment: .leading)
                        Text(f.1).font(.body1).textSelection(.enabled)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }

    private func headerText(_ s: Student) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(s.fullName).font(.system(size: 26, weight: .bold)).tracking(-0.4).lineLimit(2)
            FlowLayout(spacing: 6) {
                if !s.house.isEmpty {
                    TagLabel(text: s.house,
                             fg: model.db.tone(forHex: Lists.houseColours[s.house] ?? "#8E8E93").inkColor,
                             bg: model.db.tone(forHex: Lists.houseColours[s.house] ?? "#8E8E93").tintColor)
                }
                if !s.roles.isEmpty { TagLabel(text: s.roles) }
                if !s.birthdate.isEmpty {
                    Text("Born \(dLong(s.birthdate))").font(.caption1).foregroundStyle(Color.ink2)
                }
            }
            if !s.parents.isEmpty {
                Text("Parents: \(s.parents)").font(.caption1).foregroundStyle(Color.ink2)
            }
        }
    }

    private var headerButtons: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button("SSG or report pack") { model.sheet = .pack(studentID: sid) }
                .buttonStyle(.borderedProminent)
            HStack {
                Button { model.sheet = .interview(sid: sid) } label: { Label("Record interview…", systemImage: "mic") }
                Button("Change photo") { pickPhoto() }
                Button("Copy as text") { model.copyText(model.db.timelineText(sid)) }
            }
        }
        .fixedSize()
    }

    private func pickPhoto() {
        let p = NSOpenPanel()
        p.title = "Choose a photo"
        p.allowedContentTypes = [.image]
        p.allowsMultipleSelection = false
        if p.runModal() == .OK, let u = p.url {
            model.savePhoto(for: sid, from: u)
        }
    }
}

// MARK: - Shared pieces

struct EntryCard: View {
    @Environment(AppModel.self) private var model
    var date: String
    var title: String
    var badge: String = ""
    var sub: String = ""
    var text: String
    var tint: Color = .appBlue
    var onDelete: (() -> Void)? = nil
    @State private var armed = false
    @State private var confirming = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(tint).frame(width: 4)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(title).font(.body1Semibold)
                    if !badge.isEmpty { TagLabel(text: badge, fg: tint, bg: tint.opacity(0.14)) }
                    Spacer(minLength: 0)
                    Text(dLong(date)).font(.footnote).foregroundStyle(Color.ink2)
                }
                if !text.isEmpty { Text(text).font(.body1).textSelection(.enabled) }
                if !sub.isEmpty { Text(sub).font(.footnote).foregroundStyle(Color.ink2) }
            }
            if let del = onDelete {
                Button {
                    if armed { del() } else { armed = true }
                } label: {
                    Image(systemName: armed ? "trash.fill" : "trash")
                        .foregroundStyle(armed ? Color.appRed : Color.ink3)
                }
                .buttonStyle(.plain)
                .help(armed ? "Click again to delete" : "Delete")
                .accessibilityLabel(armed ? "Click again to delete" : "Delete")
            }
        }
        .padding(10)
        .background(Color.cardBG)
        .clipShape(RoundedRectangle(cornerRadius: Radius.inset, style: .continuous))
        .hairlineEdge(Radius.inset)
        .contextMenu {
            Button("Copy") {
                let lines = [title + (badge.isEmpty ? "" : " [" + badge + "]"), dLong(date), text, sub].filter { !$0.isEmpty }
                model.copyText(lines.joined(separator: "\n"), toast: "Copied")
            }
            if onDelete != nil {
                Divider()
                Button("Delete…", role: .destructive) { confirming = true }
            }
        }
        .confirmationDialog("Delete this entry?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { onDelete?() }
        } message: {
            Text("Straight after, you can undo it from the message or the Edit menu.")
        }
    }
}

func timelineTint(_ kind: String) -> Color {
    switch kind {
    case "assess": return .appBlue
    case "plan": return .weekB
    case "well": return .appGreen
    case "beh": return .appAmber
    default: return .ink2
    }
}

struct AddBox<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.body1Semibold)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

struct DateField: View {
    var label: String = "Date"
    @Binding var iso: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            FieldLabel(text: label)
            DatePicker("", selection: isoBinding({ iso }, { iso = $0 }), displayedComponents: .date)
                .labelsHidden()
                .datePickerStyle(.field)
        }
    }
}

/// The day a note is for, with one click for the last school day. `day` is nil for today, so a form left
/// open overnight does not keep the old date.
struct NoteDateRow: View {
    @Environment(AppModel.self) private var model
    @Binding var day: String?

    var body: some View {
        let today = model.today
        let before = lastWeekday(before: today)
        let end = isoBinding({ today }, { _ in }).wrappedValue
        HStack(spacing: 8) {
            FieldLabel(text: "Date")
            DatePicker("Date", selection: isoBinding({ day ?? today }, { day = $0 >= today ? nil : $0 }), in: ...end, displayedComponents: .date)
                .labelsHidden()
                .datePickerStyle(.field)
            Button(before == addDays(today, -1) ? "Yesterday" : Cal.weekdayLong[dayIdx(before)]) { day = before }
                .disabled(day == before)
                .help("Date this \(longDate(before))")
                .accessibilityLabel("Date this \(longDate(before))")
            if day != nil { Button("Today") { day = nil } }
            Spacer(minLength: 0)
        }
        .controlSize(.small)
    }

    private func lastWeekday(before d: String) -> String {
        var x = addDays(d, -1)
        while dayIdx(x) > 4 { x = addDays(x, -1) }
        return x
    }
}

// MARK: - Summary

struct SummaryTab: View {
    @Environment(AppModel.self) private var model
    var sid: String

    var body: some View {
        SummaryOverview(sid: sid)
        let items = model.db.timeline(sid)
        if items.isEmpty {
            EmptyNote(title: "Nothing recorded yet", message: "Notes, assessments, wellbeing and behaviour entries appear here, newest first.")
        } else {
            VStack(spacing: 8) {
                ForEach(items) { i in
                    EntryCard(date: i.date, title: i.head, badge: i.badge, sub: i.sub, text: i.body, tint: timelineTint(i.kind))
                }
            }
        }
    }
}

/// The top of the Summary tab: how much has been written this term, how long since the last note, and the
/// latest result in each subject. Counted and picked in code.
private struct SummaryOverview: View {
    @Environment(AppModel.self) private var model
    var sid: String

    var body: some View {
        let db = model.db
        let today = todayISO()
        let noteDates: [String] = [TableName.lessonnotes, .wellbeing, .behaviour].flatMap { t in
            db.rows(t).filter { $0.s("student_id") == sid }.map { $0.s("date") }
        }
        let term = db.termOf(today)
        let inTerm = term.map { t in noteDates.filter { $0 >= t.start && $0 <= t.end }.count }
        let results = db.latestResults(student: sid)
        VStack(alignment: .leading, spacing: 12) {
            FlowLayout(spacing: 28) {
                stat(inTerm.map { String($0) } ?? String(noteDates.count),
                     inTerm == nil ? "notes in all" : "notes this term")
                stat(lastNote(noteDates, today), "last note")
                stat(String(results.count), results.count == 1 ? "subject with a result" : "subjects with a result")
            }
            if !results.isEmpty {
                Divider()
                Text("Latest result in each subject").font(.labelSemibold).foregroundStyle(Color.ink2)
                ForEach(results, id: \Row.["subject"]) { r in
                    HStack(spacing: 10) {
                        SubjectChip(name: r.s("subject"))
                        Text(r.s("task")).font(.body1).lineLimit(1)
                        Spacer(minLength: 0)
                        if !r.s("result").isEmpty { TagLabel(text: r.s("result")) }
                        Text(shortDate(r.s("date"))).font(.label).foregroundStyle(Color.ink2)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 22, weight: .bold, design: .rounded))
            Text(label).font(.label).foregroundStyle(Color.ink2)
        }
        .accessibilityElement(children: .combine)
    }

    private func lastNote(_ dates: [String], _ today: String) -> String {
        guard let d = dates.max() else { return "None yet" }
        let n = daysBetween(d, today)
        if n <= 0 { return "Today" }
        return n == 1 ? "Yesterday" : "\(n) days ago"
    }
}

// MARK: - Log lists

/// One student's entries from a log table, newest first, with an empty message when there are none.
/// It sits apart from each tab's form, so typing in a form does not sort the whole table again.
struct LogEntries<Card: View>: View {
    @Environment(AppModel.self) private var model
    var table: TableName
    var sid: String
    var emptyTitle: String
    var emptyMessage: String
    @ViewBuilder var card: (Row) -> Card

    var body: some View {
        let rows = model.db.logRows(table, student: sid)
        ForEach(rows, id: \Row.["id"]) { x in card(x) }
        if rows.isEmpty { EmptyNote(title: emptyTitle, message: emptyMessage) }
    }
}

// MARK: - Notes (lesson, wellbeing and behaviour together)

private struct LessonNoteForm: View {
    @Environment(AppModel.self) private var model
    var sid: String
    @State private var subject = ""
    @State private var note = ""
    @State private var day: String? = nil

    var body: some View {
        let db = model.db
        AddBox(title: "Add a lesson note") {
            NoteDateRow(day: $day)
            Picker("Subject", selection: $subject) {
                Text("No subject").tag("")
                ForEach(db.subjectNames, id: \.self) { Text($0).tag($0) }
            }
            .fixedSize()
            NoteBox(label: "Note", text: $note, lines: 2, scannable: true, proofreads: true)
            NoteSuggestBar(note: note, kind: nil, subject: subject) { s in
                if !s.subject.isEmpty { subject = s.subject }
            }
            Button("Add note") {
                let t = note.trimmed
                guard !t.isEmpty else { return }
                db.addLessonNote(students: [sid], date: day ?? todayISO(), subject: subject, note: t)
                note = ""
                day = nil
            }
            .disabled(note.trimmed.isEmpty)
        }
    }
}

// MARK: - Assessment

struct AssessTab: View {
    @Environment(AppModel.self) private var model
    var sid: String

    var body: some View {
        GrowthChart(sid: sid)
        AssessForm(sid: sid)
        LogEntries(table: .assessments, sid: sid, emptyTitle: "No assessments",
                   emptyMessage: "Add a task and a result above.") { x in
            EntryCard(date: x.s("date"),
                      title: (x.s("subject").isEmpty ? "" : x.s("subject") + ": ") + x.s("task"),
                      badge: x.s("result"), text: x.s("comment"), tint: timelineTint("assess")) {
                model.db.deleteRow(.assessments, id: x.s("id"))
            }
        }
    }
}

private struct AssessForm: View {
    @Environment(AppModel.self) private var model
    var sid: String
    @State private var date = todayISO()
    @State private var subject = ""
    @State private var task = ""
    @State private var result = ""
    @State private var comment = ""
    @AppStorage("resultMode") private var mode = ResultMode.score

    var body: some View {
        let db = model.db
        AddBox(title: "Add an assessment") {
            HStack(alignment: .bottom, spacing: 12) {
                DateField(iso: $date)
                VStack(alignment: .leading, spacing: 4) {
                    FieldLabel(text: "Subject")
                    Picker("", selection: $subject) {
                        Text("No subject").tag("")
                        ForEach(db.subjectNames, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                    .frame(width: 180, alignment: .leading)
                }
            }
            LineField(label: "Task", text: $task)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 10) {
                    FieldLabel(text: "Result", hint: mode == .score ? "for example 18/20" : "")
                    Spacer()
                    ResultModePicker(mode: $mode)
                }
                if mode == .level {
                    LevelPicker(value: $result, emptyLabel: "Choose a level")
                        .frame(maxWidth: 240, alignment: .leading)
                } else {
                    TextField("", text: $result).textFieldStyle(.roundedBorder)
                }
            }
            NoteBox(label: "Comment", text: $comment, lines: 2, proofreads: true)
            Button("Add assessment") {
                db.addAssessment(student: sid, date: date, subject: subject, task: task, result: result, comment: comment)
                task = ""; result = ""; comment = ""
            }
            .disabled(task.trimmingCharacters(in: .whitespaces).isEmpty && result.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }
}

// MARK: - ILP and NCCD

struct PlanNotesTab: View {
    @Environment(AppModel.self) private var model
    var sid: String

    var body: some View {
        PlanNoteForm(sid: sid)
        LogEntries(table: .plannotes, sid: sid, emptyTitle: "No plan notes",
                   emptyMessage: "ILP goals, SSG meetings and NCCD evidence go here.") { x in
            EntryCard(date: x.s("date"), title: x.s("type").isEmpty ? "Plan note" : x.s("type"),
                      text: x.s("note"), tint: timelineTint("plan")) {
                model.db.deleteRow(.plannotes, id: x.s("id"))
            }
        }
    }
}

private struct PlanNoteForm: View {
    @Environment(AppModel.self) private var model
    var sid: String
    @State private var date = todayISO()
    @State private var type = Lists.planNoteTypes[0]
    @State private var note = ""

    var body: some View {
        let db = model.db
        AddBox(title: "Add a plan note") {
            HStack(alignment: .bottom, spacing: 12) {
                DateField(iso: $date)
                VStack(alignment: .leading, spacing: 4) {
                    FieldLabel(text: "Type")
                    Picker("", selection: $type) {
                        ForEach(Lists.planNoteTypes, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                    .frame(width: 190, alignment: .leading)
                }
            }
            NoteBox(label: "Note", text: $note, lines: 3)
            Button("Add note") {
                db.addPlanNote(student: sid, date: date, type: type, note: note.trimmed)
                note = ""
            }
            .disabled(note.trimmed.isEmpty)
        }
    }
}

// MARK: - Wellbeing

private struct WellbeingForm: View {
    @Environment(AppModel.self) private var model
    var sid: String
    @State private var date = todayISO()
    @State private var lost = ""
    @State private var minutes = ""
    @State private var note = ""

    var body: some View {
        let db = model.db
        AddBox(title: "Add a wellbeing entry") {
            HStack(alignment: .bottom, spacing: 12) {
                DateField(iso: $date)
                VStack(alignment: .leading, spacing: 4) {
                    FieldLabel(text: "Period lost")
                    Picker("", selection: $lost) {
                        Text("None").tag("")
                        ForEach(db.periods) { p in Text(p.name).tag(String(p.period)) }
                    }
                    .labelsHidden()
                    .frame(width: 170, alignment: .leading)
                }
                VStack(alignment: .leading, spacing: 4) {
                    FieldLabel(text: "Minutes")
                    TextField("", text: $minutes).textFieldStyle(.roundedBorder).frame(width: 70)
                }
            }
            NoteBox(label: "Note", text: $note, lines: 3, scannable: true)
            Button("Add entry") {
                db.addWellbeing(students: [sid], date: date, periodLost: lost, minutes: Int(minutes) ?? 0,
                                note: note.trimmed)
                note = ""; minutes = ""; lost = ""
            }
            .disabled(note.trimmed.isEmpty)
        }
    }
}

// MARK: - Behaviour

private struct BehaviourForm: View {
    @Environment(AppModel.self) private var model
    var sid: String
    @State private var date = todayISO()
    @State private var note = ""

    var body: some View {
        let db = model.db
        AddBox(title: "Add a behaviour entry") {
            DateField(iso: $date)
            NoteBox(label: "What happened", text: $note, lines: 3, scannable: true)
            Button("Add entry") {
                db.addBehaviour(students: [sid], date: date, note: note.trimmed)
                note = ""
            }
            .disabled(note.trimmed.isEmpty)
        }
    }
}

/// The three kinds of entry that sit in the Notes tab. Each keeps its own file.
private enum NoteKind: String, CaseIterable, Identifiable {
    case lesson = "Lesson"
    case wellbeing = "Wellbeing"
    case behaviour = "Behaviour"
    var id: String { rawValue }

    var table: TableName {
        switch self {
        case .lesson: return .lessonnotes
        case .wellbeing: return .wellbeing
        case .behaviour: return .behaviour
        }
    }

    /// The label on the add picker.
    var addLabel: String { self == .lesson ? "Lesson note" : "\(rawValue) entry" }
}

private struct NoteItem: Identifiable {
    var kind: NoteKind
    var row: Row
    var id: String { kind.rawValue + "-" + row.s("id") }
}

struct NotesTab: View {
    @Environment(AppModel.self) private var model
    var sid: String
    @State private var adding: NoteKind = .lesson
    /// Nil shows every kind.
    @State private var showing: NoteKind? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            FieldLabel(text: "Add")
            Picker("Add", selection: $adding) {
                ForEach(NoteKind.allCases) { Text($0.addLabel).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 420, alignment: .leading)
            .accessibilityLabel("Kind of entry to add")
        }
        switch adding {
        case .lesson: LessonNoteForm(sid: sid)
        case .wellbeing: WellbeingForm(sid: sid)
        case .behaviour: BehaviourForm(sid: sid)
        }
        VStack(alignment: .leading, spacing: 4) {
            FieldLabel(text: "Show")
            Picker("Show", selection: $showing) {
                Text("All").tag(NoteKind?.none)
                ForEach(NoteKind.allCases) { Text($0.rawValue).tag(NoteKind?.some($0)) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 420, alignment: .leading)
            .accessibilityLabel("Show which entries")
        }
        let list = items(model.db)
        ForEach(list) { i in card(i) }
        if list.isEmpty {
            EmptyNote(title: "Nothing here yet",
                      message: "Lesson notes, wellbeing entries and behaviour entries for this student appear here, newest first.")
        }
    }

    private func items(_ db: Database) -> [NoteItem] {
        let kinds = showing.map { [$0] } ?? NoteKind.allCases
        var out: [NoteItem] = []
        for k in kinds { for x in db.logRows(k.table, student: sid) { out.append(NoteItem(kind: k, row: x)) } }
        return out.sorted { ($0.row.s("date") + $0.row.s("time")) > ($1.row.s("date") + $1.row.s("time")) }
    }

    @ViewBuilder
    private func card(_ i: NoteItem) -> some View {
        let x = i.row
        switch i.kind {
        case .lesson:
            EntryCard(date: x.s("date"), title: (x.s("subject").isEmpty ? "Lesson" : x.s("subject")) + " note",
                      sub: fmtTime(x.s("time")), text: x.s("note"), tint: timelineTint("les")) {
                model.db.deleteRow(.lessonnotes, id: x.s("id"))
            }
        case .wellbeing:
            EntryCard(date: x.s("date"), title: "Wellbeing", sub: model.db.wellbeingDetail(x), text: x.s("note"),
                      tint: timelineTint("well")) {
                model.db.deleteRow(.wellbeing, id: x.s("id"))
            }
        case .behaviour:
            EntryCard(date: x.s("date"), title: "Behaviour", text: x.s("note"), tint: timelineTint("beh")) {
                model.db.deleteRow(.behaviour, id: x.s("id"))
            }
        }
    }
}

// MARK: - Report

struct ReportTab: View {
    @Environment(AppModel.self) private var model
    var sid: String
    @State private var sem = ""

    var body: some View {
        let db = model.db
        let current = sem.isEmpty ? db.reportSem() : sem
        let sems = semOptions(current)
        HStack {
            Text("Semester").font(.body1Semibold)
            Picker("", selection: Binding(get: { current }, set: { sem = $0 })) {
                ForEach(sems, id: \.self) { Text($0).tag($0) }
            }
            .labelsHidden()
            .frame(width: 120, alignment: .leading)
            Spacer()
        }
        VStack(alignment: .leading, spacing: 0) {
            ForEach(db.reportSubjects, id: \.self) { subj in
                FlowLayout(spacing: 12) {
                    SubjectChip(name: subj).frame(width: 150, alignment: .leading)
                    Picker("", selection: Binding(
                        get: { db.judgement(sid, sem: current, subject: subj).achievement },
                        set: { db.setJudgement(sid, sem: current, subject: subj, field: "achievement", value: $0) })) {
                        Text("Achievement").tag("")
                        ForEach(Lists.achievement, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                    .frame(width: 170, alignment: .leading)
                    Picker("", selection: Binding(
                        get: { db.judgement(sid, sem: current, subject: subj).engagement },
                        set: { db.setJudgement(sid, sem: current, subject: subj, field: "engagement", value: $0) })) {
                        Text("Engagement").tag("")
                        ForEach(Lists.engagement, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                    .frame(width: 170, alignment: .leading)
                    if db.judgement(sid, sem: current, subject: subj).achievement == "Modified" && db.student(sid)?.hasILP != true {
                        Label("Modified is for students with an ILP. Tick Has an ILP in Details, or choose another level.", systemImage: "exclamationmark.triangle")
                            .font(.label).foregroundStyle(Color.ink2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                Divider()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(Color.cardBG)
        .clipShape(RoundedRectangle(cornerRadius: Radius.panel, style: .continuous))
        .hairlineEdge(Radius.panel)

        if Intelligence.can(.drafts, db) {
            NoteBox(label: "Notes for drafting", hint: "only used for drafts, such as the unit project, a goal or a specialist's comment",
                    text: Binding(get: { db.reportText(sid, sem: current, "context") }, set: { db.setReportText(sid, sem: current, "context", $0) }),
                    lines: 2, placeholder: "Built a bridge model for the unit. Goal: asking for help sooner.")
                .id(sid + current + "context")
        }

        let general = db.generalComment(sid, sem: current)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                FieldLabel(text: "General comment")
                Spacer()
                Text("\(wordCount(general)) words").font(.footnote)
                    .foregroundStyle(wordCount(general) > 150 ? Color.appRed : Color.ink2)
                    .help("The general comment should be 100 to 150 words")
            }
            ReportTextBox(label: "General comment",
                          text: Binding(get: { db.generalComment(sid, sem: current) },
                                        set: { db.setGeneralComment(sid, sem: current, text: $0) }),
                          lines: 10)
                .id(sid + current)
            CommentDraftArea(sid: sid, sem: current)
        }
        ForEach([ReportComment.english, .maths]) { kind in
            DotPointCommentBox(sid: sid, sem: current, kind: kind)
        }
    }

    private func semOptions(_ current: String) -> [String] {
        let y = yearOf(todayISO())
        var out: [String] = []
        for yr in [y - 1, y, y + 1] {
            out.append("\(yr)-S1")
            out.append("\(yr)-S2")
        }
        if !out.contains(current) { out.append(current) }
        return out
    }
}

// MARK: - Details

struct DetailsTab: View {
    @Environment(AppModel.self) private var model
    var sid: String
    @State private var armDelete = false

    private func bind(_ kp: WritableKeyPath<Student, String>) -> Binding<String> {
        Binding(
            get: { model.db.student(sid)?[keyPath: kp] ?? "" },
            set: { v in
                if var s = model.db.student(sid) {
                    s[keyPath: kp] = v
                    model.db.updateStudent(s)
                }
            }
        )
    }

    var body: some View {
        let s = model.db.student(sid)
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                LineField(label: "First name", hint: "formal", text: bind(\.first))
                LineField(label: "Surname", text: bind(\.surname))
            }
            LineField(label: "Preferred name", hint: "if different, such as Shirley for Qixuan. Reports write Qixuan (Shirley) once, then Shirley", text: bind(\.preferred))
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    FieldLabel(text: "Birth date")
                    if (s?.birthdate ?? "").isEmpty {
                        Button("Set birth date") { setBirth(todayISO()) }
                    } else {
                        HStack {
                            DatePicker("", selection: isoBinding({ model.db.student(sid)?.birthdate ?? todayISO() }, { setBirth($0) }),
                                       displayedComponents: .date)
                                .labelsHidden()
                                .datePickerStyle(.field)
                            Button("Clear") { setBirth("") }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    FieldLabel(text: "House")
                    Picker("", selection: bind(\.house)) {
                        Text("None").tag("")
                        ForEach(Lists.houseColours.keys.sorted(), id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                    .frame(width: 150, alignment: .leading)
                }
            }
            LineField(label: "Parents", hint: "names only", text: bind(\.parents))
            LineField(label: "Current responsibilities", hint: "for example SRC or school captain", text: bind(\.roles))
            Toggle("Has an Individual Learning Plan", isOn: Binding(get: { model.db.student(sid)?.hasILP ?? false },
                                                                    set: { v in if var s = model.db.student(sid) { s.ilp = v ? "yes" : ""; model.db.updateStudent(s) } }))
                .toggleStyle(.checkbox)
                .help("Report drafts add your ILP sentence at the end, and a Modified grade is only expected for students with an ILP")
            NoteBox(label: "Adjustments", text: bind(\.adjustments), lines: 2)
            NoteBox(label: "NCCD", text: bind(\.nccd), lines: 2)
            NoteBox(label: "Medical", text: bind(\.medical), lines: 2)
            NoteBox(label: "Notes", text: bind(\.notes), lines: 3)
            Divider()
            Button(armDelete ? "Click again to delete this student and all their notes" : "Delete student", role: .destructive) {
                if !armDelete { armDelete = true; return }
                model.db.removeStudent(sid)
                model.selectedStudent = model.db.roster.first?.id
            }
            .foregroundStyle(Color.appRed)
        }
        .card()
    }

    private func setBirth(_ iso: String) {
        if var s = model.db.student(sid) {
            s.birthdate = iso
            model.db.updateStudent(s)
        }
    }
}

// MARK: - New student

struct NewStudentSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var first = ""
    @State private var surname = ""

    var body: some View {
        SheetFrame(title: "New student", width: 400,
                   confirmTitle: "Add student",
                   confirmDisabled: first.trimmingCharacters(in: .whitespaces).isEmpty,
                   onConfirm: { add() }) {
            LineField(label: "First name", text: $first)
            LineField(label: "Surname", text: $surname)
        }
    }

    private func add() {
        let f = first.trimmingCharacters(in: .whitespaces)
        guard !f.isEmpty else { return }
        let id = model.db.addStudent(first: f, surname: surname.trimmingCharacters(in: .whitespaces))
        model.selectedStudent = id
        model.nav = .students
        model.showToast("Student added")
        dismiss()
    }
}

// MARK: - SSG or report pack

struct PackSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var studentID: String
    @State private var rangeID = "10w"
    @State private var leaveOutMedical = true

    var body: some View {
        let db = model.db
        let ranges = db.packRanges()
        let range = ranges.first(where: { $0.id == rangeID }) ?? ranges[0]
        SheetFrame(title: "SSG or report pack", subtitle: db.studentName(studentID), width: 640) {
            HStack(spacing: 16) {
                Picker("Period", selection: $rangeID) {
                    ForEach(ranges) { r in Text(r.label).tag(r.id) }
                }
                .frame(width: 260)
                Toggle("Leave out medical details", isOn: $leaveOutMedical)
                Spacer()
            }
            Text("\(dLong(range.from)) to \(dLong(range.to))")
                .font(.caption1).foregroundStyle(Color.ink2)
            if let s = db.student(studentID) {
                let data = db.packData(studentID, from: range.from, to: range.to)
                let text = db.packText(s, from: range.from, to: range.to, data: data, leaveOutMedical: leaveOutMedical)
                ScrollView {
                    Text(text)
                        .font(.labelMono)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                }
                .frame(minHeight: 260, maxHeight: 360)
                .background(Color.cardBG)
                .clipShape(RoundedRectangle(cornerRadius: Radius.inset, style: .continuous))
                HStack {
                    Button("Copy") { model.copyText(text) }
                    .buttonStyle(.borderedProminent)
                    Button("Save as text file...") { save(text, s) }
                    Button("Close") { dismiss() }
                }
            }
        }
    }

    private func save(_ text: String, _ s: Student) {
        let p = NSSavePanel()
        p.nameFieldStringValue = "\(s.fullName) pack.txt"
        p.allowedContentTypes = [.plainText]
        if p.runModal() == .OK, let u = p.url {
            do {
                try text.write(to: u, atomically: true, encoding: .utf8)
            } catch {
                model.showToast("Could not save the file")
            }
        }
    }
}

// MARK: - Quick log

struct QuickLogView: View {
    @Environment(AppModel.self) private var model
    @State private var selecting = false
    @State private var chosen: Set<String> = []

    var body: some View {
        let db = model.db
        let cols = [GridItem(.adaptive(minimum: 118, maximum: 150), spacing: 12)]
        let counts = model.detailsHidden ? [:] : db.todaysEntryCounts()
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if db.roster.isEmpty {
                    EmptyNote(title: "No students yet", message: "Add your class under Students, then log notes from here.",
                              actionTitle: model.isEnabled(.students) ? "Add student" : nil) { model.sheet = .newStudent }
                } else {
                    LazyVGrid(columns: cols, spacing: 12) {
                        ForEach(db.roster) { s in
                            tile(s, today: counts[s.id] ?? 0)
                        }
                    }
                }
            }
            .padding(24)
        }
        .navigationTitle("Quick log")
        .navigationSubtitle(selecting ? "Choose several students, then log once" : "Tap a student to add a note")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if selecting {
                    Button("Log for \(chosen.count)") { model.sheet = .quick(ids: Array(chosen)) }
                        .buttonStyle(.borderedProminent)
                        .disabled(chosen.isEmpty)
                        .help("Log one note for the chosen students")
                }
                if !db.roster.isEmpty {
                    Button { model.sheet = .dictate } label: { Label("Dictate…", systemImage: "mic").labelStyle(.titleAndIcon) }
                        .help("Say your notes for several students at once")
                    GroupMenu { g in
                        selecting = true
                        chosen = Set(g.studentIDs)
                    }
                    .labelStyle(.titleAndIcon)
                    Toggle(isOn: $selecting) { Label("Select several", systemImage: "checklist").labelStyle(.titleAndIcon) }
                        .toggleStyle(.button)
                        .help("Choose several students, then log one note for all of them")
                        .onChange(of: selecting) { _, on in if !on { chosen = [] } }
                }
            }
        }
    }

    @ViewBuilder
    private func tile(_ s: Student, today: Int) -> some View {
        let on = chosen.contains(s.id)
        Button {
            if selecting {
                if on { chosen.remove(s.id) } else { chosen.insert(s.id) }
            } else {
                model.sheet = .quick(ids: [s.id])
            }
        } label: {
            VStack(spacing: 6) {
                ZStack(alignment: .topTrailing) {
                    Avatar(student: s, size: 70)
                    if today > 0 {
                        Text("\(today)")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.onAccent)
                            .frame(minWidth: 20, minHeight: 20)
                            .background(Color.appBlue)
                            .clipShape(Circle())
                            .offset(x: 4, y: -4)
                    }
                }
                Text(s.first).font(.body1Medium).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(on ? Color.appBlue.opacity(0.16) : Color.fillFaint)
            .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .stroke(on ? Color.appBlue : Color.clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(today > 0 ? "\(s.fullName), \(today) logged today" : s.fullName)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct QuickLogSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var ids: [String]
    @State private var kind: QuickKind = .lesson
    @State private var subject = ""
    @State private var note = ""
    @State private var lost = ""
    @State private var minutes = ""
    @State private var day: String? = nil
    @State private var loaded = false
    /// Set when the teacher chooses Record interview, so the interview opens once this sheet has closed.
    @State private var recordNext = false

    var body: some View {
        let db = model.db
        let names = ids.map { db.studentName($0) }.joined(separator: ", ")
        SheetFrame(title: ids.count == 1 ? db.studentName(ids[0]) : "\(ids.count) students",
                   subtitle: ids.count == 1 ? "" : names, width: 480,
                   confirmTitle: "Save", confirmDisabled: note.trimmed.isEmpty, onConfirm: { save() }) {
            Picker("", selection: $kind) {
                ForEach(QuickKind.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            NoteDateRow(day: $day)
            if kind == .lesson {
                Picker("Subject", selection: $subject) {
                    Text("No subject").tag("")
                    ForEach(db.subjectNames, id: \.self) { Text($0).tag($0) }
                }
                .fixedSize()
            }
            if kind == .wellbeing {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        FieldLabel(text: "Period lost")
                        Picker("", selection: $lost) {
                            Text("None").tag("")
                            ForEach(db.periods) { p in Text(p.name).tag(String(p.period)) }
                        }
                        .labelsHidden()
                        .frame(width: 170, alignment: .leading)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        FieldLabel(text: "Minutes")
                        TextField("", text: $minutes).textFieldStyle(.roundedBorder).frame(width: 70)
                    }
                }
            }
            NoteBox(label: "Note", text: $note, lines: 3, scannable: true, dictatable: true, proofreads: kind == .lesson)
            NoteSuggestBar(note: note, kind: kind, subject: subject) { s in
                kind = s.kind
                if s.kind == .lesson && !s.subject.isEmpty { subject = s.subject }
            }
            if ids.count == 1 {
                HStack {
                    Button { recordNext = true; dismiss() } label: { Label("Record interview…", systemImage: "mic") }
                        .help("Record a conversation with this student, then turn it into words and a summary")
                    Spacer(minLength: 0)
                }
            }
            if ids.count == 1 {
                let today = db.todaysEntries(ids[0])
                if !today.isEmpty && !model.detailsHidden {
                    Divider()
                    Text("Logged today").font(.labelSemibold).foregroundStyle(Color.ink2)
                    ForEach(Array(today.enumerated()), id: \.offset) { _, e in
                        HStack(alignment: .top, spacing: 8) {
                            Text(e.time.isEmpty ? "" : fmtTime(e.time)).font(.footnote).foregroundStyle(Color.ink2).frame(width: 60, alignment: .leading)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(e.kind).font(.labelSemibold)
                                Text(e.note).font(.caption1)
                            }
                        }
                    }
                }
            }
        }
        .onAppear {
            if !loaded {
                let guess = model.lastLessonSubject.isEmpty ? model.nowSubject() : model.lastLessonSubject
                subject = guess
                kind = model.lastQuickKind
                loaded = true
            }
        }
        .onDisappear {
            if recordNext, let sid = ids.first { model.sheet = .interview(sid: sid) }
        }
    }

    private func save() {
        let t = note.trimmed
        guard !t.isEmpty else { return }
        let db = model.db
        let date = day ?? todayISO()
        model.lastQuickKind = kind
        switch kind {
        case .lesson:
            db.addLessonNote(students: ids, date: date, subject: subject, note: t)
            if !subject.isEmpty { model.lastLessonSubject = subject }
        case .wellbeing:
            db.addWellbeing(students: ids, date: date, periodLost: lost, minutes: Int(minutes) ?? 0, note: t)
        case .behaviour:
            db.addBehaviour(students: ids, date: date, note: t)
        }
        model.showToast((ids.count == 1 ? "Saved" : "Saved for \(ids.count) students") + (date == todayISO() ? "" : " on \(longDate(date))"))
        dismiss()
    }
}
