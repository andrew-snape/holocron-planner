import SwiftUI
import AppKit

// MARK: - Mark the whole class against one task

/// A box in the class list that Return moves down, one student at a time.
private enum MarkField: Hashable {
    case task
    case result(String)
    case comment(String)
}

/// Mark class has two views: marking one task, and the whole class's results in one grid.
struct MarkClassView: View {
    @Environment(AppModel.self) private var model
    @State private var book = false

    var body: some View {
        Group {
            if book { MarkbookView() } else { MarkClassForm() }
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("", selection: $book) {
                    Text("Mark a task").tag(false)
                    Text("Markbook").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 220, alignment: .leading)
                .accessibilityLabel("Mark class view")
            }
            ToolbarItem(placement: .primaryAction) {
                Button { model.sheet = .groups } label: { Label("Groups…", systemImage: "person.3") }
                    .help("Make or change groups of students")
                    .disabled(model.detailsHidden)
            }
        }
    }
}

/// What is typed on Mark a task. The boxes belong to one task: `subject`, `committedTask` and `date`.
/// `task` is what is in the Task box, which only becomes the task (`committedTask`) on Return, on
/// leaving the box or on typing a result, so a half-typed name is never saved as a task.
struct MarkDraft {
    var subject = ""
    var task = ""
    var committedTask = ""
    var date = todayISO()
    var rubric = ""
    var groupID = ""
    var results: [String: String] = [:]
    var comments: [String: String] = [:]
    var done: Set<String> = []
    /// The task the boxes were last loaded or saved for, as `key`.
    var loadedKey = "||" + todayISO()
    /// Students whose boxes were typed in while there was no subject or task to save them under.
    var unsaved: Set<String> = []
    /// When the boxes were last saved, for the status line.
    var lastSaved: Date? = nil

    var key: String { subject + "|" + committedTask.trimmed + "|" + date }
    var canSave: Bool { !subject.isEmpty && !committedTask.trimmed.isEmpty }
    var hasEntries: Bool {
        results.values.contains { !$0.trimmed.isEmpty } || comments.values.contains { !$0.trimmed.isEmpty } || !done.isEmpty
    }
}

/// A move waiting for a choice: results already saved under one task, and the task fields changed to another.
private struct PendingMove {
    var subject: String
    var task: String
    var date: String
    var count: Int
}

private struct MarkClassForm: View {
    @Environment(AppModel.self) private var model
    @FocusState private var focus: MarkField?
    @State private var reopen = ""
    @State private var move: PendingMove? = nil
    /// A date change waits a moment before it counts, so typing a date digit by digit asks only once.
    @State private var dateWait: DispatchWorkItem? = nil
    @AppStorage("resultMode") private var mode = ResultMode.score

