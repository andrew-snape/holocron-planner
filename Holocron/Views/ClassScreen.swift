import SwiftUI
import AppKit

// MARK: - Shared timer
//
// One timer for the whole app, so it keeps running if you leave the Class screen module
// or pop it out into its own window.

@Observable
final class ClassTimer {
    var left = 0
    var total = 0
    var running = false
    var work = ""
    /// Plays a sound when the time is up. On by default, and switched off from the timer card.
    var sound: Bool = UserDefaults.standard.object(forKey: "timerSound") as? Bool ?? true {
        didSet { UserDefaults.standard.set(sound, forKey: "timerSound") }
    }
    /// True when the countdown has run out, until it is reset or started again.
    var finished: Bool { total > 0 && left == 0 }
    @ObservationIgnored private var ticker: Timer?

    func start(minutes: Int) {
        total = minutes * 60
        left = total
        run()
    }

    func run() {
        guard left > 0 else { return }
        running = true
        ticker?.invalidate()
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        ticker = t
    }

    func pause() {
        running = false
        ticker?.invalidate()
        ticker = nil
    }

    func toggle() {
        if running { pause() } else { run() }
    }

    func addMinute() {
        left += 60
        total = max(total, left)
    }

    /// Takes a minute off, never below zero. At zero the countdown stops.
    func subtractMinute() {
        guard left > 0 else { return }
        left = max(0, left - 60)
        if left == 0 { pause(); total = 0 }
    }

    func reset() {
        pause()
        left = total
    }

    private func tick() {
        guard running else { return }
        left = max(0, left - 1)
        if left == 0 {
            pause()
            if sound { NSSound(named: NSSound.Name("Glass"))?.play() }
        }
    }
}

// MARK: - Work modes

struct WorkMode: Identifiable {
    var id: String
    var label: String
    var symbol: String
    var hex: String
    /// A shorter label for the small buttons on the timer card.
    var short: String { id == "ask" ? "Ask 3" : label }
}

enum WorkModes {
    static let all: [WorkMode] = [
        WorkMode(id: "silent", label: "Silent", symbol: "speaker.slash", hex: "#5856D6"),
        WorkMode(id: "whisper", label: "Whisper", symbol: "ear", hex: "#32ADE6"),
        WorkMode(id: "partner", label: "Partner", symbol: "person.2", hex: "#34C759"),
        WorkMode(id: "group", label: "Group", symbol: "person.3", hex: "#FF9500"),
        WorkMode(id: "ask", label: "Ask 3 then me", symbol: "questionmark.circle", hex: "#FF2D55")
    ]
}

extension ClassTarget {
    /// The lesson to open: the one running now, the next one today, or the first of the day.
    static func pick(_ model: AppModel, date: String) -> ClassTarget? {
        let runs = model.db.classRuns(date)
        if date == todayISO() {
            let n = nowMinutes()
            if let c = runs.first(where: { (hm($0.start) ?? 0) <= n && n < (hm($0.end) ?? 0) }) {
                return ClassTarget(date: date, per: c.lead.period)
            }
            if let nx = runs.first(where: { (hm($0.start) ?? 0) > n }) {
                return ClassTarget(date: date, per: nx.lead.period)
            }
        }
        return runs.first.map { ClassTarget(date: date, per: $0.lead.period) }
    }
}

// MARK: - Sidebar module

struct ClassScreenModule: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let t = ClassTarget.pick(model, date: model.today) {
            // A new day starts the screen afresh.
            ClassScreenView(initial: t, embedded: true).id(t.date)
        } else {
            VStack(alignment: .leading, spacing: 14) {
                DayStrip()
                EmptyNote(title: "No lessons today", message: "The Class screen shows what the class is learning, the steps to follow, what comes next and a timer. It appears on school days.")
                Spacer()
            }
            .padding(24)
        }
    }
}

// MARK: - The screen itself

/// What the Class screen shows: the whole day, or one lesson.
enum ClassMode: Equatable {
    case board
    case lesson
}

