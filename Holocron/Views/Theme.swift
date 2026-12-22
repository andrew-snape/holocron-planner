import SwiftUI
import AppKit

// MARK: - Colours

extension RGB {
    var color: Color {
        Color(.sRGB, red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255, opacity: 1)
    }
}

extension Tone {
    var barColor: Color { bar.color }
    var tintColor: Color { tint.color }
    var inkColor: Color { ink.color }
}

extension Color {
    init(hex: String) { self = RGB(hex: hex).color }

    /// "#rrggbb" for a SwiftUI colour (used by the colour pickers in Settings).
    var hexString: String {
        let ns = NSColor(self).usingColorSpace(.sRGB) ?? NSColor.gray
        return RGB(Int((ns.redComponent * 255).rounded()),
                   Int((ns.greenComponent * 255).rounded()),
                   Int((ns.blueComponent * 255).rounded())).hex
    }

    static let appBG = Color(red: 0.949, green: 0.949, blue: 0.969)
    static let cardBG = Color.white
    static let ink2 = Color(red: 0.43, green: 0.43, blue: 0.45)
    /// The same grey as ink2. The two were once a hair apart, which nobody could see.
    static let ink3 = Color.ink2
    static let hairline = Color.black.opacity(0.08)
    static let appBlue = Color(red: 0.0, green: 0.443, blue: 0.89)
    static let appGreen = Color(red: 0.2, green: 0.62, blue: 0.35)
    static let appAmber = Color(red: 0.76, green: 0.5, blue: 0.25)
    static let appRed = Color(red: 0.8, green: 0.2, blue: 0.19)
    static let weekB = Color(red: 0.48, green: 0.31, blue: 0.66)
    static let weekBBG = Color(red: 0.95, green: 0.925, blue: 0.976)

    /// Text box fill and border.
    static let fieldBG = Color.white
    static let fieldStroke = Color.black.opacity(0.14)
    /// Grid lines and dashed outlines, stronger than a hairline.
    static let rule = Color.black.opacity(0.14)
    /// Quiet fills for chips that are off, empty states and placeholders, from faint to strong.
    static let fillFaint = Color.black.opacity(0.03)
    static let fill = Color.black.opacity(0.06)
    static let fillStrong = Color.black.opacity(0.08)
    /// Text and symbols on a solid accent or subject colour.
    static let onAccent = Color.white
    /// White veil over a subject tint (tags, plan chips, release stripes). Kept apart from `cardBG` so the page can change without touching subject blocks.
    static let veil = Color.white
}

// MARK: - Class screen board

/// One coloured card on the Class screen: its face, the ribbon in its corner, its text and a quiet fill for rows and chips.
struct BoardSwatch {
    let card: Color
    let ribbon: Color
    let ink: Color
    let soft: Color
}

/// The Class screen's look: a navy wall with chalk doodles and pastel cards, read from across the room.
enum BoardStyle {
    static let wall = Color(red: 0.137, green: 0.290, blue: 0.424)
    /// Buttons and chips that sit on the wall.
    static let wallButton = Color.white.opacity(0.16)
    static let wallInk = Color.white
    static let wallInk2 = Color.white.opacity(0.82)
    /// The chalk colours of the doodles behind the cards.
    static let doodles: [Color] = [Color(red: 0.66, green: 0.85, blue: 0.86), Color(red: 0.95, green: 0.91, blue: 0.71),
                                   Color(red: 0.80, green: 0.73, blue: 0.89), Color(red: 0.95, green: 0.72, blue: 0.71)]
    /// The letters of "Welcome", one colour each.
    static let letters: [Color] = [Color(red: 0.69, green: 0.64, blue: 0.86), Color(red: 0.42, green: 0.73, blue: 0.40),
                                   Color(red: 0.91, green: 0.62, blue: 0.24), Color(red: 0.90, green: 0.45, blue: 0.42),
                                   Color(red: 0.93, green: 0.62, blue: 0.67), Color(red: 0.55, green: 0.71, blue: 0.91),
                                   Color(red: 0.55, green: 0.78, blue: 0.29)]