    var body: some View {
        @Bindable var m = model
        let db = model.db
        let d = model.markDraft
        let roster = shownRoster(db)
        let subjects = db.subjects.filter { $0.kind == "teach" }.map { $0.subject }
        let rubs = rubricNames(db)
        let rubOn = !d.rubric.isEmpty && rubs.contains(d.rubric)
        let elements = rubOn ? rubricElements(db, d.rubric) : []
        let started = startedTasks(db)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    FlowLayout(spacing: 14) {
                        VStack(alignment: .leading, spacing: 4) {
                            FieldLabel(text: "Subject")
                            Picker("", selection: $m.markDraft.subject) {
                                Text("Choose").tag("")
                                ForEach(subjects, id: \.self) { Text($0).tag($0) }
                            }
                            .labelsHidden()
                            .frame(width: 170, alignment: .leading)
                        }
                        if !rubs.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                FieldLabel(text: "Rubric")
                                Picker("", selection: $m.markDraft.rubric) {
                                    Text("None").tag("")
                                    ForEach(rubs, id: \.self) { Text($0).tag($0) }
                                }
                                .labelsHidden()
                                .frame(width: 200, alignment: .leading)
                            }
                        }
                        if rubOn {
                            VStack(alignment: .leading, spacing: 4) {
                                FieldLabel(text: "Element")
                                Picker("", selection: $m.markDraft.task) {
                                    Text("Choose an element").tag("")
                                    ForEach(elements, id: \.self) { Text($0).tag($0) }
                                }
                                .labelsHidden()
                                .frame(width: 220, alignment: .leading)
                            }
                        } else {
                            VStack(alignment: .leading, spacing: 4) {
                                FieldLabel(text: "Task", hint: "press return to set")
                                TextField("Fractions post-test", text: $m.markDraft.task)
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 240)
                                    .focused($focus, equals: .task)
                                    .onSubmit { commitTask() }
                            }
                        }
                        DateField(iso: $m.markDraft.date)
                        if !db.studentGroups.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                FieldLabel(text: "Group")
                                Picker("", selection: $m.markDraft.groupID) {
                                    Text("Whole class").tag("")
                                    ForEach(db.studentGroups) { Text($0.name).tag($0.id) }
                                }
                                .labelsHidden()
                                .frame(width: 170, alignment: .leading)
                            }
                        }
                        if !rubOn {
                            VStack(alignment: .leading, spacing: 4) {
                                FieldLabel(text: "Result")
                                ResultModePicker(mode: $mode)
                            }
                        }
                    }
                    if rubOn, !d.task.isEmpty { RubricDescriptors(rubric: d.rubric, element: d.task) }
                    if !started.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            FieldLabel(text: "Or reopen a task you have already started")
                            Picker("", selection: $reopen) {
                                Text("Choose a task").tag("")
                                ForEach(started, id: \.key) { t in
                                    Text("\(t.subject): \(t.task) · \(shortDate(t.date)) · \(t.n) \(t.n == 1 ? "student" : "students")").tag(t.key)
                                }
                            }
                            .labelsHidden()
                            .frame(maxWidth: 420, alignment: .leading)
                            .onChange(of: reopen) { _, k in openStarted(k, started) }
                        }
                    }
                }
                .card()

                if roster.isEmpty {
                    EmptyNote(title: "No students on the roll", message: "Add them under Students first.",
                              actionTitle: model.isEnabled(.students) ? "Add student" : nil) { model.sheet = .newStudent }
                } else {
                    VStack(spacing: 0) {
                        ForEach(roster) { s in
                            HStack(spacing: 12) {
                                HStack(spacing: 10) {
                                    Avatar(student: s, size: 30)
                                    Text(s.fullName).font(.bodyLarge)
                                }
                                .frame(width: 210, alignment: .leading)
                                Toggle("Done", isOn: bindDone(s.id))
                                    .toggleStyle(.checkbox)
                                    .frame(width: 70, alignment: .leading)
                                    .accessibilityLabel("Done, \(s.fullName)")
                                    .help("Tick when \(s.fullName) has finished the task")
                                if rubOn {
                                    Picker("", selection: bindResult(s.id)) {
                                        Text("Not yet").tag("")
                                        ForEach(Lists.rubricLevels, id: \.self) { Text($0).tag($0) }
                                    }
                                    .labelsHidden()
                                    .frame(width: 170, alignment: .leading)
                                } else if mode == .level {
                                    LevelPicker(value: bindResult(s.id))
                                        .frame(width: 170, alignment: .leading)
                                } else {
                                    TextField("Result", text: bindResult(s.id))
                                        .textFieldStyle(.roundedBorder)
                                        .frame(width: 170)
                                        .focused($focus, equals: .result(s.id))
                                        .onSubmit { focus = nextID(after: s.id, in: roster).map { MarkField.result($0) } }
                                }
                                TextField("Comment", text: bindComment(s.id))
                                    .textFieldStyle(.roundedBorder)
                                    .focused($focus, equals: .comment(s.id))
                                    .onSubmit { focus = nextID(after: s.id, in: roster).map { MarkField.comment($0) } }
                            }
                            .padding(.vertical, 6)
                            .padding(.horizontal, 12)
                            Divider()
                        }
                    }
                    .background(Color.cardBG)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.panel, style: .continuous))
                    .hairlineEdge(Radius.panel)
                    saveStatus(d)
                }
            }
            .padding(24)
        }
        .navigationTitle("Mark class")
        .navigationSubtitle("One task, the whole roll, saved as you type")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { chooseResultsFile(model) } label: { Label("Import results…", systemImage: "square.and.arrow.down") }
                    .help("Bring in results from a spreadsheet, such as an Essential Assessment export")
                    .disabled(model.detailsHidden)
            }
        }
        .onAppear {
            // A screen left empty starts on today, not the day Holocron was opened.
            if !d.hasEntries && !d.canSave && d.date != todayISO() { model.markDraft.date = todayISO() }
            // Results may have changed while the screen was away, for example from the folder.
            if d.canSave && d.unsaved.isEmpty && d.key == d.loadedKey { loadExisting() }
        }
        .onChange(of: model.markReload) { _, _ in
            let now = model.markDraft
            if now.canSave && now.unsaved.isEmpty && now.key == now.loadedKey && move == nil { loadExisting() }
        }
        .onChange(of: d.date) { _, _ in
            dateWait?.cancel()
            let w = DispatchWorkItem { keyChanged() }
            dateWait = w
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: w)
        }
        .onChange(of: d.subject) { _, _ in keyChanged() }
        .onChange(of: d.task) { _, t in
            // A rubric element is chosen from a list, so it is the task straight away.
            if rubOn { model.markDraft.committedTask = t; keyChanged() }
        }
        .onChange(of: d.rubric) { _, _ in
            model.markDraft.task = ""
            model.markDraft.committedTask = ""
            keyChanged()
        }
        .onChange(of: focus) { old, _ in if old == .task { commitTask() } }
        .confirmationDialog("Move these results?", isPresented: Binding(get: { move != nil }, set: { if !$0, move != nil { cancelMove() } })) {
            Button("Move results") { finishMove(moving: true) }
            Button("Start an empty task") { finishMove(moving: false) }
            Button("Cancel", role: .cancel) { cancelMove() }
        } message: {
            if let mv = move {
                Text("Results for \(plural(mv.count, "student")) are saved under \(mv.task) (\(mv.subject), \(shortDate(mv.date))). Move them to \(d.committedTask.trimmed) (\(d.subject), \(shortDate(d.date))), or start an empty task? Starting an empty task leaves the saved results where they are.")
            }
        }
    }

    private func saveStatus(_ d: MarkDraft) -> some View {
        let text: String
        let warn: Bool
        if d.canSave {
            let when = d.lastSaved.map { " Last saved at " + fmtTime($0) + "." } ?? ""
            text = "Saved as you type, under \(d.committedTask.trimmed) (\(d.subject), \(shortDate(d.date))).\(when)"
            warn = false
        } else if !d.unsaved.isEmpty {
            text = "Not saved yet. Choose a subject and a task to save what you typed. It is kept until then if you change screens, but not if you quit Holocron."
            warn = true
        } else {
            text = "Choose a subject and a task. Results are then saved as you type."
            warn = false
        }
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: warn ? "exclamationmark.circle.fill" : "checkmark.circle")
                    .foregroundStyle(warn ? Color.appAmber : Color.ink2)
                    .accessibilityHidden(true)
                Text(text).foregroundStyle(warn ? Color.primary : Color.ink2)
            }
            Text("Return moves to the next student. Clearing a student's boxes removes their result. With a group chosen, only its students are shown.")
                .foregroundStyle(Color.ink2)
        }
        .font(.caption1)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    // MARK: Bindings and data

    /// The students on show: the whole roll, or one group's students.
    private func shownRoster(_ db: Database) -> [Student] {
        let gid = model.markDraft.groupID
        guard !gid.isEmpty, let g = db.studentGroups.first(where: { $0.id == gid }) else { return db.roster }
        return db.members(of: g)
    }

    /// The student below this one on the roll, or nil at the end.
    private func nextID(after id: String, in roster: [Student]) -> String? {
        guard let i = roster.firstIndex(where: { $0.id == id }), i + 1 < roster.count else { return nil }
        return roster[i + 1].id
    }

    private func bindResult(_ sid: String) -> Binding<String> {
        Binding(get: { model.markDraft.results[sid] ?? "" },
                set: { v in
                    guard v != (model.markDraft.results[sid] ?? "") else { return }
                    model.markDraft.results[sid] = v
                    edited(sid)
                })
    }

    private func bindComment(_ sid: String) -> Binding<String> {
        Binding(get: { model.markDraft.comments[sid] ?? "" },
                set: { v in
                    guard v != (model.markDraft.comments[sid] ?? "") else { return }
                    model.markDraft.comments[sid] = v
                    edited(sid)
                })
    }

    private func bindDone(_ sid: String) -> Binding<Bool> {
        Binding(get: { model.markDraft.done.contains(sid) }, set: { on in
            guard on != model.markDraft.done.contains(sid) else { return }
            if on { model.markDraft.done.insert(sid) } else { model.markDraft.done.remove(sid) }
            edited(sid)
        })
    }

    /// One student's boxes changed: save them now, or keep them until there is a task to save under.
    private func edited(_ sid: String) {
        // Typing a result means the Task box is finished with, even without Return.
        if model.markDraft.task.trimmed != model.markDraft.committedTask.trimmed,
           !(!model.markDraft.rubric.isEmpty && rubricNames(model.db).contains(model.markDraft.rubric)) {
            commitTask()
        }
        // A date change still waiting counts now, before anything is saved under it.
        if model.markDraft.key != model.markDraft.loadedKey {
            dateWait?.cancel()
            keyChanged()
        }
        if model.markDraft.canSave && move == nil && model.markDraft.key == model.markDraft.loadedKey {
            saveStudents([sid])
        } else {
            model.markDraft.unsaved.insert(sid)
        }
    }

    private func commitTask() {
        let t = model.markDraft.task.trimmed
        guard t != model.markDraft.committedTask.trimmed else { return }
        model.markDraft.committedTask = t
        keyChanged()
    }

    private func rows(_ t: TableName, subject: String, task: String, date: String) -> [Row] {
        model.db.rows(t).filter { $0.s("subject") == subject && $0.s("task") == task && $0.s("date") == date }
    }

    /// The task the boxes belong to has changed. Typing is never thrown away: boxes not saved yet carry
    /// over to the new task, and boxes already saved stay saved under the old one.
    private func keyChanged() {
        var d = model.markDraft
        guard d.key != d.loadedKey, move == nil else { return }
        let old = d.loadedKey.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        let oldSubject = old.count == 3 ? old[0] : ""
        let oldTask = old.count == 3 ? old[1] : ""
        let oldDate = old.count == 3 ? old[2] : ""
        let newSubject = d.subject, newTask = d.committedTask.trimmed, newDate = d.date

        if !d.unsaved.isEmpty || (d.hasEntries && (oldSubject.isEmpty || oldTask.isEmpty)) {
            // Typed before there was a task: keep it, and fill only empty boxes from anything saved.
            var replaced = 0
            if d.canSave {
                for a in rows(.assessments, subject: newSubject, task: newTask, date: newDate) {
                    let sid = a.s("student_id")
                    let typed = !(d.results[sid] ?? "").trimmed.isEmpty || !(d.comments[sid] ?? "").trimmed.isEmpty
                    if typed {
                        if a.s("result") != (d.results[sid] ?? "").trimmed || a.s("comment") != (d.comments[sid] ?? "").trimmed { replaced += 1 }
                    } else {
                        d.results[sid] = a.s("result")
                        d.comments[sid] = a.s("comment")
                    }
                }
                for r in rows(.taskdone, subject: newSubject, task: newTask, date: newDate) { d.done.insert(r.s("student_id")) }
            }
            let toSave = d.unsaved.union(d.results.keys).union(d.comments.keys).union(d.done)
            d.loadedKey = d.key
            model.markDraft = d
            if d.canSave {
                saveStudents(toSave)
                model.markDraft.unsaved = []
                model.showToast(replaced > 0
                    ? "Saved what you typed. It replaced \(plural(replaced, "result")) already saved for this task."
                    : "Saved what you typed.")
            }
            return
        }

        let oldSaved = !oldSubject.isEmpty && !oldTask.isEmpty
            ? Set((rows(.assessments, subject: oldSubject, task: oldTask, date: oldDate)
                   + rows(.taskdone, subject: oldSubject, task: oldTask, date: oldDate)).map { $0.s("student_id") })
            : []
        let newEmpty = d.canSave
            && rows(.assessments, subject: newSubject, task: newTask, date: newDate).isEmpty
            && rows(.taskdone, subject: newSubject, task: newTask, date: newDate).isEmpty
        if !oldSaved.isEmpty && newEmpty && d.hasEntries {
            // Most likely a fix to the subject, name or date of what is being marked, so ask.
            move = PendingMove(subject: oldSubject, task: oldTask, date: oldDate, count: oldSaved.count)
            return
        }
        loadExisting()
    }

    private func finishMove(moving: Bool) {
        guard let mv = move else { return }
        move = nil
        let d = model.markDraft
        if moving {
            let db = model.db
            let isOld: (Row) -> Bool = { $0.s("subject") == mv.subject && $0.s("task") == mv.task && $0.s("date") == mv.date }
            for t in [TableName.assessments, .taskdone] {
                db.update(t, where: isOld) { $0["subject"] = d.subject; $0["task"] = d.committedTask.trimmed; $0["date"] = d.date }
            }
            db.touch(.assessments, .taskdone)
            model.markDraft.loadedKey = d.key
            saveUnsaved()
            model.showToast("Moved \(plural(mv.count, "result")) to \(d.committedTask.trimmed).")
        } else {
            // Anything typed while the question was open is kept for the new task.
            let keep = d.unsaved
            loadExisting()
            for sid in keep {
                if let r = d.results[sid] { model.markDraft.results[sid] = r }
                if let c = d.comments[sid] { model.markDraft.comments[sid] = c }
                if d.done.contains(sid) { model.markDraft.done.insert(sid) } else { model.markDraft.done.remove(sid) }
            }
            model.markDraft.unsaved = keep
            saveUnsaved()
        }
    }

    /// Saves boxes typed while the task was changing, once there is a task to save them under.
    private func saveUnsaved() {
        let d = model.markDraft
        guard d.canSave, d.key == d.loadedKey, !d.unsaved.isEmpty else { return }
        saveStudents(d.unsaved)
    }

    /// Puts the task fields back to where the saved results are.
    private func cancelMove() {
        guard let mv = move else { return }
        model.markDraft.subject = mv.subject
        model.markDraft.task = mv.task
        model.markDraft.committedTask = mv.task
        model.markDraft.date = mv.date
        model.markDraft.loadedKey = model.markDraft.key
        move = nil
        saveUnsaved()
    }

    /// Shows what is saved for the current task. Only called when nothing on screen is unsaved.
    private func loadExisting() {
        var d = model.markDraft
        d.results = [:]
        d.comments = [:]
        d.done = []
        d.unsaved = []
        d.loadedKey = d.key
        if d.canSave {
            let task = d.committedTask.trimmed
            for a in rows(.assessments, subject: d.subject, task: task, date: d.date) {
                d.results[a.s("student_id")] = a.s("result")
                d.comments[a.s("student_id")] = a.s("comment")
            }
            for r in rows(.taskdone, subject: d.subject, task: task, date: d.date) { d.done.insert(r.s("student_id")) }
        }
        model.markDraft = d
        // Show a task the way it was marked: as levels when every result is a level, otherwise as typed text.
        let vals = d.results.values.filter { !$0.isEmpty }
        if !vals.isEmpty && !vals.allSatisfy({ Lists.rubricLevels.contains($0) }) {
            mode = vals.allSatisfy({ Lists.resultLevels.contains($0) }) ? .level : .score
        }
    }

    struct Started: Hashable {
        var key: String
        var subject: String
        var task: String
        var date: String
        var n: Int
    }

    private func startedTasks(_ db: Database) -> [Started] {
        var map: [String: Started] = [:]
        // Count each student once per task, even when they have both a result and a Done tick.
        var people: [String: Set<String>] = [:]
        for a in db.rows(.assessments) + db.rows(.taskdone) {
            let k = a.s("subject") + "|" + a.s("task") + "|" + a.s("date")
            people[k, default: []].insert(a.s("student_id"))
            if map[k] == nil {
                map[k] = Started(key: k, subject: a.s("subject"), task: a.s("task"), date: a.s("date"), n: 0)
            }
        }
        return map.values.map { x in
            var x = x
            x.n = people[x.key]?.count ?? 0
            return x
        }
        .sorted { $0.date > $1.date }
        .prefix(15).map { $0 }
    }

    private func openStarted(_ key: String, _ list: [Started]) {
        guard let t = list.first(where: { $0.key == key }) else { return }
        if !model.markDraft.unsaved.isEmpty {
            // What was typed was not meant for that task, so it is not saved over its results.
            reopen = ""
            model.showToast("Choose a subject and a task for what you typed first, or clear it.")
            return
        }
        model.markDraft.subject = t.subject
        model.markDraft.task = t.task
        model.markDraft.committedTask = t.task
        model.markDraft.date = t.date
        keyChanged()
        reopen = ""
    }

    /// Writes these students' boxes for the current task. A student with every box empty has their
    /// result removed. Done ticks are kept apart from results so they never count as a mark.
    private func saveStudents(_ ids: Set<String>) {
        let d = model.markDraft
        guard d.canSave, !ids.isEmpty else { return }
        let db = model.db
        let sub = d.subject, tk = d.committedTask.trimmed, date = d.date
        var touchedResults = false, touchedTicks = false
        for sid in ids {
            let res = (d.results[sid] ?? "").trimmed
            let com = (d.comments[sid] ?? "").trimmed
            let isMine: (Row) -> Bool = {
                $0.s("student_id") == sid && $0.s("subject") == sub && $0.s("task") == tk && $0.s("date") == date
            }
            let exists = db.rows(.assessments).contains(where: isMine)
            if res.isEmpty && com.isEmpty {
                if exists { db.remove(.assessments, where: isMine); touchedResults = true }
            } else if exists {
                db.update(.assessments, where: isMine) { $0["result"] = res; $0["comment"] = com }
                touchedResults = true
            } else {
                db.append(.assessments, ["id": uid(), "student_id": sid, "date": date, "subject": sub,
                                         "task": tk, "result": res, "comment": com])
                touchedResults = true
            }
            let ticked = db.rows(.taskdone).contains(where: isMine)
            let on = d.done.contains(sid)
            if on && !ticked {
                db.append(.taskdone, ["id": uid(), "student_id": sid, "date": date, "subject": sub, "task": tk])
                touchedTicks = true
            } else if !on && ticked {
                db.remove(.taskdone, where: isMine)
                touchedTicks = true
            }
        }
        if touchedResults { db.touch(.assessments) }
        if touchedTicks { db.touch(.taskdone) }
        model.markDraft.unsaved.subtract(ids)
        model.markDraft.loadedKey = d.key
        model.markDraft.lastSaved = Date()
    }
}

