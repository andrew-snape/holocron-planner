import SwiftUI
import AppKit

// MARK: - Shared editing helpers

/// Bindings into table rows, shared by the Timetable and Calendar panes.
struct SettingsEdit {
    var model: AppModel

    func weeksIn(_ t: Row) -> Int {
        let a = t.s("start"), b = t.s("end")
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        return daysBetween(mondayOf(a), mondayOf(b)) / 7 + 1
    }

    private func edit(_ t: TableName, _ i: Int, _ key: String, _ v: String) {
        model.db.updateRow(t, at: i) { $0[key] = v }
        model.db.touch(t)
    }

    func cellBinding(_ t: TableName, _ i: Int, _ key: String) -> Binding<String> {
        Binding(
            get: { let r = model.db.rows(t); return i < r.count ? r[i].s(key) : "" },
            set: { edit(t, i, key, $0) }
        )
    }

    func dateCellBinding(_ t: TableName, _ i: Int, _ key: String) -> Binding<Date> {
        isoBinding({ let r = model.db.rows(t); return i < r.count ? r[i].s(key) : todayISO() },
                   { edit(t, i, key, $0) })
    }

    func colourBinding(_ i: Int) -> Binding<Color> {
        Binding(
            get: { let r = model.db.rows(.subjects); return Color(hex: i < r.count ? r[i].s("colour") : "#8A8F94") },
            set: { edit(.subjects, i, "colour", $0.hexString) }
        )
    }

    func periodBinding(_ per: Int, _ key: String) -> Binding<String> {
        Binding(
            get: { model.db.rows(.periods).first(where: { $0.s("period") == String(per) })?.s(key) ?? "" },
            set: { v in
                model.db.update(.periods, where: { $0.s("period") == String(per) }) { $0[key] = v }
                model.db.touch(.periods)
            }
        )
    }

    func timeBinding(_ per: Int, _ key: String) -> Binding<Date> {
        Binding(
            get: {
                let t = model.db.rows(.periods).first(where: { $0.s("period") == String(per) })?.s(key) ?? "09:00"
                let v = hm(t) ?? 540
                var c = DateComponents()
                c.year = 2000; c.month = 1; c.day = 1; c.hour = v / 60; c.minute = v % 60
                return Calendar.current.date(from: c) ?? Date()
            },
            set: { d in
                let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                let s = String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
                model.db.update(.periods, where: { $0.s("period") == String(per) }) { $0[key] = s }
                model.db.touch(.periods)
            }
        )
    }
}

// MARK: - General

struct GeneralPane: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let db = model.db
        Form {
            SettingsPaneHeader(pane: .general)

            Section {
                LabeledContent("Class name") {
                    TextField(model.className, text: Binding(get: { db.classNameSetting }, set: { db.setClassName($0) }))
                        .textFieldStyle(.roundedBorder)
                        .labelsHidden()
                        .frame(width: 200, alignment: .leading)
                }
                Picker("Year level", selection: Binding(get: { db.yearLevel }, set: { db.setSetting(Database.yearLevelKey, $0) })) {
                    Text("Not set").tag("")
                    ForEach(Database.yearLevels, id: \.self) { Text($0).tag($0) }
                }
            } footer: {
                Text("The year level is used when Apple Intelligence drafts lessons and summaries. The class name is shown at the top of the main sidebar and on student summaries and report packs. Leave it empty to use the name in the class list.")
            }

            Section {
                Toggle("Show groups on the Class screen", isOn: Binding(
                    get: { db.classGroupsOn },
                    set: { db.setSetting(Database.classGroupsKey, $0 ? "on" : "off") }))
            } footer: {
                Text("Off by default. When on, the Class screen lists each group with students' first names, so they appear on the projector. There is a Hide names button on the card.")
            }

            Section {
                // The same headings as the sidebar. The arrows move a screen within its heading.
                let items = NavGroup.allCases.flatMap { g in model.sidebarOrder.filter { $0.group == g } }
                ForEach(items, id: \.self) { item in
                    HStack(spacing: 8) {
                        if item.canDisable {
                            Toggle(isOn: Binding(get: { model.isEnabled(item) }, set: { model.setEnabled(item, $0) })) {
                                moduleLabel(item)
                            }
                        } else {
                            moduleLabel(item)
                        }
                        Spacer(minLength: 0)
                        Button { model.moveSidebar(item, by: -1) } label: { Image(systemName: "chevron.up") }
                            .disabled(!model.canMoveSidebar(item, by: -1))
                            .help("Move \(item.title) up the sidebar")
                            .accessibilityLabel("Move \(item.title) up")
                        Button { model.moveSidebar(item, by: 1) } label: { Image(systemName: "chevron.down") }
                            .disabled(!model.canMoveSidebar(item, by: 1))
                            .help("Move \(item.title) down the sidebar")
                            .accessibilityLabel("Move \(item.title) down")
                    }
                    .buttonStyle(.borderless)
                }
                Button("Use the standard order") { model.resetSidebarOrder() }
            } header: {
                Text("Modules")
            } footer: {
                Text("Use the arrows to choose the order under each sidebar heading (Plan, Teach and Class). Switched-off modules disappear from the sidebar and the Go menu. Your data is kept, and Today always stays on.")
            }

            Section {
                Button("Reload from folders") { model.reloadFromFolder(toast: "Reloaded") }
            }
        }
        .settingsForm()
    }
}

