import Foundation

/// Every CSV file the planner reads and writes, with its columns.
enum TableName: String, CaseIterable {
    case students, subjects, periods, timetable, dayplan, lessons, assessments, rubrics
    case plannotes, wellbeing, behaviour, lessonnotes, dottl, terms, nonteaching, dayoverrides
    case devotion, quotes, units, todo, reportjudge, reportcomment
    /// Lessons for subjects marked private. Same columns as lessons, but it lives in the student folder and is never shared.
    case lessonsprivate
    /// Mac app only: the First, Then and Next steps typed on the Class screen. Kept in the student folder.
    case classsteps
    /// Mac app only: report comments imported from Essential Assessment, by student, semester and strand.
    case strandcomments
    /// Mac app only: an interview recorded for a student, with its transcript and an optional summary.
    /// The audio file is kept in the student folder's recordings folder. Private, never shared.
    case interviews
    /// Mac app only: key and value pairs such as which modules are switched off.
    case settings
    /// Mac app only: photos or scans of a student's work. One row per student. A file shared by a group
    /// has one row for each student, with the same file and batch. The image is kept in the student
    /// folder's work folder, by year. Private, never shared.
    case work
    /// Mac app only: which students have finished a task, ticked as Done in Mark class. Keyed like assessments
    /// (student, subject, task and date). Kept in the student folder and never shared.
    case taskdone
    /// Mac app only: named groups of students (reading groups, maths groups, inquiry teams). Private, never shared.
    case groups
    /// Mac app only: what the class needs to bring or have out today, one row per item. Shown on the Class screen's Welcome board.
    case needs
    /// Mac app only: links to files for a day (slides, documents, PDFs). The file stays where it is; only its path and a
    /// bookmark are kept. Private, because a path names the Mac's user folder.
    case docs
    /// Mac app only: question prompts shown on the Class screen's Welcome board.
    case prompts
    /// Events inside a school day: assemblies, yard duty, meetings, excursions. A row can repeat each week,
    /// or each Week A or Week B, up to a date. Kept in the class folder, because titles can name students.
    case events

    /// Which folder a table lives in. Planner tables can be shared with other staff;
    /// student tables (and personal ones such as the hours log and to-do) stay private.
    var isPlanner: Bool {
        switch self {
        case .subjects, .periods, .timetable, .dayplan, .lessons, .rubrics, .terms,
             .nonteaching, .dayoverrides, .devotion, .quotes, .units, .events:
            return true
        default:
            return false
        }
    }

    /// Tables every class shares: bell times, subjects, terms and non-teaching days. They live in the
    /// school folder when there is one (`DataFolder.plannerURL`), and in the class folder otherwise.
    /// This decides only where a file is kept. `isPlanner` still decides what counts as the planner
    /// for Import, year end and Start over.
    var isSchool: Bool {
        switch self {
        case .subjects, .periods, .terms, .nonteaching: return true
        default: return false
        }
    }