    static let pink = BoardSwatch(card: Color(red: 0.96, green: 0.79, blue: 0.80), ribbon: Color(red: 0.74, green: 0.30, blue: 0.30),
                                  ink: Color(red: 0.30, green: 0.15, blue: 0.16), soft: Color.white.opacity(0.55))
    static let purple = BoardSwatch(card: Color(red: 0.67, green: 0.65, blue: 0.82), ribbon: Color(red: 0.37, green: 0.25, blue: 0.62),
                                    ink: Color(red: 0.17, green: 0.13, blue: 0.33), soft: Color.white.opacity(0.45))
    static let teal = BoardSwatch(card: Color(red: 0.67, green: 0.86, blue: 0.88), ribbon: Color(red: 0.24, green: 0.55, blue: 0.54),
                                  ink: Color(red: 0.10, green: 0.30, blue: 0.29), soft: Color.white.opacity(0.55))
    static let lilac = BoardSwatch(card: Color(red: 0.85, green: 0.72, blue: 0.85), ribbon: Color(red: 0.55, green: 0.29, blue: 0.62),
                                   ink: Color(red: 0.24, green: 0.13, blue: 0.27), soft: Color.white.opacity(0.55))
    static let yellow = BoardSwatch(card: Color(red: 0.97, green: 0.89, blue: 0.62), ribbon: Color(red: 0.90, green: 0.72, blue: 0.25),
                                    ink: Color(red: 0.24, green: 0.18, blue: 0.04), soft: Color.white.opacity(0.75))
    /// A card in a subject's colours, for the lesson view.
    static func subject(_ t: Tone) -> BoardSwatch {
        BoardSwatch(card: t.tintColor, ribbon: t.barColor, ink: t.inkColor, soft: Color.white.opacity(0.6))
    }
}

// MARK: - Shape, space and type

/// Corner radii. Use these instead of numbers so the house look changes in one place.
enum Radius {
    static let tiny: CGFloat = 6
    /// Lesson blocks in the week grid and the term overview.
    static let block: CGFloat = 7
    /// Text boxes and small chips.
    static let field: CGFloat = 8
    static let inset: CGFloat = 10
    static let panel: CGFloat = 12
    /// Cards (`.card()`) and full-width panels.
    static let card: CGFloat = 14
    static let large: CGFloat = 16
    /// Class screen tiles and panels, read from across the room.
    static let boardTile: CGFloat = 18
    static let board: CGFloat = 22
}

enum Space {
    static let page: CGFloat = 24
    static let card: CGFloat = 14
    static let gap: CGFloat = 12
}

extension Font {
    /// Screen title.
    static let hPage = Font.system(size: 26, weight: .bold)
    /// Sheet title.
    static let hSheet = Font.system(size: 18, weight: .bold)
    /// Heading above a group on a screen.
    static let hSection = Font.system(size: 15, weight: .semibold)

