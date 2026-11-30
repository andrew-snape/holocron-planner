// Moves Holocron from two folders (student folder plus a separate planner folder) to one folder.
// Run it through scripts/one-folder.sh, which compiles it with Holocron's own CSV reader.
//
// What it does, in order:
//  1. Stops if Holocron is open, if a file is still downloading from iCloud, or if anything looks wrong.
//  2. Copies every CSV it will touch into "Holocron archive/Before one folder <time>" and checks each copy.
//     With --to, it copies the whole student folder to the new place instead and leaves the old one alone.
//  3. Copies the planner tables into the student folder, using the copy Holocron reads today.
//  4. Joins lessonsprivate.csv into lessons.csv, then moves lessonsprivate.csv into the archive.
//  5. Takes the private subject and private Devotion settings out of settings.csv.
//  6. Checks the row counts, and puts everything back if any check fails.
//  7. Tells Holocron to stop using the planner folder (and to use the new folder with --to).
// Nothing is deleted. The planner folder itself is never changed.

import Foundation
import CryptoKit

let bundleID = "au.holocron.planner"
let fm = FileManager.default

// MARK: - Arguments

var apply = false
var studentArg: String?
var plannerArg: String?
var toArg: String?
var it = CommandLine.arguments.dropFirst().makeIterator()
while let a = it.next() {
    switch a {
    case "--apply": apply = true
    case "--allow-left-out": break
    case "--student": studentArg = it.next()
    case "--planner": plannerArg = it.next()
    case "--to": toArg = it.next()
    case "-h", "--help":
        print("""
        Usage: scripts/one-folder.sh [--to NEW_FOLDER] [--apply]

          With no options it only reports what it would do.
          --apply        Make the changes.
          --allow-left-out
                         Go on when some hidden lesson rows (not shown in Holocron today) clash with a
                         shown lesson. They are saved in the backup as lessons-left-out.csv.
          --to PATH      Put the one folder somewhere new (an empty or missing folder). The old student
                         folder is copied there and left as it was.
          --student PATH, --planner PATH
                         Use these folders instead of the ones Holocron has saved. Holocron's saved
                         settings are then left alone (used for testing).
        """)
        exit(0)
    default:
        fail("Unknown option \(a). Try --help.")
    }
}

func fail(_ s: String) -> Never {
    FileHandle.standardError.write(("Stopped: " + s + "\n").data(using: .utf8)!)
    exit(1)
}

func say(_ s: String) { print(s) }

func defaultsRead(_ key: String) -> String? {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
    p.arguments = ["read", bundleID, key]
    let out = Pipe()
    p.standardOutput = out
    p.standardError = Pipe()
    try? p.run()
    p.waitUntilExit()
    guard p.terminationStatus == 0 else { return nil }
    let s = String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
        .trimmingCharacters(in: .whitespacesAndNewlines)
    return (s?.isEmpty ?? true) ? nil : s
}

func defaultsRun(_ args: [String]) -> Bool {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
    p.arguments = args
    try? p.run()
    p.waitUntilExit()
    return p.terminationStatus == 0
}

let usingSaved = studentArg == nil && plannerArg == nil
guard let studentPath = studentArg ?? defaultsRead("dataFolderPath") else {
    fail("Holocron has no student folder saved. Open Holocron once, or pass --student.")
}
guard let plannerPath = plannerArg ?? defaultsRead("plannerFolderPath") else {
    say("Holocron already uses one folder: \(studentPath)")
    say("Nothing to do.")
    exit(0)
}
let oldStudent = URL(fileURLWithPath: studentPath, isDirectory: true).resolvingSymlinksInPath()
let planner = URL(fileURLWithPath: plannerPath, isDirectory: true).resolvingSymlinksInPath()
/// The new folder may not exist yet, so its nearest existing parent is resolved and the rest added back.
let target: URL? = toArg.map { raw in
    var u = URL(fileURLWithPath: (raw as NSString).expandingTildeInPath, isDirectory: true).standardizedFileURL
    var tail: [String] = []
    while !fm.fileExists(atPath: u.path), u.path != "/" { tail.insert(u.lastPathComponent, at: 0); u.deleteLastPathComponent() }
    u = u.resolvingSymlinksInPath()
    for c in tail { u.appendPathComponent(c, isDirectory: true) }
    return u
}

