import SwiftUI

/// Paste a class list and add every student at once. Names are split in code (`ClassListParse`),
/// shown for checking, and only added when the teacher chooses Add. Nothing on the roll is changed.
struct ClassListSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var rows: [Line] = []
    @State private var swap = false

    struct Line: Identifiable {
        var id: Int
        var first: String
        var surname: String
        var include = true
        var source: String
        var details: ClassListParse.Entry

        /// What else came with the name, such as "Born 14 Mar 2017 · Deakin".
        var summary: String {
            var bits: [String] = []
            if !details.preferred.isEmpty { bits.append("Known as \(details.preferred)") }
            if !details.birthdate.isEmpty { bits.append("Born \(dLong(details.birthdate))") }
            if !details.house.isEmpty { bits.append(details.house) }
            if !details.parents.isEmpty { bits.append("Parents: \(details.parents)") }
            return bits.joined(separator: " · ")
        }
    }

    /// Rows that are on the roll already, or listed twice. They start unticked.
    private var repeats: Set<Int> {
        let entries = rows.map { ClassListParse.Entry(id: $0.id, first: name($0).first, surname: name($0).surname, line: $0.source, preferred: $0.details.preferred) }
        return ClassListParse.duplicates(entries, roster: model.db.roster.flatMap { s in
            [(first: s.first, surname: s.surname)] + (s.preferred.trimmed.isEmpty ? [] : [(first: s.preferred, surname: s.surname)])
        })
    }

    private func name(_ l: Line) -> (first: String, surname: String) {
        swap ? (l.surname.isEmpty ? l.first : l.surname, l.surname.isEmpty ? "" : l.first) : (l.first, l.surname)
    }

    private func toAdd(skipping skip: Set<Int>) -> [Student] {
        rows.filter { $0.include && !skip.contains($0.id) }.compactMap { l in
            let n = name(l)
            guard !n.first.trimmed.isEmpty else { return nil }
            var s = Student(id: "", first: n.first.trimmed, surname: n.surname.trimmed)
            s.preferred = l.details.preferred; s.birthdate = l.details.birthdate
            s.parents = l.details.parents; s.house = l.details.house
            return s
        }
    }

    var body: some View {
        // Worked out once per redraw, so a long paste stays quick.
        let skip = repeats
        let count = toAdd(skipping: skip).count
        SheetFrame(title: "Add a class list",
                   subtitle: model.classes.count > 1 ? "Students are added to \(model.className)." : "Paste names, check them, then add.",
                   width: 600,
                   dirty: !text.trimmed.isEmpty,
                   discardMessage: "The names you pasted have not been added.",
                   confirmTitle: count == 0 ? "Add students" : "Add \(count) student\(count == 1 ? "" : "s")",
                   confirmDisabled: count == 0 || !model.canWrite(.students),
                   onConfirm: { add() },
                   confirmKey: KeyboardShortcut(.return, modifiers: .command)) {
            VStack(alignment: .leading, spacing: 6) {
                FieldLabel(text: "Names", hint: "One student per line")
                TextEditor(text: $text)
                    .font(.body1)
                    .frame(minHeight: 120, maxHeight: 180)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .background(Color.fieldBG, in: RoundedRectangle(cornerRadius: Radius.field))
                    .overlay(RoundedRectangle(cornerRadius: Radius.field).stroke(Color.fieldStroke))
                    .accessibilityLabel("Names, one student per line")
                Text("Paste names from SIMON, a spreadsheet or an email, one student per line. \u{201C}Ava Adams\u{201D}, \u{201C}Adams, Ava\u{201D} and \u{201C}ADAMS Ava\u{201D} all work. To bring in birth date, parents, house and preferred name too, copy them from a spreadsheet with the heading row.")
                    .font(.label).foregroundStyle(Color.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .onChange(of: text) { reparse() }

            if rows.isEmpty && !text.trimmed.isEmpty {
                Label("No names found. If there is a heading row, it needs a First name and a Surname column, or a Name column.", systemImage: "exclamationmark.triangle")
                    .font(.label).foregroundStyle(Color.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !rows.isEmpty {
                HStack {
                    Text("Check the names").font(.hSection)
                    Spacer()
                    Toggle("Swap first name and surname", isOn: $swap)
                        .toggleStyle(.checkbox)
                        .help("Use this if the names came out the wrong way round.")
                }
                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        Color.clear.frame(width: 18, height: 1)
                        Text("First name").frame(maxWidth: .infinity, alignment: .leading)
                        Text("Surname").frame(maxWidth: .infinity, alignment: .leading)
                        Color.clear.frame(width: 120, height: 1)
                    }
                    .font(.labelSemibold).foregroundStyle(Color.ink2)
                    .padding(.bottom, 6)
                    .accessibilityHidden(true)
                    ForEach($rows) { $row in
                        let isRepeat = skip.contains(row.id)
                        let shown = "\(name(row).first) \(name(row).surname)".trimmed
                        HStack(spacing: 8) {
                            Toggle("", isOn: $row.include)
                                .toggleStyle(.checkbox).labelsHidden()
                                .disabled(isRepeat)
                                .accessibilityLabel(shown.isEmpty ? "Add this row" : "Add \(shown)")
                                .accessibilityHint(isRepeat ? "Already on the roll or listed earlier, so not added" : "")
                            TextField("First name", text: swap ? $row.surname : $row.first)
                                .textFieldStyle(.roundedBorder)
                                .accessibilityLabel("First name for \(shown.isEmpty ? "this row" : shown)")
                            TextField("Surname", text: swap ? $row.first : $row.surname)
                                .textFieldStyle(.roundedBorder)
                                .accessibilityLabel("Surname for \(shown.isEmpty ? "this row" : shown)")
                            Group {
                                if isRepeat {
                                    TagLabel(text: "Already listed", fg: Color.appAmber, bg: Color.appAmber.opacity(0.14))
                                        .help("This name is on the roll already or earlier in this list, so it is not added again")
                                } else {
                                    Color.clear
                                }
                            }
                            .frame(width: 120, alignment: .leading)
                        }
                        .padding(.vertical, 3)
                        .foregroundStyle(isRepeat || !row.include ? Color.ink2 : Color.primary)
                        if !isRepeat, !row.summary.isEmpty || !row.details.badBirthdate.isEmpty {
                            VStack(alignment: .leading, spacing: 2) {
                                if !row.summary.isEmpty { Text(row.summary).foregroundStyle(Color.ink2) }
                                if !row.details.badBirthdate.isEmpty {
                                    Label("Birth date \u{201C}\(row.details.badBirthdate)\u{201D} could not be read, so it is left empty.", systemImage: "exclamationmark.triangle")
                                        .foregroundStyle(Color.primary)
                                }
                            }
                            .font(.label)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.leading, 26).padding(.bottom, 5)
                        }
                    }
                }
                .card()
                Text("Only new students are added. Nobody on the roll is changed, even if the list has newer details, and Undo takes the whole list back.")
                    .font(.label).foregroundStyle(Color.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func reparse() {
        rows = ClassListParse.parse(text, houses: Array(Lists.houseColours.keys)).map { Line(id: $0.id, first: $0.first, surname: $0.surname, source: $0.line, details: $0) }
    }

    private func add() {
        let names = toAdd(skipping: repeats)
        guard !names.isEmpty, model.canWrite(.students) else { return }
        let ids = model.db.addStudents(names)
        if let first = ids.first { model.selectedStudent = first }
        if model.isEnabled(.students) { model.nav = .students }
        dismiss()
    }
}
