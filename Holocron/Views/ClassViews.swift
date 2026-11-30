import SwiftUI
import AppKit

// MARK: - Menus

/// The classes, then Add Class and Manage Classes. Used by File, then Class and the toolbar menu.
struct ClassMenuItems: View {
    var model: AppModel
    var openSettings: OpenSettingsAction

    var body: some View {
        ForEach(Array(model.classes.enumerated()), id: \.element.id) { i, c in
            let b = Toggle(c.name, isOn: Binding(get: { model.isOpen(c) }, set: { _ in model.switchClass(to: c) }))
            if i < 9 {
                b.keyboardShortcut(KeyEquivalent(Character(String(i + 1))), modifiers: [.command, .control])
            } else {
                b
            }
        }
        Divider()
        Button("Add Class…") { model.sheet = .addClass }
            .disabled(model.sheet != nil || !model.folderOK)
        Button("Manage Classes…") {
            UserDefaults.standard.set(SettingsTab.folders.rawValue, forKey: "settingsTab")
            openSettings()
        }
    }
}

/// The class name in the window toolbar, so the open class is always in sight. Only with two or more classes.
struct ClassToolbarMenu: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Menu {
            ClassMenuItems(model: model, openSettings: openSettings)
        } label: {
            Label(model.className, systemImage: "person.2")
                .labelStyle(.titleAndIcon)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .help("Open another class")
        .accessibilityLabel("Class: \(model.className)")
    }
}

// MARK: - Holding the class open

extension View {
    /// Stops another class opening while this view is on screen, for sheets that read or change files
    /// (import, year end, Start over) or hold student text (drafts).
    func holdsClass(_ what: String) -> some View { modifier(ClassHold(what: what)) }
}

private struct ClassHold: ViewModifier {
    @Environment(AppModel.self) private var model
    var what: String
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onAppear { model.classHolds[id] = what }
            .onDisappear { model.classHolds[id] = nil }
    }
}

// MARK: - Add a class

