import Foundation
import FoundationModels

// MARK: - Proofreading
//
// Fixes spelling, grammar and punctuation in a note or a report comment, with the on-device model.
// It runs only when the teacher presses Proofread, the result is checked in code (`ProofreadCheck`),
// and nothing changes until the teacher chooses Use.

enum Proofreader {
    struct Problem: Error { var message: String }

    static let limit = 4000

    @MainActor
    static func proofread(_ db: Database, _ text: String) async throws -> String {
        let source = text.trimmed
        guard source.count <= limit else {
            throw Problem(message: "This is too long to proofread in one go. The underlines still show spelling and grammar.")
        }
        let names = db.roster.flatMap { [$0.first, $0.surname, $0.preferred] }
        // The setting for changing text the teacher wrote, rather than writing something new.
        let model = SystemLanguageModel(guardrails: .permissiveContentTransformations)
        let session = LanguageModelSession(model: model, instructions: """
            You proofread a teacher's writing. Correct spelling, grammar and punctuation, using Australian English \
            spelling. Change as few words as you can. Keep the meaning, tone, names, numbers, line breaks and any \
            symbols at the start of a line exactly as they are. Do not add, remove or answer anything. Reply with \
            the corrected text only.
            """)
        let r = try await session.respond(to: "Text to proofread:\n" + source, options: GenerationOptions(sampling: .greedy))
        try Task.checkCancellation()
        // The model can leave spaces at the ends of lines.
        let fixed = r.content.trimmed.replacingOccurrences(of: #"[ \t]+\n"#, with: "\n", options: .regularExpression)
        guard ProofreadCheck.isSafe(original: source, fixed: fixed, names: names) else {
            throw Problem(message: "The suggestion changed more than spelling and grammar, so it was not shown. Your words are unchanged.")
        }
        return fixed
    }

    static func message(for error: Error) -> String {
        (error as? Problem)?.message ?? Intelligence.message(for: error)
    }
}