// MARK: - Checks before anything happens

func isDir(_ u: URL) -> Bool {
    var d: ObjCBool = false
    return fm.fileExists(atPath: u.path, isDirectory: &d) && d.boolValue
}

if usingSaved {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
    p.arguments = ["-x", "Holocron"]
    p.standardOutput = Pipe()
    try? p.run()
    p.waitUntilExit()
    if p.terminationStatus == 0 { fail("Holocron is open. Quit it (Cmd+Q) and run this again.") }
}
guard isDir(oldStudent) else { fail("The student folder was not found: \(oldStudent.path)") }
guard isDir(planner) else { fail("The planner folder was not found: \(planner.path)") }
if planner == oldStudent { fail("The planner folder and the student folder are the same folder.") }
if let t = target {
    if t == oldStudent || t == planner { fail("--to must be a new folder, not the student or planner folder.") }
    if t.path.hasPrefix(oldStudent.path + "/") || t.path.hasPrefix(planner.path + "/") {
        fail("--to must not be inside the student or planner folder.")
    }
    if isDir(t), let items = try? fm.contentsOfDirectory(atPath: t.path), items.contains(where: { $0 != ".DS_Store" }) {
        fail("--to must be empty or not exist yet: \(t.path)")
    }
}

/// Files iCloud has not downloaded yet show up as ".name.icloud". Copying around them would lose them.
func placeholders(in dir: URL) -> [String] {
    guard let e = fm.enumerator(atPath: dir.path) else { return [] }
    var out: [String] = []
    while let f = e.nextObject() as? String {
        let name = (f as NSString).lastPathComponent
        if name.hasPrefix("."), name.hasSuffix(".icloud") { out.append(f) }
    }
    return out
}
let waiting = placeholders(in: oldStudent) + placeholders(in: planner)
if !waiting.isEmpty {
    fail("These files are still in iCloud and not on this Mac:\n  " + waiting.joined(separator: "\n  ")
         + "\nIn Finder, right-click each folder and choose Download Now, then run this again.")
}

// MARK: - Reading and writing

struct Table { var header: [String]; var rows: [Row] }

/// Reads a CSV with the same checks as Holocron's DataFolder.readFile: no UTF-16, text only, and at least
/// one column Holocron knows. Returns nil when Holocron would refuse the file too.
func readTable(_ u: URL, as t: TableName? = nil) -> Table? {
    guard let d = try? Data(contentsOf: u) else { return nil }
    if d.starts(with: [0xFF, 0xFE]) || d.starts(with: [0xFE, 0xFF]) { return nil }
    guard let text = String(data: d, encoding: .utf8) ?? String(data: d, encoding: .isoLatin1) else { return nil }
    let p = CSV.parse(text)
    let table = t ?? TableName(rawValue: u.deletingPathExtension().lastPathComponent)
    if let table, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        let known = Set(table.header.map { $0.lowercased() })
        if !p.header.contains(where: { known.contains($0.trimmingCharacters(in: .whitespaces).lowercased()) }) { return nil }
    }
    return Table(header: p.header, rows: p.rows)
}

/// Reads a table that must be readable if it is there. Missing gives nil; there but unreadable stops the script.
func mustRead(_ u: URL, as t: TableName? = nil) -> Table? {
    guard fm.fileExists(atPath: u.path) else { return nil }
    guard let tbl = readTable(u, as: t) else {
        fail("\(u.path) could not be read the way Holocron reads it (UTF-16, not text, or unknown columns). Fix it in Holocron first.")
    }
    return tbl
}

/// SHA-256 of a file, or nil when it cannot be read.
func shaOrNil(_ u: URL) -> String? {
    guard let d = try? Data(contentsOf: u) else { return nil }
    return SHA256.hash(data: d).map { String(format: "%02x", $0) }.joined()
}

