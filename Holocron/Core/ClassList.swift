import Foundation

/// One class Holocron knows about: a name such as "6AS" and the folder that holds its files.
struct ClassEntry: Codable, Equatable, Identifiable, Hashable {
    var name: String
    var path: String

    var id: String { path }
    var url: URL { URL(fileURLWithPath: path, isDirectory: true) }
}

/// The classes kept on this Mac, in the order the teacher chose. Saved in UserDefaults as a name and a
/// folder path for each, never anything from the files. The open class is still `dataFolderPath`.
enum ClassList {
    static let key = "classList"

    static func load(_ d: UserDefaults = .standard) -> [ClassEntry] {
        guard let data = d.data(forKey: key),
              let list = try? JSONDecoder().decode([ClassEntry].self, from: data) else { return [] }
        return list.filter { !$0.path.isEmpty }
    }

    static func save(_ list: [ClassEntry], _ d: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(list) { d.set(data, forKey: key) }
    }

    static func samePath(_ a: URL, _ b: URL) -> Bool {
        a.resolvingSymlinksInPath().standardizedFileURL.path == b.resolvingSymlinksInPath().standardizedFileURL.path
    }

    /// The list with the open folder in it. The first time, the open folder becomes the first class.
    static func including(_ current: URL, in list: [ClassEntry]) -> [ClassEntry] {
        if list.contains(where: { samePath($0.url, current) }) { return list }
        return list + [ClassEntry(name: uniqueName(defaultName(for: current), in: list), path: current.path)]
    }

    /// A name from the folder: "6AS 2026" for ".../6AS 2026/Holocron", or the folder's own name.
    static func defaultName(for url: URL) -> String {
        let own = url.lastPathComponent
        let generic = ["holocron", "data", "students", "student folder", "class"]
        if generic.contains(own.lowercased()) {
            let parent = url.deletingLastPathComponent().lastPathComponent
            if !parent.isEmpty, parent != "/" { return parent }
        }
        return own.isEmpty ? "Class" : own
    }

    static func uniqueName(_ base: String, in list: [ClassEntry]) -> String {
        let taken = Set(list.map { $0.name.lowercased() })
        var name = base.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { name = "Class" }
        if !taken.contains(name.lowercased()) { return name }
        var n = 2
        while taken.contains("\(name) \(n)".lowercased()) { n += 1 }
        return "\(name) \(n)"
    }

    /// Why a folder cannot be added as a class, or nil when it can. Each class needs its own
    /// Holocron archive (kept beside its folder), so two classes never share one.
    static func problemAdding(_ url: URL, name: String, to list: [ClassEntry], school: URL?) -> String? {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty { return "Give the class a name." }
        if list.contains(where: { $0.name.lowercased() == clean.lowercased() }) { return "There is already a class called \(clean)." }
        if let c = list.first(where: { samePath($0.url, url) }) { return "That folder is already the class \(c.name)." }
        if let s = school, samePath(s, url) { return "That is the school folder. Choose a folder for the class itself." }
        let archive = url.deletingLastPathComponent()
        if let c = list.first(where: { samePath($0.url.deletingLastPathComponent(), archive) }) {
            return "That folder sits beside \(c.name)'s folder, so they would share one Holocron archive. Put each class in a folder of its own, for example \"5B 2026/Holocron\"."
        }
        if list.contains(where: { url.standardizedFileURL.path.hasPrefix($0.url.standardizedFileURL.path + "/") }) {
            return "That folder is inside another class's folder. Choose a folder of its own."
        }
        return nil
    }
}

// MARK: - The school folder

/// Sets up a school folder for bell times, subjects, terms and non-teaching days, so every class
/// shares them. Files are copied and checked first; the class folder's own copies are moved into its
/// Holocron archive only once the school folder is in use. Nothing is ever deleted.
enum SchoolFolder {
    enum Failure: Error, Equatable {
        case waiting(String)
        case unreadable(String)
        case copyFailed(String)
        case moveFailed(String)
    }

    struct Copied: Equatable {
        /// Files copied into the school folder by this run. Only these are ever removed on a roll back.
        var created: [URL]
        /// School files already in the school folder, which were kept as they are.
        var kept: [TableName]
    }

    static var tables: [TableName] { TableName.allCases.filter { $0.isSchool } }