    // The type scale. Each is one size and weight used across the app. Use these, not .system(size:).
    /// Body text and field text.
    static let body1 = Font.system(size: 13)
    static let body1Medium = Font.system(size: 13, weight: .medium)
    static let body1Semibold = Font.system(size: 13, weight: .semibold)
    /// Slightly larger body text, such as names in lists.
    static let body2 = Font.system(size: 14)
    static let body2Semibold = Font.system(size: 14, weight: .semibold)
    static let bodyLarge = Font.system(size: 13.5)
    static let bodyLargeSemibold = Font.system(size: 13.5, weight: .semibold)
    /// Explanations under a control or a heading.
    static let caption1 = Font.system(size: 12.5)
    static let caption1Medium = Font.system(size: 12.5, weight: .medium)
    static let caption1Semibold = Font.system(size: 12.5, weight: .semibold)
    /// Field labels and dense rows.
    static let label = Font.system(size: 12)
    static let labelMedium = Font.system(size: 12, weight: .medium)
    static let labelSemibold = Font.system(size: 12, weight: .semibold)
    static let labelMono = Font.system(size: 12, design: .monospaced)
    /// Footnotes, badges and counts.
    static let footnote = Font.system(size: 11.5)
    static let small = Font.system(size: 11)
    static let smallSemibold = Font.system(size: 11, weight: .semibold)
    static let smallBold = Font.system(size: 11, weight: .bold)
    static let tiny = Font.system(size: 10)
    /// Class screen type, read from the back of the room. Small text on that screen is 14 or more.
    static let boardLabel = Font.system(size: 14, weight: .semibold)
    static let boardBody = Font.system(size: 16)
    static let boardBodyMedium = Font.system(size: 16, weight: .medium)
    /// Big numbers on summary cards.
    static let metric = Font.system(size: 22, weight: .bold)
    static let metricRounded = Font.system(size: 22, weight: .semibold, design: .rounded)
    /// Class screen card titles and big rows.
    static let boardTitle = Font.system(size: 26, weight: .bold, design: .rounded)
    static let boardRow = Font.system(size: 28, weight: .bold, design: .rounded)
    static let boardTime = Font.system(size: 18, weight: .semibold, design: .rounded)
    /// Handwriting, for the Welcome board's friendly headings and the question of the day. Noteworthy comes with macOS.
    static func boardHand(_ size: CGFloat) -> Font { .custom("Noteworthy-Bold", size: size) }
}

// MARK: - Card style

struct CardStyle: ViewModifier {
    var padding: CGFloat = Space.card
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(Color.cardBG)
            .clipShape(RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
            .hairlineEdge(Radius.large)
    }
}

extension View {
    /// A hairline edge for a white panel that sits on the white page.
    func hairlineEdge(_ radius: CGFloat) -> some View {
        overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(Color.hairline, lineWidth: 0.5))
    }

    func card(padding: CGFloat = Space.card) -> some View { modifier(CardStyle(padding: padding)) }
}

// MARK: - Small shared views

struct SubjectChip: View {
    @Environment(AppModel.self) private var model
    var name: String

    var body: some View {
        let tone = name.isEmpty ? Tone.unset : model.db.tone(forSubject: name)
        Text(name.isEmpty ? "Not set" : name)
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(tone.inkColor)
            .padding(.vertical, 4)
            .padding(.horizontal, 9)
            .background(tone.tintColor)
            .clipShape(RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
    }
}

struct TagLabel: View {
    var text: String
    var fg: Color = .appBlue
    var bg: Color = Color.appBlue.opacity(0.12)

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.vertical, 2)
            .padding(.horizontal, 8)
            .background(bg)
            .clipShape(Capsule())
    }
}

struct WeekBadge: View {
    var letter: String
    var body: some View {
        Text("Week \(letter)")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(letter == "B" ? Color.weekB : Color.appBlue)
            .padding(.vertical, 2)
            .padding(.horizontal, 10)
            .background(letter == "B" ? Color.weekBBG : Color.appBlue.opacity(0.12))
            .clipShape(Capsule())
    }
}

struct PageHeader<Trailing: View>: View {
    var title: String
    var subtitle: String
    var trailing: Trailing

    init(_ title: String, subtitle: String = "", @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title).font(.hPage).tracking(-0.4)
            if !subtitle.isEmpty {
                Text(subtitle).font(.system(size: 13)).foregroundStyle(Color.ink2)
            }
            trailing
            Spacer(minLength: 0)
        }
    }
}

extension PageHeader where Trailing == EmptyView {
    init(_ title: String, subtitle: String = "") {
        self.init(title, subtitle: subtitle) { EmptyView() }
    }
}