/// Choose a subject's colour from twelve that read well on the Week grid and on paper.
/// A colour set earlier that is not one of the twelve stays until a new one is chosen.
struct SubjectColourButton: View {
    @Binding var hex: String
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            Circle().fill(Color(hex: hex)).frame(width: 20, height: 20)
                .overlay(Circle().stroke(Color.hairline, lineWidth: 0.5))
                .frame(minWidth: 28, minHeight: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Choose a colour")
        .accessibilityLabel("Colour")
        .accessibilityValue(SubjectColours.name(forHex: hex) ?? "Custom")
        .popover(isPresented: $open, arrowEdge: .bottom) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(30), spacing: 8), count: 6), spacing: 8) {
                ForEach(SubjectColours.palette, id: \.hex) { c in
                    Button { hex = c.hex; open = false } label: {
                        Circle().fill(Color(hex: c.hex)).frame(width: 26, height: 26)
                            .overlay {
                                if c.hex.caseInsensitiveCompare(hex) == .orderedSame {
                                    Image(systemName: "checkmark").font(.smallBold).foregroundStyle(Color.onAccent)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .help(c.name)
                    .accessibilityLabel(c.name)
                }
            }
            .padding(14)
        }
    }
}

extension GeneralPane {
    fileprivate func moduleLabel(_ item: NavItem) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Label(item.title, systemImage: item.symbol)
            Text(item.blurb).font(.callout).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Timetable

struct TimetablePane: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let db = model.db
        let ed = SettingsEdit(model: model)
        let subjectRows = db.rows(.subjects)
        Form {
            SettingsPaneHeader(pane: .timetable)

            Section {
                ForEach(db.periods) { p in
                    HStack(spacing: 8) {
                        TextField("Name", text: ed.periodBinding(p.period, "name"))
                            .textFieldStyle(.roundedBorder)
                            .labelsHidden()
                            .frame(width: 160, alignment: .leading)
                        Spacer()
                        DatePicker("Start", selection: ed.timeBinding(p.period, "start"), displayedComponents: .hourAndMinute)
                            .labelsHidden()
                        Text("to").foregroundStyle(.secondary)
                        DatePicker("End", selection: ed.timeBinding(p.period, "end"), displayedComponents: .hourAndMinute)
                            .labelsHidden()
                        Text("\(p.minutes) min")
                            .font(.callout).foregroundStyle(.secondary)
                            .frame(width: 60, alignment: .trailing)
                    }
                }
            } header: {
                Text("Periods")
            }

            Section {
                ForEach(subjectRows.indices, id: \.self) { i in
                    HStack(spacing: 8) {
                        SubjectNameField(name: subjectRows[i].s("subject"))
                            .frame(width: 160)
                        Picker("Type", selection: ed.cellBinding(.subjects, i, "kind")) {
                            Text("Face to face").tag("teach")
                            Text("Release").tag("release")
                            Text("DOTTL").tag("dottl")
                        }
                        .labelsHidden()
                        .frame(width: 130, alignment: .leading)
                        SubjectColourButton(hex: ed.cellBinding(.subjects, i, "colour"))
                        Spacer()
                    }
                }
                Button("Add subject") {
                    var name = "New subject", n = 2
                    while db.subjects.contains(where: { $0.subject == name }) { name = "New subject \(n)"; n += 1 }
                    db.append(.subjects, ["subject": name, "kind": "teach", "colour": "#8A8F94"])
                    db.touch(.subjects)
                }
            } header: {
                Text("Subjects")
            } footer: {
                Text(model.folder.plannerURL != nil
                     ? "Release subjects are your specialist lessons and count as release time. Bell times and subjects are shared by all your classes. Each class has its own timetable."
                     : "Release subjects are your specialist lessons and count as release time.")
            }
        }
        .settingsForm()
    }
}

