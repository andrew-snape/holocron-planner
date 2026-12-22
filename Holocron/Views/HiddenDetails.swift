import SwiftUI

// MARK: - Hide student details
//
// Covers student records, results and work, for when the screen can be seen by the class.
// The covered screen stays as it was, so nothing half typed is lost.

private struct StudentDetailsCover: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var sheet: Bool

    func body(content: Content) -> some View {
        let hidden = model.detailsHidden
        content
            .disabled(hidden)
            .opacity(hidden ? 0 : 1)
            .allowsHitTesting(!hidden)
            .accessibilityHidden(hidden)
            .overlay {
                if hidden {
                    VStack {
                        EmptyNote(title: "Student details are hidden",
                                  message: model.classScreens.isEmpty ? "Nothing has been changed or lost."
                                      : "A Class screen is open, so they are covered in case the class can see.",
                                  actionTitle: "Show student details") { model.setDetailsHidden(false) }
                        if sheet { Button("Close") { dismiss() }.keyboardShortcut(.cancelAction) }
                        Spacer(minLength: 0)
                    }
                    .padding(40)
                }
            }
    }
}

extension View {
    /// Covers this screen while student details are hidden. A sheet also gets a Close button.
    func coversStudentDetails(sheet: Bool = false) -> some View { modifier(StudentDetailsCover(sheet: sheet)) }
}

/// The toolbar button that hides or shows student details.
struct HideDetailsButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let hidden = model.detailsHidden
        Button { model.setDetailsHidden(!hidden) } label: {
            Label(hidden ? "Show student details" : "Hide student details", systemImage: hidden ? "eye.slash.fill" : "eye")
        }
        .help((hidden ? "Show" : "Hide") + " student records, results, work and recent notes (Shift+Cmd+H)")
    }
}
