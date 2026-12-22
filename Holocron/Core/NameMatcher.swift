import Foundation

/// Folding and splitting names. Matching names to the roll is in ResultsImport.swift.
enum NameMatcher {
    static func fold(_ s: String) -> [String] {
        let folded = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_AU"))
            .lowercased()
        return String(folded.map { $0.isLetter ? $0 : " " }).split(separator: " ").map(String.init)
    }

    /// Splits a single name column into first name and surname. Exports often write the surname
    /// in capitals first ("ADAMS Ava") or with a comma ("Adams, Ava").
    static func split(_ full: String) -> (first: String, surname: String) {
        if let comma = full.firstIndex(of: ",") {
            return (String(full[full.index(after: comma)...]).trimmingCharacters(in: .whitespaces),
                    String(full[..<comma]).trimmingCharacters(in: .whitespaces))
        }
        let words = full.split(separator: " ").map(String.init)
        func shouting(_ w: String) -> Bool {
            let letters = w.filter(\.isLetter)
            return letters.count > 1 && letters == letters.uppercased() && letters != letters.lowercased()
        }
        let caps = words.filter(shouting)
        if !caps.isEmpty && caps.count < words.count {
            return (words.filter { !shouting($0) }.joined(separator: " "), caps.joined(separator: " "))
        }
        guard words.count > 1 else { return (full, "") }
        return (words.dropLast().joined(separator: " "), words.last!)
    }
}