/// Each name once, in the order first seen.
private func uniqueInOrder(_ names: [String]) -> [String] {
    var seen = Set<String>()
    return names.filter { seen.insert($0).inserted }
}

func rubricNames(_ db: Database) -> [String] {
    uniqueInOrder(db.rows(.rubrics).map { $0.s("rubric") }.filter { !$0.isEmpty })
}

func rubricElements(_ db: Database, _ name: String) -> [String] {
    let rows = db.rows(.rubrics).filter { $0.s("rubric") == name }.sorted { (Int($0.s("order")) ?? 0) < (Int($1.s("order")) ?? 0) }
    return uniqueInOrder(rows.map { $0.s("element") })
}

struct RubricDescriptors: View {
    @Environment(AppModel.self) private var model
    var rubric: String
    var element: String

    var body: some View {
        let rows = model.db.rows(.rubrics).filter { $0.s("rubric") == rubric && $0.s("element") == element }
        if !rows.isEmpty {
            HStack(alignment: .top, spacing: 10) {
                ForEach(Lists.rubricLevels, id: \.self) { l in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(l).font(.caption1Semibold)
                        Text(rows.first(where: { $0.s("level") == l })?.s("descriptor") ?? "")
                            .font(.label).foregroundStyle(Color.ink2)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.fillFaint)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.inset, style: .continuous))
                }
            }
        }
    }
}
