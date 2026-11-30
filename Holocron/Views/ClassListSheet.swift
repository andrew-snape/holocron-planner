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
    }

    /// Rows that are on the roll already, or listed twice. They start unticked.
    private var repeats: Set<Int> {
        let entries = rows.map { ClassListParse.Entry(id: $0.id, first: name($0).first, surname: name($0).surname, line: $0.source) }
        return ClassListParse.duplicates(entries, roster: model.db.roster.map { (first: $0.first, surname: $0.surname) })
    }

    private func name(_ l: Line) -> (first: String, surname: String) {
        swap ? (l.surname.isEmpty ? l.first : l.surname, l.surname.isEmpty ? "" : l.first) : (l.first, l.surname)
    }

    private func toAdd(skipping skip: Set<Int>) -> [(first: String, surname: String)] {
        rows.filter { $0.include && !skip.contains($0.id) }.map(name)
            .filter { !$0.first.trimmed.isEmpty }
            .map { (first: $0.first.trimmed, surname: $0.surname.trimmed) }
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
                Text("Paste names from Compass, a spreadsheet or an email, one student per line. \u{201C}Ava Adams\u{201D}, \u{201C}Adams, Ava\u{201D} and \u{201C}ADAMS Ava\u{201D} all work.")
                    .font(.label).foregroundStyle(Color.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .onChange(of: text) { reparse() }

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
                    }
                }
                .card()
                Text("Only new students are added. Nobody on the roll is changed, and Undo takes the whole list back.")
                    .font(.label).foregroundStyle(Color.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func reparse() {
        rows = ClassListParse.parse(text).map { Line(id: $0.id, first: $0.first, surname: $0.surname, source: $0.line) }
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