/// SHA-256 of a file. Used before anything changes: a file that cannot be read stops the script,
/// so two unreadable files never count as the same.
func sha(_ u: URL) -> String {
    guard let h = shaOrNil(u) else { fail("Could not read \(u.path).") }
    return h
}

/// True when both files can be read and match. Used once changes have started, so a failure rolls back.
func matches(_ a: URL, _ b: URL) -> Bool {
    guard let x = shaOrNil(a), let y = shaOrNil(b) else { return false }
    return x == y
}

func csv(_ t: TableName, in dir: URL) -> URL { dir.appendingPathComponent(t.rawValue + ".csv") }

/// A header that keeps every column either file has, in the file's own order first.
func joinHeader(_ a: [String], _ b: [String]) -> [String] {
    a + b.filter { !a.contains($0) }
}

// MARK: - Settings Holocron reads today

let settings = mustRead(csv(.settings, in: oldStudent))
// The same rule as Database.privacy(from:): any row whose value is "on" in any case.
var privateDevotion = false
var privateSubjects = Set<String>()
for r in settings?.rows ?? [] where r.s("value").lowercased() == "on" {
    let k = r.s("key")
    if k == "private_devotion" { privateDevotion = true }
    else if k.hasPrefix("private_subject_") { privateSubjects.insert(String(k.dropFirst("private_subject_".count))) }
}

// MARK: - Work out the plan

/// What happens to one planner table.
enum Step {
    case copy            // only in the planner folder: copy it in
    case same            // the same file in both folders: nothing to do
    case usePlanner      // both, different: Holocron reads the planner copy, so it replaces the student copy
    case keepStudent     // both, different: Holocron reads the student copy (private Devotion), so it stays
    case none            // in neither folder: Holocron makes a blank one
}

let plannerTables = TableName.allCases.filter { $0.isPlanner && $0 != .lessons }
var steps: [(TableName, Step)] = []
for t in plannerTables {
    let p = csv(t, in: planner), s = csv(t, in: oldStudent)
    let inP = fm.fileExists(atPath: p.path), inS = fm.fileExists(atPath: s.path)
    let readsStudent = privateDevotion && (t == .devotion || t == .quotes)
    switch (inP, inS) {
    case (false, false): steps.append((t, .none))
    case (true, false): steps.append((t, readsStudent ? .none : .copy))
    case (false, true): steps.append((t, .same))
    case (true, true):
        if sha(p) == sha(s) { steps.append((t, .same)) }
        else { steps.append((t, readsStudent ? .keepStudent : .usePlanner)) }
    }
}

// Lessons: what Holocron shows today is lessons.csv for subjects that are not private, plus
// lessonsprivate.csv for subjects that are. Rows each file holds for the other's subjects are hidden.
// The joined file keeps everything shown, then any hidden row whose date and period is still free.
let sharedLessons = mustRead(csv(.lessons, in: planner)) ?? Table(header: TableName.lessons.header, rows: [])
let privatePath = csv(.lessonsprivate, in: oldStudent)
let privateLessons = mustRead(privatePath, as: .lessons) ?? Table(header: TableName.lessons.header, rows: [])
// Every planner table that will be copied must be readable too, or Holocron would refuse it after the move.
for t in TableName.allCases where t.isPlanner {
    _ = mustRead(csv(t, in: planner))
    _ = mustRead(csv(t, in: oldStudent))
}
let staleStudentLessons = fm.fileExists(atPath: csv(.lessons, in: oldStudent).path)
if staleStudentLessons, !fm.fileExists(atPath: privatePath.path),
   !fm.fileExists(atPath: csv(.lessons, in: planner).path) || sha(csv(.lessons, in: oldStudent)) != sha(csv(.lessons, in: planner)) {
    fail("The student folder already has its own lessons.csv and no lessonsprivate.csv, so this may have been run before. "
         + "Check which lessons.csv is right before going on.")
}