struct EmptyNote: View {
    var title: String
    var message: String
    /// An optional button that does the obvious next thing, such as "Add student".
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
    var body: some View {
        VStack(spacing: 4) {
            Text(title).font(.system(size: 14, weight: .semibold))
            Text(message).font(.system(size: 13)).foregroundStyle(Color.ink2).multilineTextAlignment(.center)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
                    .padding(.top, 10)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(28)
        .background(Color.fillFaint)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }
}

struct SectionTitle: View {
    var text: String
    init(_ t: String) { text = t }
    var body: some View {
        Text(text).font(.hSection).padding(.top, 6)
    }
}

struct FieldLabel: View {
    var text: String
    var hint: String = ""
    var body: some View {
        HStack(spacing: 6) {
            Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.ink2)
            if !hint.isEmpty { Text(hint).font(.system(size: 11)).foregroundStyle(Color.ink3) }
        }
    }
}

/// A labelled multi-line text box.
struct NoteBox: View {
    var label: String
    var hint: String = ""
    @Binding var text: String
    var lines: Int = 3
    var placeholder: String = ""
    /// Adds a Scan text button that reads a photo, scan or PDF and adds the words to the end of the box.
    var scannable = false
    /// Adds a Dictate button that types what the teacher says into the box, on this Mac.
    var dictatable = false
    /// Adds a Proofread button under the box. Not for wellbeing, behaviour, medical, adjustments or plan notes.
    var proofreads = false
    @State private var scanner = TextScanner()
    @State private var dictation = Dictation()
    @State private var undoable = UndoableChange()

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                FieldLabel(text: label, hint: hint)
                if scannable || dictatable { Spacer(minLength: 8) }
                if dictatable {
                    Button { Task { await toggleDictation() } } label: {
                        Label(dictation.isBusy ? "Stop" : "Dictate…", systemImage: dictation.isBusy ? "stop.circle.fill" : "mic")
                    }
                    .buttonStyle(.bordered).controlSize(.small)
                    .tint(dictation.isBusy ? Color.appRed : Color.appBlue)
                    .disabled(dictation.state == .stopping)
                    .help("Speak and your words are typed into this box. Nothing leaves this Mac.")
                    .accessibilityLabel(dictation.isBusy ? "Stop dictating" : "Dictate")
                    if dictation.state == .preparing {
                        ProgressView().controlSize(.small).accessibilityLabel("Getting ready")
                    }
                    if dictation.state == .listening {
                        Label("Listening", systemImage: "waveform")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Color.appRed)
                            .accessibilityLabel("Listening")
                    }
                }
                if scannable {
                    ScanTextButton(scanner: scanner)
                        .disabled(dictation.isBusy)
                }
            }
            if dictatable, case .failed(let why) = dictation.state {
                HStack(alignment: .top, spacing: 6) {
                    Label(why, systemImage: "exclamationmark.triangle")
                        .font(.system(size: 12)).foregroundStyle(Color.appRed)
                        .fixedSize(horizontal: false, vertical: true)
                    Button { dictation.cancel() } label: {
                        Image(systemName: "xmark").font(.system(size: 10)).frame(minWidth: 22, minHeight: 22).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.ink3)
                    .accessibilityLabel("Dismiss the message")
                    .help("Dismiss the message")
                }
            }
            if scannable && !scanner.error.isEmpty {
                HStack(alignment: .top, spacing: 6) {
                    Label(scanner.error, systemImage: "exclamationmark.triangle")
                        .font(.system(size: 12)).foregroundStyle(Color.appRed)
                        .fixedSize(horizontal: false, vertical: true)
                    Button { scanner.error = "" } label: {
                        Image(systemName: "xmark").font(.system(size: 10)).frame(minWidth: 22, minHeight: 22).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.ink3)
                    .accessibilityLabel("Dismiss the message")
                    .help("Dismiss the message")
                }
            }
            ZStack(alignment: .topLeading) {
                SpellCheckField(text: $text, minLines: lines, maxLines: lines + 6,
                                // Locked while listening, so the words heard cannot overwrite an edit.
                                isEditable: !dictation.isBusy, accessibilityLabel: label, undoable: undoable)
                if text.isEmpty && !placeholder.isEmpty {
                    Text(placeholder)
                        .font(.system(size: 13))
                        .foregroundStyle(Color.ink3)
                        .allowsHitTesting(false)
                }
            }
            .padding(8)
                .background(Color.fieldBG)
                .clipShape(RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Radius.field, style: .continuous).stroke(Color.fieldStroke, lineWidth: 0.5))
            if proofreads { ProofreadBar(text: $text, undoable: undoable).disabled(dictation.isBusy) }
        }
        .scanText(scannable, scanner: scanner) { text = TextScan.appending($0, to: text) }
        .onChange(of: text) { _, _ in
            if !scanner.error.isEmpty { scanner.error = "" }
            // Typing after a dictation failure clears its message.
            if case .failed = dictation.state { dictation.cancel() }
        }
        .onChange(of: dictation.text) { _, heard in
            // Words go after what is already typed, and show as they are heard.
            if dictatable && dictation.isBusy { text = heard }
        }
        .onDisappear { if dictatable { dictation.cancel() } }
    }

    private func toggleDictation() async {
        if dictation.isBusy {
            await dictation.stop()
        } else {
            await dictation.start(keeping: text)
        }
    }
}

