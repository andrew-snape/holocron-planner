import Foundation

/// Reads and writes the CSV files in the data folder.
///
/// Safety rules:
///  - A file that does not exist yet is created blank.
///  - A file that exists but cannot be read is marked unsafe, and nothing will overwrite it.
///  - Writes are atomic (temp file, then replace), so a crash cannot truncate real data.
struct DataFolder {
    /// The class folder: students, the class's timetable and lessons, photos and personal settings.
    var url: URL
    /// The school folder, shared by every class: bell times, subjects, terms and non-teaching days
    /// (`TableName.isSchool`). When nil, everything lives in `url`. The name is kept from when this
    /// was the planner folder, so the saved setting (`plannerFolderPath`) still works.
    var plannerURL: URL? = nil
    /// Left from the private Devotion setting. It no longer changes where a file is kept, because
    /// Devotion and quotes are always in the class folder now.
    var privateTables: Set<TableName> = []

    enum ReadResult {
        case ok(header: [String], rows: [Row])
        case missing
        case failed(String)
    }

    /// The folder that holds a table.
    func root(for t: TableName) -> URL {
        t.isSchool ? (plannerURL ?? url) : url
    }

    /// The tables a folder from before classes still keeps in its separate planner folder, which this
    /// version would look for in the class folder instead. While any is found, nothing is read or
    /// written, so no blank file is made in place of a real one. Run `scripts/one-folder.sh` first.
    func oldLayoutTables(fm: FileManager = .default) -> [TableName] {
        guard let p = plannerURL, DataFolder.isDirectory(p),
              p.standardizedFileURL.path != url.standardizedFileURL.path else { return [] }
        return TableName.allCases.filter { t in
            guard t.isPlanner && !t.isSchool else { return false }
            return fm.fileExists(atPath: p.appendingPathComponent(t.rawValue + ".csv").path)
                || fm.fileExists(atPath: p.appendingPathComponent("." + t.rawValue + ".csv.icloud").path)
        }
    }

    func fileURL(_ t: TableName) -> URL {
        root(for: t).appendingPathComponent(t.rawValue + ".csv")
    }

    static func isDirectory(_ u: URL) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: u.path, isDirectory: &isDir) && isDir.boolValue
    }

    var plannerExists: Bool { plannerURL.map { DataFolder.isDirectory($0) } ?? true }
    var studentExists: Bool { DataFolder.isDirectory(url) }

    var photosURL: URL { url.appendingPathComponent("photos", isDirectory: true) }

    /// Interview recordings. Private to the student folder, never shared with the planner.
    var recordingsURL: URL { url.appendingPathComponent("recordings", isDirectory: true) }

    /// Where a recording goes when its interview is removed. Nothing is deleted, so it is moved here.
    var removedRecordingsURL: URL { recordingsURL.appendingPathComponent("removed", isDirectory: true) }

    /// Photos and scans of students' work, by year. Private to the student folder, never shared with the planner.
    var workURL: URL { url.appendingPathComponent("work", isDirectory: true) }

    /// Where a work file goes when its last row is removed. Nothing is deleted, so it is moved here.
    var removedWorkURL: URL { workURL.appendingPathComponent("removed", isDirectory: true) }

    /// The image file of a work row, in work/<year of added>/<file>, or nil when the row has no safe file name.
    func workFileURL(for row: Row) -> URL? {
        let name = row.s("file")
        guard WorkFiles.isSafeFileName(name) else { return nil }
        return workURL.appendingPathComponent(WorkFiles.yearFolder(added: row.s("added")), isDirectory: true)
            .appendingPathComponent(name)
    }

    func exists() -> Bool { studentExists && plannerExists }

    func ensureExists() throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: photosURL, withIntermediateDirectories: true)
    }

    func read(_ t: TableName) -> ReadResult {
        let f = fileURL(t)
        if !FileManager.default.fileExists(atPath: f.path) {
            #if canImport(Darwin)
            // An iCloud file that has not been downloaded yet shows up as ".name.csv.icloud".
            let placeholder = root(for: t).appendingPathComponent("." + t.rawValue + ".csv.icloud")
            if FileManager.default.fileExists(atPath: placeholder.path) {
                try? FileManager.default.startDownloadingUbiquitousItem(at: f)
                return .failed("\(t.rawValue).csv is still downloading from iCloud")
            }
            #endif
            return .missing
        }
        return readFile(f, table: t)
    }

    /// Reads a CSV file as the table `t`, with the same checks as `read`. Also used for copies that iCloud made.
    func readFile(_ f: URL, table t: TableName) -> ReadResult {
        do {
            let data = try Data(contentsOf: f)
            // UTF-16 exports are not plain text here, and would be rewritten as garbage, so they are left alone.
            if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) {
                return .failed("\(t.rawValue).csv is saved as UTF-16. Save it again as CSV (UTF-8), then press Shift+Cmd+R")
            }
            guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
                return .failed("\(t.rawValue).csv is not text")
            }
            let p = CSV.parse(text)
            // Rows with none of the columns Holocron knows (a CR-only or otherwise wrong file) are not read,
            // so the next save cannot rewrite them.
            let known = Set(t.header.map { $0.lowercased() })
            if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               !p.header.contains(where: { known.contains($0.trimmingCharacters(in: .whitespaces).lowercased()) }) {
                return .failed("\(t.rawValue).csv does not have the columns Holocron expects, so it was not changed")
            }
            return .ok(header: p.header, rows: p.rows)
        } catch {
            return .failed("\(t.rawValue).csv could not be read")
        }
    }

    func write(_ t: TableName, header: [String], rows: [Row]) throws {
        try CSV.writeData(header: header, rows: rows).write(to: fileURL(t), options: .atomic)
    }

    /// Modification time and size of a table's file, or nil when it is not there. The app uses this
    /// to skip re-reading files that have not changed since it last read or wrote them.
    struct Signature: Equatable {
        var modified: Date
        var size: Int
    }

    func signature(_ t: TableName) -> Signature? {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey]
        guard let v = try? fileURL(t).resourceValues(forKeys: keys),
              let d = v.contentModificationDate, let n = v.fileSize else { return nil }
        return Signature(modified: d, size: n)
    }

    func photoURL(_ studentID: String) -> URL {
        photosURL.appendingPathComponent(studentID + ".jpg")
    }

    /// The standard place: iCloud Drive / Holocron / data
    static func defaultURL() -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs/Holocron/data", isDirectory: true)
    }
}