func key(_ r: Row) -> String { r.s("date").prefix(10) + "|" + r.s("period") }

let shownShared = sharedLessons.rows.filter { !privateSubjects.contains($0.s("subject")) }
let shownPrivate = privateLessons.rows.filter { privateSubjects.contains($0.s("subject")) }
let hiddenRows = sharedLessons.rows.filter { privateSubjects.contains($0.s("subject")) }
    + privateLessons.rows.filter { !privateSubjects.contains($0.s("subject")) }

var joined: [Row] = []
var taken = Set<String>()
var clashes: [String] = []
for r in shownShared + shownPrivate {
    if taken.insert(key(r)).inserted { joined.append(r) } else { clashes.append(key(r)) }
}
if !clashes.isEmpty {
    fail("Two lessons shown in Holocron share a date and period, so they cannot be joined safely: "
         + clashes.prefix(10).joined(separator: ", ") + ". Fix them in Holocron first.")
}
var hiddenKept = 0, hiddenSame = 0, hiddenDropped = 0
let lessonsHeader = joinHeader(joinHeader(TableName.lessons.header, sharedLessons.header), privateLessons.header)
/// Two rows are the same lesson when every column reads the same, with a missing column read as empty.
func sameRow(_ a: Row, _ b: Row) -> Bool { lessonsHeader.allSatisfy { a.s($0) == b.s($0) } }
var byKey = Dictionary(joined.map { (key($0), $0) }, uniquingKeysWith: { a, _ in a })
var leftOut: [Row] = []
for r in hiddenRows {
    if let shown = byKey[key(r)] {
        if sameRow(shown, r) { hiddenSame += 1 } else { hiddenDropped += 1; leftOut.append(r) }
    } else {
        taken.insert(key(r)); byKey[key(r)] = r
        joined.append(r); hiddenKept += 1
    }
}
joined.sort { ($0.s("date"), Int($0.s("period")) ?? 0) < ($1.s("date"), Int($1.s("period")) ?? 0) }

let settingsOut: Table? = settings.map { s in
    Table(header: s.header, rows: s.rows.filter { r in
        let k = r.s("key")
        return !(k == "private_devotion" || k.hasPrefix("private_subject_"))
    })
}
let settingsDropped = (settings?.rows.count ?? 0) - (settingsOut?.rows.count ?? 0)

// MARK: - Report

let home = target ?? oldStudent
say("Holocron: move to one folder" + (apply ? "" : "  (report only, nothing changed)"))
say("")
say("Student folder: \(oldStudent.path)")
say("Planner folder: \(planner.path)  (left as it is)")
say("One folder:     \(home.path)" + (target == nil ? "  (the student folder)" : "  (new, the old student folder is left as it is)"))
say("")
say("Planner files:")
for (t, s) in steps {
    let name = (t.rawValue + ".csv").padding(toLength: 18, withPad: " ", startingAt: 0)
    switch s {
    case .copy: say("  \(name) copy in from the planner folder")
    case .same: say("  \(name) already in the student folder, same file")
    case .usePlanner: say("  \(name) both folders differ. Holocron reads the planner copy, so it replaces the student copy (backed up)")
    case .keepStudent: say("  \(name) both folders differ. Holocron reads the student copy (private Devotion), so it stays")
    case .none: say("  \(name) not in either folder. Holocron will start a blank one")
    }
}
say("")
say("Lessons:")
say("  lessons.csv in the planner folder: \(sharedLessons.rows.count) rows, \(shownShared.count) shown in Holocron")
say("  lessonsprivate.csv: \(privateLessons.rows.count) rows, \(shownPrivate.count) shown in Holocron")
say("  Private subjects: " + (privateSubjects.isEmpty ? "none" : privateSubjects.sorted().joined(separator: ", ")))
say("  Hidden rows: \(hiddenRows.count). Same as a shown lesson: \(hiddenSame). Kept because the date and period were free: \(hiddenKept). Left out because a shown lesson differs: \(hiddenDropped)")
if hiddenDropped > 0 {
    say("  The left-out rows are not shown in Holocron today. They are saved as lessons-left-out.csv in the backup folder.")
    if apply && !CommandLine.arguments.contains("--allow-left-out") {
        fail("\(hiddenDropped) hidden lesson rows would be left out of lessons.csv. Run the report, check them, then add --allow-left-out to go on.")
    }
}
say("  Joined lessons.csv: \(joined.count) rows")
if staleStudentLessons { say("  An old lessons.csv in the student folder is replaced by the joined one (backed up)") }
say("  lessonsprivate.csv is moved into the backup folder")
say("")
say("Settings: \(settingsDropped) private subject and private Devotion rows taken out. Everything is in one folder, so they are not needed.")
say("")

