import Foundation

/// Date helpers. Dates are plain "yyyy-MM-dd" strings, exactly like the CSV files,
/// so they sort and compare as text. All maths is integer calendar maths (no time zones).
enum Cal {
    static let weekdayLong = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
    static let weekdayInitials = ["M", "Tu", "W", "Th", "F", "Sa", "Su"]
    static let weekdayShort = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    static let monthShort = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    static let monthLong = ["January", "February", "March", "April", "May", "June", "July",
                            "August", "September", "October", "November", "December"]

    /// Days since 1970-01-01 for a civil date.
    static func daysFromCivil(_ y0: Int, _ m: Int, _ d: Int) -> Int {
        let y = m <= 2 ? y0 - 1 : y0
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let mp = (m + 9) % 12
        let doy = (153 * mp + 2) / 5 + d - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146097 + doe - 719468
    }

    static func civilFromDays(_ z0: Int) -> (Int, Int, Int) {
        let z = z0 + 719468
        let era = (z >= 0 ? z : z - 146096) / 146097
        let doe = z - era * 146097
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
        let y = yoe + era * 400
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp < 10 ? mp + 3 : mp - 9
        return (m <= 2 ? y + 1 : y, m, d)
    }

    /// Reads "yyyy-MM-dd" straight from the UTF-8 bytes (the shape every date in the files has).
    /// Anything else falls back to the general parser below.
    static func parts(_ s: String) -> (Int, Int, Int)? {
        if let fast = s.utf8.withContiguousStorageIfAvailable({ b -> (Int, Int, Int)? in
            guard b.count >= 10, b[4] == 45, b[7] == 45 else { return nil }
            @inline(__always) func dig(_ i: Int) -> Int? { let c = Int(b[i]) - 48; return (0...9).contains(c) ? c : nil }
            guard let y0 = dig(0), let y1 = dig(1), let y2 = dig(2), let y3 = dig(3),
                  let m0 = dig(5), let m1 = dig(6), let d0 = dig(8), let d1 = dig(9) else { return nil }
            return (y0 * 1000 + y1 * 100 + y2 * 10 + y3, m0 * 10 + m1, d0 * 10 + d1)
        }), let ok = fast { return ok }
        return slowParts(s)
    }

    private static func slowParts(_ s: String) -> (Int, Int, Int)? {
        let p = s.split(separator: "-", omittingEmptySubsequences: false)
        guard p.count >= 3, let y = Int(p[0]), let m = Int(p[1]), let d = Int(p[2].prefix(2)) else { return nil }
        return (y, m, d)
    }

    /// "yyyy-MM-dd", built by hand. `String(format:)` goes through Foundation's formatter and was
    /// the slowest part of every loop that steps through days.
    static func make(_ y: Int, _ m: Int, _ d: Int) -> String {
        guard (0...9999).contains(y), (0...99).contains(m), (0...99).contains(d) else {
            return String(format: "%04d-%02d-%02d", y, m, d)
        }
        var b: [UInt8] = [0, 0, 0, 0, 45, 0, 0, 45, 0, 0]
        b[0] = UInt8(48 + y / 1000); b[1] = UInt8(48 + y / 100 % 10)
        b[2] = UInt8(48 + y / 10 % 10); b[3] = UInt8(48 + y % 10)
        b[5] = UInt8(48 + m / 10); b[6] = UInt8(48 + m % 10)
        b[8] = UInt8(48 + d / 10); b[9] = UInt8(48 + d % 10)
        return String(decoding: b, as: UTF8.self)
    }

    /// Monday on or before a date, as a day number (nil when the date cannot be read).
    static func mondayNumber(_ s: String) -> Int? {
        guard let n = dayNumber(s) else { return nil }
        return n - ((n + 3) % 7 + 7) % 7
    }

    static func dayNumber(_ s: String) -> Int? {
        guard let (y, m, d) = parts(s) else { return nil }
        return daysFromCivil(y, m, d)
    }

    static func fromDayNumber(_ n: Int) -> String {
        let (y, m, d) = civilFromDays(n)
        return make(y, m, d)
    }

    /// Today's year, month and day.
    static var todayParts: (Int, Int, Int) { parts(todayISO()) ?? (1970, 1, 1) }

    /// The longest run of days that loops over a date range will cover.
    static let maxSpan = 800

    /// Every date from `a` to `b`, counting in whole days so no date has to be read back from text each
    /// step. Empty when either date cannot be read or `b` is before `a`.
    static func dates(from a: String, through b: String, limit: Int = Cal.maxSpan) -> [String] {
        guard let first = dayNumber(a), let last = dayNumber(b), first <= last else { return [] }
        return (first...min(last, first + limit - 1)).map { fromDayNumber($0) }
    }
}

func todayISO() -> String {
    let c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
    return Cal.make(c.year ?? 1970, c.month ?? 1, c.day ?? 1)
}

func nowHHMM() -> String {
    let c = Calendar.current.dateComponents([.hour, .minute], from: Date())
    return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
}

func nowMinutes() -> Int {
    let c = Calendar.current.dateComponents([.hour, .minute], from: Date())
    return (c.hour ?? 0) * 60 + (c.minute ?? 0)
}

func addDays(_ s: String, _ n: Int) -> String {
    guard let d = Cal.dayNumber(s) else { return s }
    return Cal.fromDayNumber(d + n)
}

/// Monday = 0 ... Sunday = 6
func dayIdx(_ s: String) -> Int {
    guard let d = Cal.dayNumber(s) else { return 0 }
    return ((d + 3) % 7 + 7) % 7
}

func mondayOf(_ s: String) -> String { addDays(s, -dayIdx(s)) }

