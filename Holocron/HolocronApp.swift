import SwiftUI
import AppKit

@main
struct HolocronApp: App {
    @State private var model: AppModel
    /// Australian dates, with 24-hour time in every time box.
    private let auLocale = Locale(identifier: "en_AU@hours=h23")
    private let auCalendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "en_AU")
        c.timeZone = .current
        c.firstWeekday = 2
        return c
    }()

    init() {
        // Light mode only, by choice.
        NSApplication.shared.appearance = NSAppearance(named: .aqua)
        let m = AppModel()
        m.whatsNew = WhatsNew.pending()
        _model = State(initialValue: m)
        IntentHost.model = m
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(\.locale, auLocale)
                .environment(\.calendar, auCalendar)
                .preferredColorScheme(.light)
                .frame(minWidth: 520, minHeight: 480)
        }
        .defaultSize(width: 1280, height: 860)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Student…") { model.sheet = .newStudent }
                    .keyboardShortcut("n", modifiers: .command)
                    .disabled(model.sheet != nil || !model.isEnabled(.students))
                Button("Add Class List…") { model.sheet = .classList }
                    .disabled(model.sheet != nil || !model.isEnabled(.students) || !model.canWrite(.students))
                Button("Log Note…") { model.nav = .quick }
                    .keyboardShortcut("l", modifiers: .command)
                    .disabled(model.sheet != nil || !model.isEnabled(.quick))
                Button("Import Results…") { chooseResultsFile(model) }
                    .disabled(model.sheet != nil || !model.isEnabled(.assess) || !model.folderOK)
            }
            AppCommands(model: model)
            ClassCommands(model: model)
            CommandGroup(replacing: .undoRedo) {
                Button(model.undoName.map { "Undo \($0)" } ?? "Undo") { model.undo() }
                    .keyboardShortcut("z", modifiers: .command)
                Button(model.redoName.map { "Redo \($0)" } ?? "Redo") { model.redo() }
                    .keyboardShortcut("z", modifiers: [.command, .shift])
            }
            CommandGroup(before: .sidebar) {
                Button(model.detailsHidden ? "Show Student Details" : "Hide Student Details") { model.setDetailsHidden(!model.detailsHidden) }
                    .keyboardShortcut("h", modifiers: [.command, .shift])
                Divider()
            }
            CommandMenu("Go") {
                ForEach(model.sidebarOrder) { item in
                    if model.isEnabled(item) {
                        if let digit = item.shortcutDigit {
                            Button(item.title) { model.nav = item }
                                .keyboardShortcut(KeyEquivalent(digit), modifiers: .command)
                        } else {
                            Button(item.title) { model.nav = item }
                        }
                    }
                }
                Divider()
                Button("Jump to…") { model.sheet = .jump }
                    .keyboardShortcut("k", modifiers: .command)
                    .disabled(model.sheet != nil)
                Divider()
                Button(model.stepUnit.map { "Previous \($0)" } ?? "Previous") { model.step(-1) }
                    .keyboardShortcut("[", modifiers: .command)
                    .disabled(!model.canStep(-1))
                Button(model.stepUnit.map { "Next \($0)" } ?? "Next") { model.step(1) }
                    .keyboardShortcut("]", modifiers: .command)
                    .disabled(!model.canStep(1))
                Button("Go to Today") { model.goToday() }
                    .keyboardShortcut("t", modifiers: .command)
            }
            CommandGroup(after: .pasteboard) {
                Button("Copy Day as Rich Text") { model.copyDay(model.cursor) }
                    .keyboardShortcut("c", modifiers: [.command, .option])
                    .disabled(model.nav != .today)
            }
            CommandGroup(replacing: .printItem) {
                Button("Print Week…") { PrintWeek.open(model: model) }
                    .keyboardShortcut("p", modifiers: .command)
                    .disabled(model.nav != .week)
                Button("Save Week as PDF…") { PrintWeek.save(model: model) }
                    .keyboardShortcut("p", modifiers: [.command, .shift])
                    .disabled(model.nav != .week)
            }
            CommandGroup(after: .saveItem) {
                Button("Reload from folder") { model.reloadFromFolder() }
                .keyboardShortcut("r", modifiers: [.command, .shift])
            }
            HelpCommands(model: model)
        }

        WindowGroup("Class screen", id: "classscreen", for: ClassTarget.self) { $target in
            if let t = target {
                ClassScreenView(initial: t)
                    .environment(model)
                    .environment(\.locale, auLocale)
                    .environment(\.calendar, auCalendar)
                    .preferredColorScheme(.light)
                    .frame(minWidth: 700, minHeight: 480)
            }
        }
        .defaultSize(width: 1180, height: 760)

        Settings {
            SettingsView()
                .environment(model)
                .environment(\.locale, auLocale)
                .environment(\.calendar, auCalendar)
                .preferredColorScheme(.light)
                .frame(minWidth: 720, idealWidth: 780, minHeight: 500, idealHeight: 600)
        }

        Window("Holocron Help", id: "help") {
            HelpView()
                .environment(model)
                .environment(\.locale, auLocale)
                .environment(\.calendar, auCalendar)
                .preferredColorScheme(.light)
        }
        .defaultSize(width: 920, height: 680)
    }
}


/// Application menu items. Settings itself lives in the Settings scene, so Cmd+, and the app menu item come for free.
struct AppCommands: Commands {
    var model: AppModel
    @Environment(\.openSettings) private var openSettings

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About Holocron") { AboutPanel.show() }
        }
        CommandGroup(after: .appInfo) {
            Button("Check for Updates…") {
                UserDefaults.standard.set(SettingsTab.updates.rawValue, forKey: "settingsTab")
                openSettings()
                model.updater.check(userInitiated: true)
            }
        }
    }
}

/// File, then Class: switch between classes, add one or manage the list.
struct ClassCommands: Commands {
    var model: AppModel
    @Environment(\.openSettings) private var openSettings

    var body: some Commands {
        CommandGroup(before: .newItem) {
            Menu("Class") {
                ClassMenuItems(model: model, openSettings: openSettings)
            }
            Divider()
        }
    }
}
