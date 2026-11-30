import Foundation

/// Turns a pasted class list into first names and surnames. Works with one name per line in the
/// common shapes: "Ava Adams", "Adams, Ava", "ADAMS Ava", and rows copied from a spreadsheet
/// (tab-separated cells, with or without a heading row such as "Surname  First name").
/// Line numbers, ids and year levels in their own cells are ignored. Worked out in code; no model.
enum ClassListParse {
    struct Entry: Identifiable, Equatable {
        var id: Int
        var first: String
        var surname: String
        /// The line as it was pasted, so the teacher can see where each name came from.
        var line: String
    }

    static func parse(_ text: String) -> [Entry] {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var firstCol: Int? = nil, surnameCol: Int? = nil, nameCol: Int? = nil
        var out: [Entry] = []
        for (i, raw) in lines.enumerated() {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            let cells = line.contains("\t") ? line.split(separator: "\t", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) } : [line]
            // A heading row sets which cell is which, and is not a student.
            if out.isEmpty, firstCol == nil, nameCol == nil, cells.count > 1 || isHeading(cells[0]) {
                let roles = cells.map(role)
                if roles.contains(where: { $0 != nil }) {
                    firstCol = roles.firstIndex(of: "first")
                    surnameCol = roles.firstIndex(of: "surname")
                    nameCol = roles.firstIndex(of: "name")
                    continue
                }
            }
            var first = "", surname = ""
            if let f = firstCol, let s = surnameCol {
                first = cell(cells, f); surname = cell(cells, s)
            } else if let n = nameCol {
                (first, surname) = NameMatcher.split(clean(cell(cells, n)))
            } else {
                // No heading: keep the cells that look like names.
                let names = cells.map(clean).filter { !$0.isEmpty && $0.contains(where: \.isLetter) && !looksLikeCode($0) }
                if names.count >= 2 {
                    // Two name cells copied from a spreadsheet. A shouting cell is the surname,
                    // otherwise the usual order is surname then first name.
                    let a = names[0], b = names[1]
                    if shouting(b) && !shouting(a) { first = a; surname = b } else { surname = a; first = b }
                } else if let only = names.first {
                    (first, surname) = NameMatcher.split(only)
                }
            }
            first = tidy(first); surname = tidy(surname)
            guard !first.isEmpty || !surname.isEmpty else { continue }
            if first.isEmpty { first = surname; surname = "" }
            out.append(Entry(id: i, first: first, surname: surname, line: line))
        }
        return out
    }

    /// True when a student with the same first name and surname is already on the roll, or earlier in the list.
    static func duplicates(_ entries: [Entry], roster: [(first: String, surname: String)]) -> Set<Int> {
        func key(_ f: String, _ s: String) -> String { (NameMatcher.fold(f) + ["|"] + NameMatcher.fold(s)).joined(separator: " ") }
        var seen = Set(roster.map { key($0.first, $0.surname) })
        var dup = Set<Int>()
        for e in entries {
            let k = key(e.first, e.surname)
            if seen.contains(k) { dup.insert(e.id) } else { seen.insert(k) }
        }
        return dup
    }

    // MARK: Helpers

    private static func cell(_ cells: [String], _ i: Int) -> String { i < cells.count ? cells[i] : "" }

    private static func role(_ heading: String) -> String? {
        let h = heading.lowercased().trimmingCharacters(in: .whitespaces)
        if ["first", "first name", "firstname", "given", "given name", "given names", "preferred", "preferred name"].contains(h) { return "first" }
        if ["surname", "last", "last name", "lastname", "family", "family name"].contains(h) { return "surname" }
        if ["name", "student", "student name", "full name", "names"].contains(h) { return "name" }
        return nil
    }

    private static func isHeading(_ s: String) -> Bool { role(s) != nil }

    /// Takes off list numbering such as "1.", "2)" or "3 -".
    private static func clean(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespaces)
        if let r = t.range(of: #"^\d+\s*[.)\-:]?\s+"#, options: .regularExpression) { t.removeSubrange(r) }
        return t.trimmingCharacters(in: .whitespaces)
    }

    /// Ids, year levels and class codes such as "123456", "Y6" or "6AS" are not names.
    private static func looksLikeCode(_ s: String) -> Bool {
        s.contains(where: \.isNumber)
    }

    private static func shouting(_ w: String) -> Bool {
        let letters = w.filter(\.isLetter)
        return letters.count > 1 && letters == letters.uppercased() && letters != letters.lowercased()
    }

    /// "ADAMS" becomes "Adams" and "o'brien" stays as typed apart from its first letter. Mixed case is kept.
    static func tidy(_ s: String) -> String {
        let t = s.split(whereSeparator: { $0 == " " }).joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " ,;"))
        guard shouting(t) else { return t }
        var out = ""
        var startOfWord = true
        for ch in t.lowercased() {
            out.append(startOfWord ? Character(ch.uppercased()) : ch)
            startOfWord = ch == " " || ch == "-" || ch == "'" || ch == "’"
        }
        return out
    }
}