struct LineField: View {
    var label: String
    var hint: String = ""
    @Binding var text: String
    var placeholder: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            FieldLabel(text: label, hint: hint)
            TextField(placeholder, text: $text)
                .textFieldStyle(.roundedBorder)
        }
    }
}

/// Wrapping row of toggle chips that edits a comma list.
struct ChipToggles: View {
    var options: [String]
    @Binding var value: String

    var body: some View {
        let on = listOf(value)
        FlowLayout(spacing: 6) {
            ForEach(options, id: \.self) { o in
                let isOn = on.contains(o)
                Button {
                    var cur = listOf(value)
                    if let i = cur.firstIndex(of: o) { cur.remove(at: i) } else { cur.append(o) }
                    value = options.filter { cur.contains($0) }.joined(separator: ", ")
                } label: {
                    Text(o)
                        .font(.system(size: 12, weight: .medium))
                        .padding(.vertical, 4)
                        .padding(.horizontal, 10)
                        .background(isOn ? Color.appBlue : Color.fill)
                        .foregroundStyle(isOn ? Color.onAccent : Color.primary)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Read-only chips.
struct ChipRow: View {
    var items: [String]
    var tinted: Bool = false
    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(items, id: \.self) { i in
                Text(i)
                    .font(.system(size: 12, weight: .medium))
                    .padding(.vertical, 3)
                    .padding(.horizontal, 9)
                    .background(tinted ? Color.appBlue.opacity(0.14) : Color.fill)
                    .clipShape(Capsule())
            }
        }
    }
}

/// A simple wrapping layout.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, usedW: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > 0 && x + sz.width > maxW {
                y += rowH + spacing
                x = 0
                rowH = 0
            }
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
            usedW = max(usedW, x - spacing)
        }
        return CGSize(width: usedW, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > bounds.minX && x + sz.width > bounds.maxX {
                y += rowH + spacing
                x = bounds.minX
                rowH = 0
            }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
        }
    }
}

// MARK: - Student photo

struct Avatar: View {
    @Environment(AppModel.self) private var model
    var student: Student
    var size: CGFloat
    /// When on, clicking a photo shows the whole photo larger.
    var enlargeable = false
    @State private var showLarge = false

    var body: some View {
        let img = model.photo(for: student.id)
        if enlargeable, img != nil {
            Button { showLarge = true } label: { circle(img) }
                .buttonStyle(.plain)
                .help("Show a larger photo")
                .accessibilityLabel("Show larger photo of \(student.fullName)")
                .popover(isPresented: $showLarge, arrowEdge: .bottom) { LargePhoto(student: student).coversStudentDetails() }
        } else {
            circle(img)
        }
    }