    var header: [String] {
        switch self {
        case .students:     return ["id", "first", "surname", "birthdate", "parents", "house", "roles", "adjustments", "nccd", "medical", "notes", "preferred", "ilp"]
        case .subjects:      return ["subject", "kind", "colour", "icon"]
        case .periods:       return ["period", "name", "start", "end"]
        case .timetable:     return ["week", "day", "period", "subject"]
        case .dayplan:       return ["date", "period", "subject"]
        case .lessons, .lessonsprivate: return ["date", "period", "subject", "summary", "li", "sc", "tuning", "teaching", "independent", "reflection", "resources", "codes", "atl", "profile"]
        case .assessments:   return ["id", "student_id", "date", "subject", "task", "result", "comment"]
        case .rubrics:       return ["rubric", "element", "order", "level", "descriptor"]
        case .plannotes:     return ["id", "student_id", "date", "type", "note"]
        case .wellbeing:     return ["id", "student_id", "date", "period_lost", "minutes", "note"]
        case .behaviour:     return ["id", "student_id", "date", "note"]
        case .lessonnotes:   return ["id", "student_id", "date", "time", "subject", "note"]
        case .dottl:         return ["id", "date", "type", "minutes", "note"]
        case .terms:         return ["year", "term", "start", "end"]
        case .nonteaching:   return ["date", "label"]
        case .dayoverrides:  return ["date", "type", "note"]
        case .devotion:      return ["date", "theme", "scripture", "time", "domain", "profile", "focus", "greeting", "values", "reading", "message", "questions", "prayer", "primer_name", "primer", "primer_note", "went_well", "transition"]
        case .quotes:        return ["date", "quote", "artist", "band", "source"]
        case .units:         return ["id", "title", "theme", "central_idea", "lines", "concepts", "related", "atl", "profile", "start", "end", "notes", "reflection"]
        case .todo:          return ["id", "text", "due", "done", "created"]
        case .reportjudge:   return ["id", "student_id", "sem", "subject", "achievement", "engagement"]
        case .reportcomment: return ["id", "student_id", "sem", "general", "english", "maths", "context"]
        case .classsteps:    return ["date", "period", "first", "then", "next"]
        case .strandcomments: return ["id", "student_id", "sem", "strand", "substrand", "success", "growth", "improve", "imported"]
        case .interviews:    return ["id", "student_id", "date", "time", "minutes", "audio", "transcript", "summary", "not_private"]
        case .settings:      return ["key", "value"]
        case .work:          return ["id", "student_id", "date", "period", "subject", "unit_id", "task", "caption", "file", "assessment_id", "batch", "sha", "added"]
        case .taskdone:      return ["id", "student_id", "date", "subject", "task"]
        case .groups:        return ["id", "name", "subject", "student_ids"]
        case .needs:         return ["id", "date", "item"]
        case .docs:          return ["id", "date", "title", "path", "bookmark"]
        case .prompts:       return ["id", "prompt"]
        case .events:        return ["id", "date", "start", "end", "title", "kind", "note", "repeat", "until", "last_date"]
        }
    }
}

// MARK: - Fixed lists

enum PYP {
    static let themes: [(name: String, hex: String)] = [
        ("Who we are", "#FF9500"),
        ("Where we are in place and time", "#A2845E"),
        ("How we express ourselves", "#FF2D55"),
        ("How the world works", "#007AFF"),
        ("How we organise ourselves", "#5856D6"),
        ("Sharing the planet", "#34C759")
    ]
    static let keyConcepts = ["Form", "Function", "Causation", "Change", "Connection", "Perspective", "Responsibility"]
    static let atlSkills = ["Thinking", "Research", "Communication", "Social", "Self-management"]
    static let profile = ["Inquirers", "Knowledgeable", "Thinkers", "Communicators", "Principled",
                          "Open-minded", "Caring", "Risk-takers", "Balanced", "Reflective"]
    static func themeHex(_ t: String) -> String {
        themes.first(where: { $0.name == t })?.hex ?? "#8E8E93"
    }
}

enum Lists {
    static let achievement = ["Extending", "Mastering", "Consolidating", "Developing", "Emerging", "Modified", "Not assessed"]
    static let engagement = ["Comprehensive", "Appropriate", "Inconsistent", "Minimal"]
    static let rubricLevels = ["Working Towards", "At Standard", "Working Beyond"]
    static let dayTypes = ["Normal", "Camp", "Sports carnival", "Excursion", "Pupil free day", "Other"]
    static let dottlTypes = ["Meeting", "Parent teacher", "Professional development", "Camp",
                             "Yard duty", "Wellbeing", "Behaviour", "Planning", "Other"]
    static let planNoteTypes = ["ILP goal", "ILP review", "SSG meeting", "NCCD adjustment", "NCCD evidence"]
    static let eventKinds = ["Assembly", "Staff meeting", "Yard duty", "Incursion", "Excursion", "Camp",
                             "Parent meeting", "Due date", "Special day", "Other"]
    /// The `repeat` values in events.csv. Empty means the event does not repeat.
    static let eventRepeats = ["", "weekly", "weekA", "weekB"]
    static let noBump = ["Circle Time", "Devotion"]
    static let houseColours: [String: String] = ["Deakin": "#DEB64A", "Barton": "#0B9EC5", "Parkes": "#E13B38", "Higgins": "#005E56"]
}