if !apply {
    say("Nothing has been changed. Quit Holocron, then run again with --apply to do it.")
    exit(0)
}

// MARK: - Do it

let stamp: String = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_AU_POSIX")
    f.dateFormat = "yyyy-MM-dd HHmmss"
    return f.string(from: Date())
}()

/// Copies a whole folder with ditto (keeps everything, including extended attributes) and checks every file.
func copyFolder(_ from: URL, _ to: URL) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
    p.arguments = [from.path, to.path]
    try? p.run()
    p.waitUntilExit()
    guard p.terminationStatus == 0 else { fail("Could not copy \(from.path) to \(to.path).") }
    guard let e = fm.enumerator(atPath: from.path) else { fail("Could not list \(from.path).") }
    var n = 0
    while let f = e.nextObject() as? String {
        let a = from.appendingPathComponent(f), b = to.appendingPathComponent(f)
        if isDir(a) { continue }
        if (f as NSString).lastPathComponent == ".DS_Store" { continue }
        guard matches(a, b) else { fail("The copy of \(f) does not match. The new folder is incomplete; nothing else was changed.") }
        n += 1
    }
    say("Copied and checked \(n) files into \(to.path)")
}

/// Copies one file and checks it.
func copyChecked(_ from: URL, _ to: URL) -> Bool {
    do {
        try fm.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.copyItem(at: from, to: to)
    } catch { return false }
    return matches(from, to)
}

let archiveRoot = home.deletingLastPathComponent().appendingPathComponent("Holocron archive", isDirectory: true)
let backup = archiveRoot.appendingPathComponent("Before one folder \(stamp)", isDirectory: true)

if let t = target {
    copyFolder(oldStudent, t)
}

// The backup: every CSV that will change or move, from both folders, checked byte for byte.
var toBackUp: [(URL, URL)] = []
for t in TableName.allCases {
    let s = csv(t, in: home)
    if fm.fileExists(atPath: s.path) { toBackUp.append((s, backup.appendingPathComponent("Student folder/" + s.lastPathComponent))) }
    let p = csv(t, in: planner)
    if fm.fileExists(atPath: p.path) { toBackUp.append((p, backup.appendingPathComponent("Planner folder/" + p.lastPathComponent))) }
}
for (a, b) in toBackUp where !copyChecked(a, b) {
    fail("Could not back up \(a.lastPathComponent) to \(backup.path). Nothing was changed.")
}
say("Backed up and checked \(toBackUp.count) files in \(backup.path)")

// Writes, remembering what to undo.
/// Each undo step returns the file it could not put back, or nil.
var undo: [() -> String?] = []
func rollback(_ why: String) -> Never {
    let notBack = undo.reversed().compactMap { $0() }
    if notBack.isEmpty { fail(why + " Everything was put back as it was. The backup is in \(backup.path)") }
    fail(why + " These could not be put back, so copy them from \(backup.path) by hand: " + notBack.joined(separator: ", "))
}