struct ClassScreenView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    var initial: ClassTarget
    var embedded: Bool
    @State private var date: String
    @State private var pn: Int
    @State private var mode: ClassMode = .board
    /// The lesson running when the screen last looked (or nil at a break), so the view follows the bell:
    /// the lesson when one starts, the Welcome board when it ends. A choice made with the buttons holds until then.
    @State private var lastPhase: Int?? = .none
    /// Hides finished blocks on the Welcome board. Kept for this Mac.
    @AppStorage("boardHideDone") private var hideDone = false
    /// Shows the First, Then, Next cards before anything has been typed in them.
    @State private var stepsOpen = false
    /// Which of First (1), Then (2) and Next (3) the class is on. 0 when none is picked.
    @State private var activeStep = 0
    /// Marks this screen as showing, so Siri leaves student names out.
    @State private var screenID = UUID()
    /// The buttons fade after a few seconds of no mouse or key activity (own window only).
    @State private var barVisible = true
    @State private var overBar = false
    @State private var hideTask: Task<Void, Never>?
    /// True while the screen itself has keyboard focus (not a text field), so the arrow keys and Space work.
    @FocusState private var screenFocused: Bool

    init(initial: ClassTarget, embedded: Bool = false) {
        self.initial = initial
        self.embedded = embedded
        _date = State(initialValue: initial.date)
        _pn = State(initialValue: initial.per)
        // Opens on the view asked for, so the wrong one never flashes up first. With no choice, the bell decides.
        if let b = initial.board { _mode = State(initialValue: b ? .board : .lesson) }
    }

    /// The day's lessons, with back-to-back periods of the same subject joined into one.
    private var lessons: [LessonRun] { model.db.classRuns(date) }

    /// The first period of the lesson running now, or nil before school, at a break or on another day.
    /// A joined lesson gives the same answer all the way through, so the screen stays put at the bell between its periods.
    private func runningLesson() -> Int? {
        guard date == todayISO() else { return nil }
        let n = nowMinutes()
        return lessons.first(where: { (hm($0.start) ?? 0) <= n && n < (hm($0.end) ?? 0) })?.lead.period
    }

    var body: some View {
        let ps = lessons
        let ix = ps.firstIndex(where: { $0.contains(pn) })

        VStack(alignment: .leading, spacing: 0) {
            if mode == .board {
                // Wide: the title in the middle with the buttons at the top right. Narrow: the buttons above the title.
                ViewThatFits(in: .horizontal) {
                    ZStack(alignment: .topTrailing) {
                        WelcomeTitle(date: date)
                            .fixedSize()
                            .padding(.horizontal, 300)
                            .frame(maxWidth: .infinity)
                        controls(ps: ps, ix: ix)
                    }
                    VStack(spacing: 6) {
                        HStack { Spacer(minLength: 0); controls(ps: ps, ix: ix) }
                        WelcomeTitle(date: date, size: 56)
                    }
                }
                WelcomeBoard(date: date, hideDone: hideDone) { per in
                    pn = per
                    mode = .lesson
                }
            } else {
                lessonView(ps: ps, ix: ix)
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 20)
        .padding(.bottom, 24)
        // A click on the wall takes the keyboard back from a text box, so Space and the arrows work again.
        .background(BoardWall().ignoresSafeArea().onTapGesture { screenFocused = true })
        .focusable()
        .focusEffectDisabled()
        .focused($screenFocused)
        .defaultFocus($screenFocused, true)
        .onKeyPress(.leftArrow) {
            guard screenFocused, mode == .lesson else { return .ignored }
            wakeBar(); stepLesson(-1, ps: ps, ix: ix); return .handled
        }
        .onKeyPress(.rightArrow) {
            guard screenFocused, mode == .lesson else { return .ignored }
            wakeBar(); stepLesson(1, ps: ps, ix: ix); return .handled
        }
        .onKeyPress(.space) {
            // Only when no text box has the keyboard, so typing a space never starts the timer.
            guard screenFocused, model.classTimer.left > 0 else { return .ignored }
            model.classTimer.toggle(); return .handled
        }
        .onKeyPress { _ in wakeBar(); return .ignored }
        .onContinuousHover { phase in
            if case .active = phase { wakeBar() }
        }
        .onExitCommand { if !embedded { dismiss() } }
        .onChange(of: ClassTarget(date: date, per: pn)) { stepsOpen = false; activeStep = 0 }
        // Follows the bell: checks every 15 seconds whether a lesson has started or ended.
        .task(id: date) {
            while !Task.isCancelled {
                let now = runningLesson()
                if lastPhase != .some(now) {
                    let first = lastPhase == .none
                    lastPhase = .some(now)
                    if first {
                        switch initial.board {
                        case .some(true): mode = .board
                        case .some(false): mode = .lesson
                        case .none:
                            if let p = now { pn = p; mode = .lesson } else { mode = .board }
                        }
                    } else if let p = now {
                        pn = p
                        mode = .lesson
                    } else {
                        mode = .board
                    }
                }
                try? await Task.sleep(for: .seconds(15))
            }
        }
        .animation(.easeInOut(duration: 0.25), value: mode)
        .onAppear {
            // Opened on the second period of a joined lesson: show it from its first period, where its steps are kept.
            pn = model.db.classLead(date, pn)
            model.classScreens.insert(screenID); screenFocused = true; wakeBar()
        }
        .onDisappear { model.classScreens.remove(screenID); hideTask?.cancel(); overBar = false }
        // Left open overnight in its own window: move from the old day to the new one.
        .onChange(of: model.today) { old, new in
            guard !embedded, date == old else { return }
            date = new
            pn = ClassTarget.pick(model, date: new)?.per ?? pn
            mode = .board
        }
        // Another class opened: a popped-out screen would show the wrong roll, so it closes.
        .onChange(of: model.classEpoch) { if !embedded { dismiss() } }
    }

    // MARK: Buttons

    /// Shows the buttons and, in the projector window, starts the countdown to hide them again.
    /// The embedded screen is used at the Mac, so its buttons stay put.
    private func wakeBar() {
        barVisible = true
        hideTask?.cancel()
        guard !embedded, !overBar else { return }
        hideTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { barVisible = false }
        }
    }

    private func stepLesson(_ by: Int, ps: [LessonRun], ix: Int?) {
        guard let i = ix, ps.indices.contains(i + by) else { return }
        pn = ps[i + by].lead.period
    }

    private func controls(ps: [LessonRun], ix: Int?) -> some View {
        HStack(spacing: 8) {
            if mode == .lesson {
                Button { mode = .board } label: { Label("Welcome board", systemImage: "house") }
                    .help("Show the whole day")
                Button { stepLesson(-1, ps: ps, ix: ix) } label: { Image(systemName: "chevron.left") }
                    .disabled((ix ?? 0) <= 0)
                    .help("Go to the previous lesson")
                    .accessibilityLabel("Previous lesson")
                Button { stepLesson(1, ps: ps, ix: ix) } label: { Image(systemName: "chevron.right") }
                    .disabled(ix == nil || (ix ?? 0) >= ps.count - 1)
                    .help("Go to the next lesson")
                    .accessibilityLabel("Next lesson")
            } else {
                Button(hideDone ? "Show completed" : "Hide completed") { hideDone.toggle() }
                    .help(hideDone ? "Show the parts of the day that have finished" : "Hide the parts of the day that have finished")
            }
            if embedded {
                Button("Pop out") { openWindow(id: "classscreen", value: ClassTarget(date: date, per: pn, board: mode == .board)) }
                    .help("Open in its own window for the projector")
            } else {
                Button("Full screen") { NSApp.keyWindow?.toggleFullScreen(nil) }
                    .help("Fill the whole screen, or go back to a window")
                Button("Done") { dismiss() }
                    .help("Close the Class screen (Esc)")
            }
        }
        .buttonStyle(WallButtonStyle())
        .opacity(barVisible ? 1 : 0)
        .allowsHitTesting(barVisible)
        .accessibilityHidden(!barVisible)
        .animation(.easeInOut(duration: 0.25), value: barVisible)
        .onHover { over in
            overBar = over
            if over { hideTask?.cancel() } else { wakeBar() }
        }
    }

    // MARK: Lesson

    @ViewBuilder
    private func lessonView(ps: [LessonRun], ix: Int?) -> some View {
        let db = model.db
        let run = ix.map { ps[$0] }
        let p = run.map { Period(period: $0.lead.period, name: $0.name, start: $0.start, end: $0.end) } ?? db.period(pn)
        let subj = run?.subject ?? db.plannedSubject(date, pn)
        let c = run.map { db.classContent(date, $0) } ?? db.content(date, pn)
        let sc = linesOf(c.sc).map { KidWords.strip($0, KidWords.scLeads) }
        let tone = subj.isEmpty ? Tone.unset : db.tone(forSubject: subj)
        let unit: Row? = subj == "TDL" ? db.unitOn(date) : nil
        // Steps belong to the first period of a joined lesson, even if pn is still the second after a timetable change.
        let stepsPer = run?.lead.period ?? pn
        let showSteps = stepsOpen || db.classSteps(date, stepsPer).contains { !$0.isEmpty }
        let swatch = BoardStyle.subject(tone)

        topBar(subj: subj, p: p, tone: tone, ps: ps, ix: ix)
            .padding(.bottom, 26)

        ScrollView {
            HStack(alignment: .top, spacing: 26) {
                BoardCard(swatch: swatch) {
                    VStack(alignment: .leading, spacing: 18) {
                        if let u = unit {
                            let ut = db.tone(forHex: PYP.themeHex(u.s("theme")))
                            Text(u.s("title") + (u.s("central_idea").isEmpty ? "" : " · " + u.s("central_idea")))
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(ut.inkColor)
                                .padding(.vertical, 8).padding(.horizontal, 14)
                                .background(Color.veil)
                                .clipShape(RoundedRectangle(cornerRadius: Radius.panel, style: .continuous))
                        }
                        if !c.li.isEmpty {
                            heading("We are learning to", tone)
                            Text(KidWords.strip(c.li, KidWords.liLeads))
                                .font(.system(size: 50, weight: .bold)).tracking(-1)
                                .foregroundStyle(swatch.ink)
                        } else {
                            heading("Today", tone)
                            Text(c.summary.isEmpty ? "Get ready to learn!" : c.summary)
                                .font(.system(size: 44, weight: .bold)).tracking(-1)
                                .foregroundStyle(swatch.ink)
                        }
                        if !sc.isEmpty {
                            heading("I can", tone).padding(.top, 14)
                            VStack(alignment: .leading, spacing: 14) {
                                ForEach(sc, id: \.self) { x in
                                    HStack(alignment: .top, spacing: 14) {
                                        Image(systemName: "checkmark.circle").foregroundStyle(tone.barColor)
                                        Text(x)
                                    }
                                    .font(.system(size: 28, weight: .medium))
                                    .foregroundStyle(swatch.ink)
                                }
                            }
                        }
                        if showSteps {
                            stepsRow(tone: tone, per: stepsPer)
                                .padding(.top, 14)
                        } else {
                            Button { stepsOpen = true } label: {
                                Label("Add First, Then, Next", systemImage: "list.number")
                            }
                            .buttonStyle(.plain)
                            .font(.boardBodyMedium)
                            .foregroundStyle(swatch.ink.opacity(0.75))
                            .frame(minWidth: 28, minHeight: 28)
                            .contentShape(Rectangle())
                            .help("Type three short steps for the class to follow")
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(spacing: 26) {
                    BoardTimerCard(swatch: BoardStyle.teal, ringSize: 160)
                    ClassGroupsCard(subject: subj)
                }
                .frame(width: 340)
            }
            .padding(.top, 22)
            .padding(.trailing, 4)
        }

        nowNext(subj: subj, p: p, tone: tone)
            .padding(.top, 18)
    }

    private func heading(_ s: String, _ tone: Tone) -> some View {
        Text(s).font(.metricRounded).foregroundStyle(tone.inkColor)
    }

    // MARK: First, Then, Next

    private func stepsRow(tone: Tone, per: Int) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ForEach(0..<3, id: \.self) { i in
                StepCard(number: i + 1,
                         label: ["First", "Then", "Next"][i],
                         text: Binding(get: { model.db.classSteps(date, per)[i] },
                                       set: { model.db.setClassStep(date, per, i, $0) }),
                         tone: tone,
                         active: activeStep == i + 1,
                         onPick: { activeStep = activeStep == i + 1 ? 0 : i + 1 })
            }
        }
    }

    // MARK: Now and Next

    @ViewBuilder
    private func nowNext(subj: String, p: Period?, tone: Tone) -> some View {
        if let p = p {
            HStack(spacing: 14) {
                pill(tag: "Now", title: subj.isEmpty ? p.name : subj, sub: "until " + fmtTime(p.end),
                     tint: tone.tintColor, ink: tone.inkColor)
                if let n = nextBlock(after: p) {
                    Image(systemName: "arrow.right").font(.metric).foregroundStyle(BoardStyle.wallInk2)
                    pill(tag: "Next", title: n.title, sub: "at " + fmtTime(n.time),
                         tint: n.tone?.tintColor ?? Color.appBG, ink: n.tone?.inkColor ?? Color.primary)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func pill(tag: String, title: String, sub: String, tint: Color, ink: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(tag.uppercased()).font(.boardLabel).tracking(1).foregroundStyle(ink.opacity(0.8))
            Text(title).font(.system(size: 26, weight: .bold)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.6)
            Text(sub).font(.system(size: 18, weight: .medium)).foregroundStyle(ink.opacity(0.8)).lineLimit(1)
        }
        .padding(.vertical, 12).padding(.horizontal, 18)
        .background(tint)
        .clipShape(RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
    }

    /// What follows a period: the next lesson, or Recess, Lunch or Home time when there is a gap.
    private func nextBlock(after p: Period) -> (title: String, time: String, tone: Tone?)? {
        let db = model.db
        guard let end = hm(p.end) else { return nil }
        let later = db.periods
            .filter { (hm($0.start) ?? 0) >= end }
            .sorted { (hm($0.start) ?? 0) < (hm($1.start) ?? 0) }
        guard let q = later.first, let qs = hm(q.start) else { return ("Home time", p.end, nil) }
        if qs - end >= 5 { return (end < 12 * 60 ? "Recess" : "Lunch", p.end, nil) }
        let s = db.plannedSubject(date, q.period)
        return (s.isEmpty ? q.name : s, q.start, s.isEmpty ? nil : db.tone(forSubject: s))
    }

    // MARK: Top bar

    @ViewBuilder
    private func topBar(subj: String, p: Period?, tone: Tone, ps: [LessonRun], ix: Int?) -> some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(subj.isEmpty ? "No lesson" : subj)
                    .font(.system(size: 40, weight: .bold, design: .rounded)).tracking(-0.8)
                    .foregroundStyle(BoardStyle.wallInk)
                    .lineLimit(1).minimumScaleFactor(0.6)
                HStack(spacing: 10) {
                    Text("\(p?.name ?? "") · \(fmtTime(p?.start ?? "")) to \(fmtTime(p?.end ?? ""))")
                        .lineLimit(1).minimumScaleFactor(0.7)
                    if date != todayISO() { Text(longDate(date)) }
                    remaining(p)
                }
                .font(.boardBody).foregroundStyle(BoardStyle.wallInk2)
            }
            Spacer(minLength: 8)
            TimelineView(.periodic(from: Date(), by: 10)) { _ in
                Text(fmtTime(nowHHMM())).font(.metricRounded).foregroundStyle(BoardStyle.wallInk2)
            }
            controls(ps: ps, ix: ix)
        }
    }

    /// "Ends in 23 min" while the lesson is running today.
    @ViewBuilder
    private func remaining(_ p: Period?) -> some View {
        if let p = p, date == todayISO() {
            TimelineView(.periodic(from: Date(), by: 20)) { _ in
                let n = nowMinutes()
                let a = hm(p.start) ?? 0, b = hm(p.end) ?? 0
                if n >= a && n < b {
                    Text("Ends in \(b - n) min").fontWeight(.semibold).foregroundStyle(BoardStyle.wallInk)
                } else if n < a {
                    Text("Starts in \(a - n) min")
                }
            }
        }
    }
}

// MARK: - First, Then, Next card

struct StepCard: View {
    var number: Int
    var label: String
    @Binding var text: String
    var tone: Tone
    var active: Bool
    var onPick: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: onPick) {
                HStack(spacing: 8) {
                    Text("\(number)")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(active ? Color.onAccent : tone.inkColor)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(active ? tone.barColor : Color.cardBG))
                    Text(label).font(.metric).foregroundStyle(tone.inkColor)
                    Spacer(minLength: 0)
                    if active {
                        Text("NOW").font(.boardLabel).tracking(1).foregroundStyle(tone.barColor)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(active ? "Clear the highlight" : "Highlight this as the step the class is on")
            TextField("Type a step", text: $text, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(tone.inkColor)
                .lineLimit(1...4)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
        .background(tone.tintColor)
        .clipShape(RoundedRectangle(cornerRadius: Radius.boardTile, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.boardTile, style: .continuous)
            .stroke(active ? tone.barColor : Color.clear, lineWidth: 3))
    }
}

// MARK: - Student friendly wording

/// The headings already say "We are learning to" and "I can", so the same words are trimmed
/// from the start of the learning intention and each success criterion.
enum KidWords {
    static let liLeads = ["we are learning to", "we are learning", "learning intention:", "walt:", "walt", "li:", "to "]
    static let scLeads = ["i can", "success criteria:", "sc:"]

    static func strip(_ s: String, _ leads: [String]) -> String {
        var t = s.trimmingCharacters(in: .whitespaces)
        var changed = true
        while changed {
            changed = false
            for l in leads where t.lowercased().hasPrefix(l) {
                let after = t.dropFirst(l.count).first
                // "I can" must not trim "I can't", and "walt" must not trim "Walter".
                if l.last?.isLetter == true, let a = after, a.isLetter || a == "'" || a == "\u{2019}" { continue }
                let rest = String(t.dropFirst(l.count)).trimmingCharacters(in: CharacterSet(charactersIn: " :.,-"))
                if rest.isEmpty { return t }
                t = rest
                changed = true
                break
            }
        }
        return t
    }
}

// MARK: - Steps storage

extension Database {
    /// The First, Then and Next steps typed on the Class screen for one lesson.
    func classSteps(_ date: String, _ per: Int) -> [String] {
        let r = rows(.classsteps).first { $0.s("date") == date && Int($0.s("period")) == per }
        return ["first", "then", "next"].map { r?.s($0) ?? "" }
    }

    func setClassStep(_ date: String, _ per: Int, _ i: Int, _ value: String) {
        let keys = ["first", "then", "next"]
        guard keys.indices.contains(i) else { return }
        let match: (Row) -> Bool = { $0.s("date") == date && Int($0.s("period")) == per }
        if rows(.classsteps).contains(where: match) {
            update(.classsteps, where: match) { $0[keys[i]] = value }
            // A lesson whose steps are all cleared loses its row, so the file stays small.
            if let r = rows(.classsteps).first(where: match), keys.allSatisfy({ r.s($0).isEmpty }) {
                remove(.classsteps, where: match)
            }
        } else if !value.isEmpty {
            var row: Row = ["date": date, "period": String(per), "first": "", "then": "", "next": ""]
            row[keys[i]] = value
            append(.classsteps, row)
        }
        touch(.classsteps)
    }
}