struct AddClassSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var isNew = true
    /// For a new class, the folder the class folder is made in. For an existing one, the class folder itself.
    @State private var chosen: URL? = nil
    @State private var copyTimetable = true
    @State private var openAfter = true
    @State private var schoolURL: URL? = nil
    @State private var message = ""

    private var needsSchool: Bool { model.folder.plannerURL == nil }

    /// Where the class's files will be: "<chosen>/<name>/Holocron" for a new class, so each class has its own archive.
    private var target: URL? {
        guard let c = chosen else { return nil }
        if !isNew { return c }
        let n = name.trimmed
        guard !n.isEmpty, !n.contains("/"), !n.contains(":") else { return nil }
        return c.appendingPathComponent(n, isDirectory: true).appendingPathComponent("Holocron", isDirectory: true)
    }

    var body: some View {
        SheetFrame(title: "Add a class", subtitle: "Classes share bell times, subjects, terms and holidays.",
                   width: 540,
                   confirmTitle: "Add class",
                   confirmDisabled: name.trimmed.isEmpty || target == nil || (needsSchool && schoolURL == nil),
                   onConfirm: { add() }) {
            Text("Each class keeps its own timetable, lessons, students and settings.")
                .font(.label).foregroundStyle(Color.ink2)
            LineField(label: "Name", hint: "As you want it in the menu, for example 5B", text: $name)

            VStack(alignment: .leading, spacing: 6) {
                FieldLabel(text: "Folder", hint: "")
                Picker("Folder", selection: $isNew) {
                    Text("Make a new folder").tag(true)
                    Text("Use a folder I already have").tag(false)
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()
                .onChange(of: isNew) { chosen = nil; message = "" }
                HStack(spacing: 8) {
                    Button(isNew ? "Choose where…" : "Choose folder…") {
                        chooseFolder(title: isNew ? "Choose where to make the class folder" : "Choose the class folder", create: true) { url in
                            chosen = url
                            message = ""
                        }
                    }
                    if let t = target {
                        Text(t.path).font(.labelMono).foregroundStyle(Color.ink2)
                            .lineLimit(2).truncationMode(.middle).textSelection(.enabled)
                    } else if chosen != nil {
                        Text("Type a name without / or :").font(.label).foregroundStyle(Color.ink2)
                    }
                }
                Text(isNew
                     ? "Holocron makes a folder named after the class, with a Holocron folder inside, so the class has its own Holocron archive."
                     : "Choose the folder that holds the class's CSV files. Its own bell times and subjects, if it has any, are moved into its Holocron archive when it first opens, and the shared ones are used.")
                    .font(.label).foregroundStyle(Color.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if isNew {
                Toggle("Start with a copy of \(model.className)'s timetable", isOn: $copyTimetable)
                Text("Only the timetable is copied. Move the lessons to their own times afterwards. Lessons, day changes and students are not copied.")
                    .font(.label).foregroundStyle(Color.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if needsSchool {
                VStack(alignment: .leading, spacing: 6) {
                    FieldLabel(text: "School folder", hint: "Made once, then shared by every class")
                    HStack(spacing: 8) {
                        Button("Choose…") {
                            chooseFolder(title: "Choose or make the school folder", create: true) { schoolURL = $0 }
                        }
                        if let s = schoolURL {
                            Text(s.path).font(.labelMono).foregroundStyle(Color.ink2)
                                .lineLimit(2).truncationMode(.middle).textSelection(.enabled)
                        }
                    }
                    Text("Bell times, subjects, terms and non-teaching days are copied from \(model.className) into it and checked. \(model.className)'s own copies are then kept in its Holocron archive. Nothing is deleted.")
                        .font(.label).foregroundStyle(Color.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Toggle("Open the new class now", isOn: $openAfter)

            if !message.isEmpty {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption1).foregroundStyle(Color.appRed)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear {
            if needsSchool, schoolURL == nil {
                // Beside the class folders: ".../School/6AS 2026/Holocron" suggests ".../School/Holocron school".
                schoolURL = model.folder.url.deletingLastPathComponent().deletingLastPathComponent()
                    .appendingPathComponent("Holocron school", isDirectory: true)
            }
            if chosen == nil {
                chosen = model.folder.url.deletingLastPathComponent().deletingLastPathComponent()
            }
        }
    }

    private func add() {
        guard let t = target else { return }
        let clean = name.trimmed
        // Check everything about the class before setting up the school folder, so nothing changes for a typo.
        if let p = ClassList.problemAdding(t, name: clean, to: model.classes, school: model.folder.plannerURL ?? schoolURL) {
            message = p
            return
        }
        // A new folder must be empty, checked before the school folder is set up so a failure changes nothing.
        if isNew, ((try? FileManager.default.contentsOfDirectory(atPath: t.path)) ?? []).contains(where: { $0.hasSuffix(".csv") || $0.hasSuffix(".csv.icloud") }) {
            message = "That folder already has Holocron files. Choose Use a folder I already have instead."
            return
        }
        if !isNew, !DataFolder.isDirectory(t) {
            message = "That folder could not be found."
            return
        }
        if needsSchool, let s = schoolURL {
            let result = model.useSchoolFolder(s)
            guard model.folder.plannerURL != nil else { message = result; return }
            model.showToast(result)
        }
        if let problem = model.addClass(name: clean, url: t, isNew: isNew, copyTimetable: isNew && copyTimetable) {
            message = problem
            return
        }
        dismiss()
        if openAfter, let c = model.classes.first(where: { ClassList.samePath($0.url, t) }) {
            // Once the sheet has gone, because no class opens while a sheet is up.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { model.switchClass(to: c) }
        } else {
            model.showToast("\(clean) added. Open it from File, then Class.")
        }
    }
}

// MARK: - Subjects the shared list no longer has

struct ScheduleGapBanner: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let g = model.scheduleGaps
        HStack(alignment: .top, spacing: Space.gap) {
            Image(systemName: "questionmark.circle.fill").foregroundStyle(Color.appAmber)
            VStack(alignment: .leading, spacing: 6) {
                Text("\(model.className) has subjects that are no longer in the list").font(.body1Semibold)
                Text("A subject may have been renamed in another class. Match each one to a subject in the list, or leave the rows as they are.")
                    .font(.label).foregroundStyle(Color.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(g.subjects, id: \.self) { old in
                    HStack(spacing: 8) {
                        Text(old).font(.body1Medium)
                        Menu("Match to…") {
                            ForEach(model.db.subjectNames, id: \.self) { s in
                                Button(s) { model.matchGap(old, to: s) }
                            }
                        }
                        .fixedSize()
                        .help("Rename \(old) to a subject in the list, in this class's timetable, lessons and results")
                        .accessibilityLabel("Match \(old) to a subject")
                    }
                }
                if !g.periods.isEmpty {
                    Text("Timetable rows use period \(g.periods.map(String.init).joined(separator: ", ")), which the bell times no longer have. Add it back in Settings, then Timetable, or change those rows.")
                        .font(.label).foregroundStyle(Color.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            Button("Leave as they are") { model.leaveGaps() }
                .help("Keep these rows unchanged and stop asking in this class")
                .accessibilityLabel("Leave these rows unchanged")
        }
        .padding(Space.gap)
        .background(Color.appAmber.opacity(0.12))
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Settings, then Folders

struct ClassesSection: View {
    @Environment(AppModel.self) private var model
    @State private var renaming: ClassEntry? = nil
    @State private var newName = ""
    @State private var removing: ClassEntry? = nil

    var body: some View {
        Section {
            ForEach(Array(model.classes.enumerated()), id: \.element.id) { i, c in
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(c.name).font(.body1Semibold)
                            if model.isOpen(c) {
                                TagLabel(text: "Open", fg: Color.appBlue, bg: Color.appBlue.opacity(0.12))
                            }
                        }
                        Text(c.path).font(.footnote).foregroundStyle(Color.ink2)
                            .lineLimit(1).truncationMode(.middle).help(c.path)
                    }
                    Spacer()
                    Menu {
                        if !model.isOpen(c) { Button("Open") { model.switchClass(to: c) } }
                        Button("Rename…") { newName = c.name; renaming = c }
                        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([c.url]) }
                        Divider()
                        Button("Move up") { model.moveClass(c, by: -1) }.disabled(i == 0)
                        Button("Move down") { model.moveClass(c, by: 1) }.disabled(i == model.classes.count - 1)
                        Divider()
                        Button(model.isOpen(c) ? "Remove from list (open another class first)" : "Remove from list…", role: .destructive) { removing = c }
                            .disabled(model.isOpen(c))
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .help("Options for \(c.name)")
                    .accessibilityLabel("Options for \(c.name)")
                }
            }
            Button("Add class…") { model.sheet = .addClass }
                .disabled(model.sheet != nil || !model.folderOK)
        } header: {
            Text("Classes")
        } footer: {
            Text("Switch class from File, then Class, or press Control+Command and the class's number, for up to nine classes. The order here sets the numbers. The open class cannot be removed.")
        }
        .alert("Rename class", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            Button("Rename") {
                if let c = renaming, let p = model.renameClass(c, to: newName) { model.showToast(p) }
                renaming = nil
            }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
        .confirmationDialog("Remove \(removing?.name ?? "this class") from the list?",
                            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
            Button("Remove from list", role: .destructive) {
                if let c = removing { model.removeClass(c); model.showToast("\(c.name) removed from the list. Its files are unchanged.") }
                removing = nil
            }
            Button("Cancel", role: .cancel) { removing = nil }
        } message: {
            Text("Its folder and files are not touched. Add it again at any time with Add class, then Use a folder I already have.")
        }
    }
}
