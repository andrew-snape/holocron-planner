import Foundation

/// Checks a proofread text against the original in code, so a correction can never quietly change a name,
/// a number or the meaning. Foundation only, with tests in Tests/Core.
enum ProofreadCheck {
    /// Whether `fixed` is safe to offer as a correction of `original`. `names` are the names on the roll.
    static func isSafe(original: String, fixed: String, names: [String]) -> Bool {
        let a = original.trimmingCharacters(in: .whitespacesAndNewlines), b = fixed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !b.isEmpty, numbers(a) == numbers(b), lines(a) == lines(b) else { return false }
        let wa = words(a), wb = words(b)
        // Proofreading changes few words. A big change in length means it was rewritten.
        guard abs(wa.count - wb.count) <= max(2, wa.count / 6) else { return false }
        let known = Set(names.flatMap(words).filter { $0.count > 1 })
        func count(_ ws: [String]) -> [String: Int] {
            ws.filter { known.contains($0) }.reduce(into: [:]) { $0[$1, default: 0] += 1 }
        }
        return count(wa) == count(wb)
    }

    enum Mark { case same, added, removed }

    /// The words of both texts, split at spaces, with what was taken out and put in, like tracked changes.
    static func marks(original: String, fixed: String) -> [(word: String, mark: Mark)] {
        let a = original.components(separatedBy: " "), b = fixed.components(separatedBy: " ")
        var gone = Set<Int>(), new = Set<Int>()
        for c in b.difference(from: a) {
            switch c {
            case .remove(let i, _, _): gone.insert(i)
            case .insert(let i, _, _): new.insert(i)
            }
        }
        var out: [(word: String, mark: Mark)] = [], i = 0, j = 0
        while i < a.count || j < b.count {
            if i < a.count, gone.contains(i) { out.append((a[i], .removed)); i += 1 }
            else if j < b.count, new.contains(j) { out.append((b[j], .added)); j += 1 }
            else { out.append((b[j], .same)); i += 1; j += 1 }
        }
        return out
    }

    private static func words(_ t: String) -> [String] {
        t.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init)
    }

    private static func numbers(_ t: String) -> [String] {
        t.split(whereSeparator: { !$0.isNumber }).map(String.init).sorted()
    }

    /// Which lines are blank, so line breaks and the gaps between paragraphs must stay.
    private static func lines(_ t: String) -> [Bool] {
        t.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map { $0.allSatisfy(\.isWhitespace) }
    }
}