    private func circle(_ img: NSImage?) -> some View {
        ZStack {
            if let img {
                Image(nsImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(Circle())
            } else {
                Circle().fill(Color.fillStrong)
                Text(initials)
                    .font(.system(size: size * 0.38, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.ink2)
            }
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
    }

    private var initials: String {
        let a = student.first.first.map { String($0) } ?? "?"
        let b = student.surname.first.map { String($0) } ?? ""
        return (a + b).uppercased()
    }
}

/// The whole student photo, uncropped, at a size that is easy to see.
private struct LargePhoto: View {
    @Environment(AppModel.self) private var model
    var student: Student

    var body: some View {
        VStack(spacing: Space.gap) {
            if let img = model.fullPhoto(for: student.id) {
                Image(nsImage: img)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 380, maxHeight: 460)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.panel))
                    .accessibilityLabel("Photo of \(student.fullName)")
            } else {
                Text("Photo not found.").font(.body1).foregroundStyle(Color.ink2)
            }
            Text(student.fullName)
                .font(.hSection)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 380)
        }
        .padding(Space.card)
    }
}

// MARK: - Date binding helpers

/// Binds an ISO date string to a DatePicker.
func isoBinding(_ get: @escaping () -> String, _ set: @escaping (String) -> Void) -> Binding<Date> {
    Binding<Date>(
        get: {
            guard let (y, m, d) = Cal.parts(get()) else { return Date() }
            var c = DateComponents()
            c.year = y; c.month = m; c.day = d; c.hour = 12
            return Calendar.current.date(from: c) ?? Date()
        },
        set: { date in
            let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
            set(Cal.make(c.year ?? 1970, c.month ?? 1, c.day ?? 1))
        }
    )
}

func tintedBlock(_ tone: Tone, release: Bool) -> some View {
    ZStack {
        tone.tintColor
        if release {
            Stripes(color: Color.veil.opacity(0.55))
        }
    }
}

/// Diagonal stripes used on release (specialist) blocks.
struct Stripes: View {
    var color: Color
    var body: some View {
        Canvas { ctx, size in
            let step: CGFloat = 14
            var x: CGFloat = -size.height
            while x < size.width + size.height {
                var p = Path()
                p.move(to: CGPoint(x: x, y: size.height))
                p.addLine(to: CGPoint(x: x + size.height, y: 0))
                ctx.stroke(p, with: .color(color), lineWidth: 5)
                x += step
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Small helpers

/// Turns a flag on for a moment, then off again. For "Copied" and "Reloaded" labels.
@MainActor
func flash(_ flag: Binding<Bool>, seconds: Double = 1.6) {
    flag.wrappedValue = true
    Task {
        try? await Task.sleep(for: .seconds(seconds))
        flag.wrappedValue = false
    }
}

/// A small capitals heading above a block, such as LEARNING INTENTION.
struct SectionLabel: View {
    var text: String
    var color: Color = .ink2
    init(_ text: String, color: Color = .ink2) { self.text = text; self.color = color }

    var body: some View {
        Text(text.uppercased()).font(.system(size: 10.5, weight: .bold)).tracking(0.6).foregroundStyle(color)
    }
}

/// A delete button that needs a second click, so a stray click does not remove anything.
struct DeleteButton: View {
    var action: () -> Void
    @State private var armed = false

    var body: some View {
        Button {
            if armed { action() } else { armed = true }
        } label: {
            Text(armed ? "Click again" : "Delete")
                .font(.system(size: 12))
                .foregroundStyle(armed ? Color.appRed : Color.ink2)
                .padding(.horizontal, 4)
                .frame(minHeight: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(armed ? "Click again to confirm delete" : "Delete")
        .help(armed ? "Click again to delete" : "Delete this entry")
    }
}
