import Foundation

/// Turns a pasted class list into first names and surnames. Works with one name per line in the
/// common shapes: "Ava Adams", "Adams, Ava", "ADAMS Ava", and rows copied from a spreadsheet
/// (tab-separated cells, with or without a heading row such as "Surname  First name").
/// With a heading row, birth date, parents, house and preferred name are read too. Without one they are
/// left out, because a cell cannot be told apart for certain.
/// Line numbers, ids and year levels in their own cells are ignored. Worked out in code; no model.
enum ClassListParse {
    struct Entry: Identifiable, Equatable {
        var id: Int
        var first: String
        var surname: String
        /// The line as it was pasted, so the teacher can see where each name came from.
        var line: String
        var preferred = ""
        /// yyyy-mm-dd, or "" when there is none or it could not be read.
        var birthdate = ""
        /// A birth date that could not be read, as it was pasted, so the teacher can be told.
        var badBirthdate = ""
        var parents = ""
        var house = ""
    }

    /// `houses` are the names Holocron knows, so "deakin" is saved as "Deakin".
    static func parse(_ text: String, houses: [String] = []) -> [Entry] {
        var cols: [String: [Int]]? = nil
        var out: [Entry] = []
        for (i, cells) in table(text).enumerated() {
            guard cells.contains(where: { !$0.isEmpty }) else { continue }
            let line = cells.map(oneLine).filter { !$0.isEmpty }.joined(separator: "  ")
            // A heading row sets which cell is which, and is not a student.
            if out.isEmpty, cols == nil {
                if let found = headings(cells) { cols = found; continue }
            }
            var first = "", surname = ""
            var extra = Entry(id: i, first: "", surname: "", line: line)
            if let cols {
                // The headings say what each cell is, so nothing is guessed from here on.
                func value(_ r: String) -> String { oneLine(cols[r]?.lazy.map { cell(cells, $0) }.first { !$0.isEmpty } ?? "") }
                // With only a surname column there is no telling who is who, so nothing is read.
                guard cols["first"] != nil || cols["name"] != nil || cols["preferred"] != nil else { continue }
                extra.preferred = tidy(value("preferred"))
                if cols["name"] != nil, cols["first"] == nil || cols["surname"] == nil {
                    let whole = clean(value("name")), last = value("surname"), given = value("first")
                    // "Name" beside "Surname" is a first name, unless the surname is in it too.
                    if last.isEmpty || !Set(NameMatcher.fold(last)).isDisjoint(with: NameMatcher.fold(whole)) {
                        (first, surname) = NameMatcher.split(whole)
                        // "Name" beside "First name" can hold the surname alone.
                        if surname.isEmpty, !given.isEmpty {
                            if NameMatcher.fold(given) != NameMatcher.fold(first) { surname = first }
                            first = given
                        }
                    } else { first = whole; surname = last }
                } else {
                    first = value("first"); surname = value("surname")
                }
                if first.isEmpty { first = extra.preferred }
                if NameMatcher.fold(extra.preferred) == NameMatcher.fold(first) { extra.preferred = "" }
                let born = value("born")
                extra.birthdate = birthISO(born) ?? ""
                if extra.birthdate.isEmpty { extra.badBirthdate = born }
                extra.parents = (cols["parents"] ?? []).flatMap { cell(cells, $0).split(whereSeparator: \.isNewline).map(String.init) }.filter { !$0.isEmpty }.joined(separator: ", ")
                let house = value("house")
                extra.house = houses.first { $0.caseInsensitiveCompare(house) == .orderedSame } ?? house
            } else {
                // No heading: keep the cells that look like names.
                let names = cells.map { clean(oneLine($0)) }.filter { !$0.isEmpty && $0.contains(where: \.isLetter) && !looksLikeCode($0) }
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
            extra.first = first; extra.surname = surname
            out.append(extra)
        }
        return out
    }

    /// True when a student with the same first name and surname is already on the roll, or earlier in the list.
    static func duplicates(_ entries: [Entry], roster: [(first: String, surname: String)]) -> Set<Int> {
        func key(_ f: String, _ s: String) -> String { (NameMatcher.fold(f) + ["|"] + NameMatcher.fold(s)).joined(separator: " ") }
        var seen = Set(roster.map { key($0.first, $0.surname) })
        var dup = Set<Int>()
        for e in entries {
            var ks = [key(e.first, e.surname)]
            if !e.preferred.isEmpty { ks.append(key(e.preferred, e.surname)) }
            if ks.contains(where: seen.contains) { dup.insert(e.id) } else { seen.formUnion(ks) }
        }
        return dup
    }

    // MARK: Helpers

    private static func cell(_ cells: [String], _ i: Int) -> String { i < cells.count ? cells[i] : "" }

    /// Which cells are which, when the row is a heading row. Some headings are also names (a student called
    /// Lee Child or Emma House), so one of those alone does not make a heading row.
    private static func headings(_ cells: [String]) -> [String: [Int]]? {
        let alsoNames: Set<String> = ["child", "house", "born", "father", "mother", "carer", "parent", "guardian", "first", "last", "given", "family"]
        var found: [String: [Int]] = [:], clear = false, known = 0
        for (c, h) in cells.enumerated() {
            guard let r = role(h) else { continue }
            found[r, default: []].append(c)
            known += 1
            if !alsoNames.contains(h.lowercased()) { clear = true }
        }
        guard known > 0, clear || known >= 2 || known == cells.filter({ !$0.isEmpty }).count else { return nil }
        return found
    }

    /// A cell with a line break in it, on one line.
    private static func oneLine(_ s: String) -> String { s.split(whereSeparator: \.isNewline).joined(separator: " ") }

    private static func role(_ heading: String) -> String? {
        var h = oneLine(heading).lowercased().split(separator: " ").joined(separator: " ")
        // "Legal surname" and "Student first name" are the same as "Surname" and "First name".
        for lead in ["legal ", "student ", "student's "] where h.hasPrefix(lead) && h != "student name" { h.removeFirst(lead.count) }
        if ["first", "first name", "firstname", "given", "given name", "given names", "given name(s)", "first names", "first name(s)", "forename", "forenames", "christian name"].contains(h) { return "first" }
        if ["preferred", "preferred name", "preferred first name", "known as"].contains(h) { return "preferred" }
        if ["surname", "last", "last name", "lastname", "family", "family name", "last names"].contains(h) { return "surname" }
        if ["name", "student", "student name", "full name", "names", "child", "child name", "child's name"].contains(h) { return "name" }
        if ["birth date", "birthdate", "date of birth", "dob", "d.o.b.", "d.o.b", "born", "birthday"].contains(h) { return "born" }
        if ["house", "house name", "house group"].contains(h) { return "house" }
        if ["parent", "parents", "parent name", "parent names", "parents names", "parent/guardian", "parents/guardians", "parent 1", "parent 2",
            "parent 1 name", "parent 2 name", "mother", "father", "guardian", "guardians", "carer", "carers", "parent/carer", "parents/carers"].contains(h) { return "parents" }
        return nil
    }

    /// Lines and their cells. A spreadsheet puts quotes around a cell that holds a line break, a tab or
    /// quotes, so those stay in one cell. Empty cells are kept, so every cell stays under its heading.
    private static func table(_ text: String) -> [[String]] {
        let chars = Array(text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n"))
        let quoting = text.contains("\t")
        var rows: [[String]] = [], row: [String] = [], field = "", quoted = false, i = 0
        func done() -> String {
            field.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: "\n")
        }
        while i < chars.count {
            let ch = chars[i]
            if quoted {
                if ch == "\"" {
                    if i + 1 < chars.count, chars[i + 1] == "\"" { field.append(ch); i += 1 } else { quoted = false }
                } else { field.append(ch) }
            } else if quoting, ch == "\"", field.isEmpty, closes(chars, from: i + 1) { quoted = true }
            else if ch == "\t" { row.append(done()); field = "" }
            else if ch == "\n" { row.append(done()); field = ""; rows.append(row); row = [] }
            else { field.append(ch) }
            i += 1
        }
        row.append(done()); rows.append(row)
        return rows
    }

    /// Whether a quote opened before `start` is closed at the end of a cell, so a stray quote does not swallow the list.
    private static func closes(_ chars: [Character], from start: Int) -> Bool {
        var i = start
        while i < chars.count {
            if chars[i] == "\"" {
                if i + 1 >= chars.count || chars[i + 1] == "\t" || chars[i + 1] == "\n" { return true }
                if chars[i + 1] == "\"" { i += 1 } else { return false }
            }
            i += 1
        }
        return false
    }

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