    /// Step one: copies each school table from the class folder into `school`, unless the school folder
    /// already has it. Every copy is checked for size and row count. On a problem, the copies made by
    /// this run are removed and nothing else has changed.
    static func copyIn(from classURL: URL, to school: URL, fm: FileManager = .default) -> Result<Copied, Failure> {
        do { try fm.createDirectory(at: school, withIntermediateDirectories: true) } catch {
            return .failure(.copyFailed("the school folder could not be made"))
        }
        // Wait for iCloud before copying anything.
        for t in tables {
            let name = t.rawValue + ".csv"
            for dir in [classURL, school] where fm.fileExists(atPath: dir.appendingPathComponent("." + name + ".icloud").path) {
                try? fm.startDownloadingUbiquitousItem(at: dir.appendingPathComponent(name))
                return .failure(.waiting(name))
            }
        }
        var created: [URL] = []
        var kept: [TableName] = []
        func undo() { for u in created { try? fm.removeItem(at: u) } }
        for t in tables {
            let name = t.rawValue + ".csv"
            let src = classURL.appendingPathComponent(name)
            let dst = school.appendingPathComponent(name)
            if fm.fileExists(atPath: dst.path) {
                guard case .ok = DataFolder(url: school).readFile(dst, table: t) else { undo(); return .failure(.unreadable(name)) }
                kept.append(t)
                continue
            }
            guard fm.fileExists(atPath: src.path) else { continue }
            guard case .ok = DataFolder(url: classURL).readFile(src, table: t) else { undo(); return .failure(.unreadable(name)) }
            do { try fm.copyItem(at: src, to: dst) } catch { undo(); return .failure(.copyFailed(name)) }
            created.append(dst)
            guard ArchivePlan.sameSize(src, dst, fm), ArchivePlan.rowCount(src) == ArchivePlan.rowCount(dst) else {
                undo(); return .failure(.copyFailed(name))
            }
        }
        return .success(Copied(created: created, kept: kept))
    }

    /// Takes back what `copyIn` made.
    static func removeCopies(_ c: Copied, fm: FileManager = .default) {
        for u in c.created { try? fm.removeItem(at: u) }
    }

    /// Step two, once the school folder is in use: moves the class folder's own copies of the school
    /// tables into "Holocron archive/Before school folder <time>", so they cannot be mistaken for the
    /// real ones. If a move fails, the files already moved are put back. Returns the archive folder,
    /// or nil when there was nothing to move.
    static func moveClassCopies(in classURL: URL, archiveRoot: URL, now: Date = Date(), calendar: Calendar = .current,
                                fm: FileManager = .default) -> Result<URL?, Failure> {
        let found = tables.map { classURL.appendingPathComponent($0.rawValue + ".csv") }.filter { fm.fileExists(atPath: $0.path) }
        guard !found.isEmpty else { return .success(nil) }
        let dir = StartOverPlan.uniqueFolder(in: archiveRoot, named: "Before school folder " + StartOverPlan.stamp(now, calendar), fm: fm)
        do { try fm.createDirectory(at: dir, withIntermediateDirectories: true) } catch {
            return .failure(.moveFailed("Holocron archive"))
        }
        var moved: [(URL, URL)] = []
        for f in found {
            let dst = dir.appendingPathComponent(f.lastPathComponent)
            do { try fm.moveItem(at: f, to: dst); moved.append((f, dst)) } catch {
                for (a, b) in moved.reversed() { try? fm.moveItem(at: b, to: a) }
                try? fm.removeItem(at: dir)
                return .failure(.moveFailed(f.lastPathComponent))
            }
        }
        return .success(dir)
    }
}

// MARK: - Subjects and periods a class uses that the shared lists no longer have

/// After a subject is renamed or removed in one class, the other classes still use the old name,
/// because Holocron never writes into a class that is not open. This finds them, so the teacher can
/// match each one to a subject in the list.
struct ScheduleGaps: Equatable {
    var subjects: [String]
    var periods: [Int]

    var isEmpty: Bool { subjects.isEmpty && periods.isEmpty }

    /// Looks through the timetable, one-off changes and lessons.
    static func find(subjects known: Set<String>, periods knownPeriods: Set<Int>,
                     timetable: [Row], dayplan: [Row], lessons: [Row]) -> ScheduleGaps {
        var missing = Set<String>()
        var missingPeriods = Set<Int>()
        for r in timetable + dayplan + lessons {
            let s = r.s("subject")
            if !s.isEmpty, !known.contains(s) { missing.insert(s) }
        }
        for r in timetable + dayplan {
            if let p = Int(r.s("period").trimmingCharacters(in: .whitespaces)), !knownPeriods.contains(p) { missingPeriods.insert(p) }
        }
        return ScheduleGaps(subjects: missing.sorted(), periods: missingPeriods.sorted())
    }

    /// The other classes that use a subject in their timetable, one-off changes or lessons. Their files
    /// are only read, never changed. A class whose files cannot be read is left out.
    static func classesUsing(subject: String, in others: [ClassEntry]) -> [String] {
        others.filter { c in
            let f = DataFolder(url: c.url)
            return [TableName.timetable, .dayplan, .lessons].contains { t in
                if case .ok(_, let rows) = f.read(t) { return rows.contains { $0.s("subject") == subject } }
                return false
            }
        }.map { $0.name }
    }

    /// The other classes whose timetable or one-off changes use a period number.
    static func classesUsing(period: Int, in others: [ClassEntry]) -> [String] {
        others.filter { c in
            let f = DataFolder(url: c.url)
            return [TableName.timetable, .dayplan].contains { t in
                if case .ok(_, let rows) = f.read(t) { return rows.contains { Int($0.s("period")) == period } }
                return false
            }
        }.map { $0.name }
    }
}