// MARK: - Calendar

struct CalendarPane: View {
    @Environment(AppModel.self) private var model
    @State private var ntDate = todayISO()
    @State private var ntLabel = ""

    var body: some View {
        let db = model.db
        let ed = SettingsEdit(model: model)
        let termRows = db.rows(.terms)
        let nt = db.rows(.nonteaching).sorted { $0.s("date") < $1.s("date") }
        Form {
            SettingsPaneHeader(pane: .calendar)

            Section {
                ForEach(termRows.indices, id: \.self) { i in
                    HStack(spacing: 8) {
                        TextField("Term", text: ed.cellBinding(.terms, i, "term"))
                            .textFieldStyle(.roundedBorder)
                            .labelsHidden()
                            .multilineTextAlignment(.center)
                            .frame(width: 36)
                        TextField("Year", text: ed.cellBinding(.terms, i, "year"))
                            .textFieldStyle(.roundedBorder)
                            .labelsHidden()
                            .multilineTextAlignment(.center)
                            .frame(width: 60)
                        Spacer()
                        DatePicker("Start", selection: ed.dateCellBinding(.terms, i, "start"), displayedComponents: .date)
                            .labelsHidden()
                        Text("to").foregroundStyle(.secondary)
                        DatePicker("End", selection: ed.dateCellBinding(.terms, i, "end"), displayedComponents: .date)
                            .labelsHidden()
                        Text("\(ed.weeksIn(termRows[i])) weeks")
                            .font(.callout).foregroundStyle(.secondary)
                            .fixedSize()
                    }
                }
                Button("Add term") {
                    let last = db.termsSorted.last
                    let y = last?.year ?? String(yearOf(todayISO()))
                    let n = (Int(last?.term ?? "0") ?? 0) + 1
                    let nextYear = n > 4 ? String((Int(y) ?? yearOf(todayISO())) + 1) : y
                    let nextTerm = n > 4 ? "1" : String(n)
                    let start = last.map { addDays($0.end, 14) } ?? todayISO()
                    db.append(.terms, ["year": nextYear, "term": nextTerm, "start": start, "end": addDays(start, 69)])
                    db.touch(.terms)
                }
            } header: {
                Text("Terms")
            } footer: {
                Text("Week 1 of every term is Week A, so Holocron can show whether it is an A or B week.")
            }

            Section {
                ForEach(nt, id: \Row.["date"]) { n in
                    HStack {
                        Text(dLong(n.s("date")))
                        Text(n.s("label")).foregroundStyle(.secondary)
                        Spacer()
                        DeleteButton {
                            db.remove(.nonteaching, where: { $0.s("date") == n.s("date") })
                            db.touch(.nonteaching)
                        }
                    }
                }
                HStack {
                    DatePicker("Date", selection: isoBinding({ ntDate }, { ntDate = $0 }), displayedComponents: .date)
                        .labelsHidden()
                    TextField("Reason", text: $ntLabel, prompt: Text("Public holiday, pupil free day"))
                        .textFieldStyle(.roundedBorder)
                        .labelsHidden()
                    Button("Add day") {
                        let label = ntLabel.trimmingCharacters(in: .whitespaces)
                        guard !label.isEmpty else { return }
                        var updated = false
                        db.update(.nonteaching, where: { $0.s("date") == ntDate }) { row in
                            row["label"] = label
                            updated = true
                        }
                        if !updated {
                            db.append(.nonteaching, ["date": ntDate, "label": label])
                        }
                        db.touch(.nonteaching)
                        ntLabel = ""
                        model.showToast(updated ? "Updated non-teaching day" : "Added non-teaching day")
                    }
                    .disabled(ntLabel.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } header: {
                Text("Non-teaching days")
            }
        }
        .settingsForm()
    }
}

// MARK: - Folders

struct FoldersPane: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Form {
            SettingsPaneHeader(pane: .folders)

            ClassesSection()

            Section {
                LabeledContent("Folder") {
                    Text(model.folder.url.path)
                        .help(model.folder.url.path)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                HStack {
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([model.folder.url]) }
                    Button("Change folder...") { model.showSetup = true }
                }
            } header: {
                Text("\(model.className) folder")
            } footer: {
                Text("This class's timetable, lessons, day changes, units, Devotion, students and their records, photos, your hours log, your to-do list and these settings.")
            }

            Section {
                LabeledContent("Folder") {
                    Text(model.folder.plannerURL?.path ?? "Not set up. Kept in the class folder.")
                        .help(model.folder.plannerURL?.path ?? "")
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                HStack {
                    Button(model.folder.plannerURL == nil ? "Set up school folder…" : "Choose a different school folder…") {
                        chooseFolder(title: "Choose or make the school folder", create: true) { url in
                            model.showToast(model.useSchoolFolder(url))
                        }
                    }
                    if model.folder.plannerURL != nil {
                        Button("Show in Finder") {
                            if let u = model.folder.plannerURL { NSWorkspace.shared.activateFileViewerSelecting([u]) }
                        }
                        if model.classes.count <= 1 {
                            Button("Keep them in the class folder") { model.showToast(model.useSchoolFolder(nil)) }
                        }
                    }
                }
            } header: {
                Text("School folder")
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Bell times, subjects, terms and non-teaching days, shared by every class. Change a bell time once and every class has it.")
                    Text("Setting it up copies these files from the class folder and checks them, then keeps the class folder's own copies in Holocron archive. Choosing a folder that already has them keeps what is there. Nothing is deleted.")
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .settingsForm()
    }
}

// MARK: - Privacy

struct PrivacyPane: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Form {
            SettingsPaneHeader(pane: .privacy)

            Section {
                Label("Lessons, Devotion scripts and quotes are kept in each class's own folder, with its students. The school folder holds only bell times, subjects, terms and non-teaching days, so there is nothing to make private.", systemImage: "lock")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .settingsForm()
    }
}

// MARK: - Year End

struct YearEndPane: View {
    @Environment(AppModel.self) private var model
    @State private var showStartOver = false
    @State private var showArchive = false
    @State private var importSource: URL? = nil

    var body: some View {
        Form {
            SettingsPaneHeader(pane: .yearend)

            Section {
                Button("Archive this year...") { showArchive = true }
                Button("Import from folder...") {
                    chooseFolder(title: "Choose the folder to import from", create: false) { importSource = $0 }
                }
                if DataFolder.isDirectory(model.folder.archiveRoot) {
                    Button("Show archive in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([model.folder.archiveRoot])
                    }
                }
            } footer: {
                Text("Archive this year makes a complete copy of your data in Holocron archive and changes nothing. Import from folder brings in students or the planner from another Holocron data folder, such as an archive. You see what it replaces first, and the replaced files are kept.")
            }

            Section {
                Button("Start over...") { showStartOver = true }
            } header: {
                Text("Start over")
            } footer: {
                Text("Clear \(model.className) and begin again. You can clear just the planner or everything. The files are moved into a dated folder in Holocron archive, next to the class folder. The school folder is never cleared. Nothing is deleted.")
            }
        }
        .settingsForm()
        .sheet(isPresented: $showStartOver) { StartOverSheet().holdsClass("Start over") }
        .sheet(isPresented: $showArchive) { ArchiveYearSheet().holdsClass("the year end archive") }
        .sheet(isPresented: Binding(get: { importSource != nil }, set: { if !$0 { importSource = nil } })) {
            if let importSource { ImportSheet(source: importSource).holdsClass("the import") }
        }
    }
}

/// Edits a subject's name. The new name is applied when return is pressed or the field loses focus, so the
/// timetable, lessons and results follow the rename in one step instead of being cut loose mid-typing.
private struct SubjectNameField: View {
    @Environment(AppModel.self) private var model
    var name: String
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField("Subject", text: $draft)
            .textFieldStyle(.roundedBorder)
            .labelsHidden()
            .focused($focused)
            .onAppear { draft = name }
            .onChange(of: name) { _, new in if !focused { draft = new } }
            .onChange(of: focused) { _, now in if !now { commit() } }
            .onSubmit { commit() }
    }

    private func commit() {
        let new = draft.trimmed
        if new.isEmpty || new == name { draft = name; return }
        if model.db.subjects.contains(where: { $0.subject == new }) {
            draft = name
            model.showToast("There is already a subject called \(new)")
            return
        }
        model.renameSubject(from: name, to: new)
    }
}