func restore(_ t: TableName) -> () -> String? {
    let dst = csv(t, in: home)
    let saved = backup.appendingPathComponent("Student folder/" + dst.lastPathComponent)
    let existed = fm.fileExists(atPath: saved.path)
    return {
        if existed {
            if matches(saved, dst) { return nil }
            guard let d = try? Data(contentsOf: saved), (try? d.write(to: dst, options: .atomic)) != nil else { return dst.lastPathComponent }
        } else if fm.fileExists(atPath: dst.path) {
            // It was not there before: move the new one aside rather than delete it.
            if (try? fm.moveItem(at: dst, to: backup.appendingPathComponent("Undone " + dst.lastPathComponent))) == nil {
                return dst.lastPathComponent
            }
        }
        return nil
    }
}

func write(_ t: TableName, _ table: Table) {
    let dst = csv(t, in: home)
    undo.append(restore(t))
    do { try CSV.writeData(header: table.header, rows: table.rows).write(to: dst, options: .atomic) }
    catch { rollback("Could not write \(dst.lastPathComponent).") }
    guard let back = readTable(dst), back.rows.count == table.rows.count else {
        rollback("\(dst.lastPathComponent) did not read back with \(table.rows.count) rows.")
    }
}

for (t, s) in steps where s == .copy || s == .usePlanner {
    let src = csv(t, in: planner), dst = csv(t, in: home)
    undo.append(restore(t))
    do {
        let d = try Data(contentsOf: src)
        try d.write(to: dst, options: .atomic)
    } catch { rollback("Could not copy \(t.rawValue).csv.") }
    if !matches(src, dst) { rollback("The copy of \(t.rawValue).csv does not match.") }
}

write(.lessons, Table(header: lessonsHeader, rows: joined))
if !leftOut.isEmpty {
    try? CSV.writeData(header: lessonsHeader, rows: leftOut).write(to: backup.appendingPathComponent("lessons-left-out.csv"), options: .atomic)
}

// lessonsprivate.csv is now part of lessons.csv. Move it (already backed up) into the archive.
let privateHere = csv(.lessonsprivate, in: home)
if fm.fileExists(atPath: privateHere.path) {
    let moved = backup.appendingPathComponent("Moved out of the student folder/lessonsprivate.csv")
    do {
        try fm.createDirectory(at: moved.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.moveItem(at: privateHere, to: moved)
        undo.append { (try? fm.moveItem(at: moved, to: privateHere)) == nil ? "lessonsprivate.csv" : nil }
    } catch { rollback("Could not move lessonsprivate.csv into the archive.") }
}

// Settings last, so a run stopped part way still has the private flags and can be run again.
if let s = settingsOut { write(.settings, s) }

// Last check: every copied planner table reads back with the rows the planner copy has.
for (t, s) in steps where s == .copy || s == .usePlanner {
    if readTable(csv(t, in: home))?.rows.count != readTable(csv(t, in: planner))?.rows.count {
        rollback("\(t.rawValue).csv has the wrong number of rows.")
    }
}

// Tell Holocron. Only when it is using its saved folders, never in a test.
if usingSaved {
    if let t = target, !defaultsRun(["write", bundleID, "dataFolderPath", "-string", t.path]) {
        rollback("Could not save the new folder in Holocron's settings.")
    }
    if !defaultsRun(["delete", bundleID, "plannerFolderPath"]) {
        if target != nil { _ = defaultsRun(["write", bundleID, "dataFolderPath", "-string", oldStudent.path]) }
        rollback("Could not tell Holocron to stop using the planner folder.")
    }
}

// A note in the backup, so it makes sense later.
let note = """
Holocron moved to one folder on \(stamp).

Student folder: \(oldStudent.path)
Planner folder: \(planner.path)
One folder:     \(home.path)

"Student folder" and "Planner folder" here are copies of every CSV as it was just before.
lessonsprivate.csv was joined into lessons.csv and then moved here.
The planner folder was not changed. You can delete it once you are happy with the one folder.
"""
try? note.data(using: .utf8)?.write(to: backup.appendingPathComponent("README.txt"), options: .atomic)

say("")
say("Done. Holocron now uses one folder: \(home.path)")
if !usingSaved { say("(Test run: Holocron's saved settings were not changed.)") }
say("The planner folder was not changed. Open Holocron and check Today, Week and Devotion.")