func daysBetween(_ a: String, _ b: String) -> Int {
    (Cal.dayNumber(b) ?? 0) - (Cal.dayNumber(a) ?? 0)
}

/// "13 Oct"
func shortDate(_ s: String) -> String {
    guard let (_, m, d) = Cal.parts(s), m >= 1, m <= 12 else { return "" }
    return "\(d) \(Cal.monthShort[m - 1])"
}

/// "Tuesday 13 October"
func longDate(_ s: String) -> String {
    guard let (_, m, d) = Cal.parts(s), m >= 1, m <= 12 else { return s }
    return "\(Cal.weekdayLong[dayIdx(s)]) \(d) \(Cal.monthLong[m - 1])"
}

/// "13 Oct 2026"
func dLong(_ s: String) -> String {
    guard let (y, m, d) = Cal.parts(s), m >= 1, m <= 12 else { return s }
    return "\(d) \(Cal.monthShort[m - 1]) \(y)"
}

func yearOf(_ s: String) -> Int { Cal.parts(s)?.0 ?? 0 }

/// Minutes from "HH:mm" to "HH:mm", never negative.
func mins(_ a: String, _ b: String) -> Int {
    guard let x = hm(a), let y = hm(b) else { return 0 }
    return max(0, y - x)
}

/// "HH:mm" to minutes after midnight.
func hm(_ t: String) -> Int? {
    // Fast path for "H:mm" and "HH:mm".
    if let fast = t.utf8.withContiguousStorageIfAvailable({ b -> Int? in
        guard b.count == 4 || b.count == 5 else { return nil }
        let colon = b.count - 3
        guard b[colon] == 58 else { return nil }
        var h = 0
        for i in 0..<colon { let c = Int(b[i]) - 48; guard (0...9).contains(c) else { return nil }; h = h * 10 + c }
        let m0 = Int(b[colon + 1]) - 48, m1 = Int(b[colon + 2]) - 48
        guard (0...9).contains(m0), (0...9).contains(m1) else { return nil }
        return h * 60 + m0 * 10 + m1
    }), let ok = fast { return ok }
    let p = t.split(separator: ":").compactMap { Int($0) }
    guard p.count >= 2 else { return nil }
    return p[0] * 60 + p[1]
}

/// Hours with one decimal, from minutes .
func hrs(_ m: Double) -> String {
    String(format: "%.1f", (m / 6).rounded() / 10)
}
func hrs(_ m: Int) -> String { hrs(Double(m)) }

/// A stored time as 24-hour time, such as 09:05 or 13:45. The one way times are written in Holocron.
func fmtTime(_ t: String) -> String {
    guard let v = hm(t) else { return "" }
    return String(format: "%02d:%02d", v / 60, v % 60)
}

/// A moment as 24-hour time.
func fmtTime(_ d: Date) -> String {
    let c = Calendar.current.dateComponents([.hour, .minute], from: d)
    return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
}

/// Why a gap between two periods is shown: "Eating and recess", "Eating and lunch" or just "Eating".
func breakLabel(from end: String, to next: String) -> String {
    mins(end, next) >= 15 ? (end < "12:00" ? "Eating and recess" : "Eating and lunch") : "Eating"
}

private let idDigits = Array("0123456789abcdefghijklmnopqrstuvwxyz")

/// Random short id.
func uid() -> String {
    let ms = Int(Date().timeIntervalSince1970 * 1000)
    var tail = ""
    for _ in 0..<4 { tail.append(idDigits[Int.random(in: 0..<idDigits.count)]) }
    return String(ms, radix: 36) + tail
}

/// Dates as day first (Australian), ISO, or an Excel day number. Returns nil when unsure.
func dayFirstISO(_ raw: String) -> String? {
    let v = raw.split(whereSeparator: { $0 == " " || $0 == "T" }).first.map(String.init) ?? raw
    if let n = Double(v), !v.contains("-"), !v.contains("/"), n > 20000, n < 80000 {
        // Excel counts days from 30 December 1899.
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        let base = c.date(from: DateComponents(year: 1899, month: 12, day: 30))!
        guard let d = c.date(byAdding: .day, value: Int(n), to: base) else { return nil }
        let p = c.dateComponents([.year, .month, .day], from: d)
        return Cal.make(p.year!, p.month!, p.day!)
    }
    let parts = v.split(whereSeparator: { $0 == "-" || $0 == "/" || $0 == "." }).compactMap { Int($0) }
    guard parts.count == 3 else { return nil }
    var (y, m, d) = parts[0] > 31 ? (parts[0], parts[1], parts[2]) : (parts[2], parts[1], parts[0])
    if y < 100 { y += 2000 }
    guard (1...12).contains(m), (1...31).contains(d), (1990...2100).contains(y) else { return nil }
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    guard let date = c.date(from: DateComponents(year: y, month: m, day: d)),
          c.component(.day, from: date) == d else { return nil }
    return Cal.make(y, m, d)
}

/// A birth date from a class list: 14/03/2017, 2017-03-14, 14 March 2017, 14-Mar-17 or an Excel day number.
/// Day first, never month first. Nil when it cannot be read or is not in the past.
func birthISO(_ raw: String, today: String = todayISO()) -> String? {
    let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
    var v = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    let words = v.split(whereSeparator: { " -/.,".contains($0) }).map(String.init)
    if words.count == 3, let m = months.firstIndex(where: { words[1].hasPrefix($0) }) {
        v = "\(words[0])-\(m + 1)-\(words[2])"
    }
    guard let iso = dayFirstISO(v.uppercased()), iso < today else { return nil }
    return iso
}
