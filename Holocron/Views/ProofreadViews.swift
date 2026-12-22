import SwiftUI

/// Proofread, under a note or a report box. It shows the corrected text with the changes marked.
/// The box changes only when the teacher chooses Use.
struct ProofreadBar: View {
    @Environment(AppModel.self) private var model
    @Binding var text: String
    /// Shared with the box, so Undo can take Use back.
    var undoable: UndoableChange
    @State private var source = ""
    @State private var fixed = ""
    @State private var message = ""
    @State private var working = false
    @State private var task: Task<Void, Never>? = nil

    var body: some View {
        if Intelligence.can(.proofread, model.db) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    if working {
                        ProgressView().controlSize(.small).accessibilityHidden(true)
                        Text("Proofreading…").font(.label).foregroundStyle(Color.ink2)
                        Button("Stop") { reset() }.buttonStyle(.link).font(.label)
                            .accessibilityLabel("Stop proofreading")
                    } else {
                        Button { start() } label: { Label("Proofread", systemImage: "text.badge.checkmark").font(.label) }
                            .buttonStyle(.link)
                            .disabled(text.trimmed.isEmpty)
                            .help("Apple Intelligence checks spelling and grammar on this Mac. Nothing changes until you choose Use.")
                        if !message.isEmpty {
                            Text(message).font(.label).foregroundStyle(Color.ink2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 0)
                }
                if !fixed.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Suggested").font(.labelSemibold).foregroundStyle(Color.ink2)
                        Text(marked).font(.body1)
                            .accessibilityLabel(fixed)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 8) {
                            Button("Use") { use() }.buttonStyle(.borderedProminent)
                            Button("Keep mine") { reset() }
                        }
                        .controlSize(.small)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.fillFaint)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
                }
            }
            // The words have changed, so an old suggestion no longer fits them.
            .onChange(of: text) { if text != source { reset() } }
            .onDisappear { reset() }
        }
    }

    /// The change like tracked changes: words taken out are struck through, new words are bold and underlined.
    private var marked: AttributedString {
        var out = AttributedString()
        for (i, m) in ProofreadCheck.marks(original: source.trimmed, fixed: fixed).enumerated() {
            if i > 0 { out += AttributedString(" ") }
            var word = AttributedString(m.word)
            switch m.mark {
            case .same: break
            case .added:
                word.font = .body1Semibold
                word.underlineStyle = .single
            case .removed:
                word.foregroundColor = .ink2
                word.strikethroughStyle = .single
            }
            out += word
        }
        return out
    }

    private func start() {
        reset()
        source = text
        working = true
        task = Task {
            do {
                let r = try await Proofreader.proofread(model.db, source)
                if Task.isCancelled { return }
                if r == source.trimmed { message = "No changes suggested." } else { fixed = r }
                AccessibilityNotification.Announcement(fixed.isEmpty ? message : "Suggestion ready").post()
            } catch {
                if Task.isCancelled { return }
                message = Proofreader.message(for: error)
            }
            working = false
        }
    }

    private func use() {
        guard text == source else { reset(); return }
        undoable.text = fixed
        text = fixed
        reset()
    }

    private func reset() {
        task?.cancel()
        task = nil
        working = false
        fixed = ""
        message = ""
        source = ""
    }
}

/// A report comment box: spelling and grammar underlined as you type, with Proofread under it.
/// Give it an `id` for the student and semester, so Undo never brings back another student's words.
struct ReportTextBox: View {
    var label: String
    @Binding var text: String
    var lines: Int
    @State private var undoable = UndoableChange()

    var body: some View {
        SpellCheckField(text: $text, minLines: lines, maxLines: lines + 14, accessibilityLabel: label, undoable: undoable)
            .textBox()
        ProofreadBar(text: $text, undoable: undoable)
    }
}
