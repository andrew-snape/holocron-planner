# Holocron: class switcher

1 Dec 2026. **Built** (not committed): see "What was built" at the end. Run two classes from one copy of Holocron. A **Class** submenu at the top of the File menu switches between them, and the open class always shows in the window.

## What it is

- **One class open at a time.** Switching saves everything, then opens the other class.
- **The classes share the school's set-up:** bell times, subjects (lesson types with their colours and icons), terms and non-teaching days. Change a bell time once and both classes have it.
- **Each class keeps its own:**
  - timetable, day changes and day plans, so lessons can sit at different times
  - lessons
  - students and everything about them
  - settings, to-do and hours
- **Not in scope:** both classes open at once in two windows. That needs two copies of `AppModel`, and Siri (`IntentHost.model`) and the Settings window only know about one.

## What the classes share

| Shared, in the school folder | Each class, in its own folder |
|---|---|
| `periods` (bell times) | `timetable`, `dayplan`, `dayoverrides`, `lessons` |
| `subjects` (lesson types, colour, icon) | `units`, `rubrics`, `devotion`, `quotes` |
| `terms` | every student table, `settings`, `todo`, `dottl`, `classsteps`, `needs`, `docs`, `prompts`, photos, recordings, work |
| `nonteaching` | |

**Assumed, please check:**
- Terms and non-teaching days are shared, because both classes are at the same school.
- Units, rubrics, devotions and quotes belong to each class.

Moving a table from one column to the other is a one-line change in `TableName`.

## How it is built: the planner folder, made smaller

Holocron already routes some tables to a second folder: the planner folder (`DataFolder.plannerURL`, `TableName.isPlanner`, `DataFolder.root(for:)`). That code is tested and already has the right safety rules:

- iCloud placeholder handling
- the AI guide copy for the second folder
- merge checks
- "a shared folder is only ever disconnected, never cleared" in Start over and year end

The switcher reuses it:

- **`isSchool` is added beside `isPlanner`** and covers only the four shared tables. It decides where a file lives. `isPlanner` still decides what Import, year end and Start over call the planner, so "clear just the planner" still clears the timetable and lessons.
- **The planner folder becomes the school folder.** Every class points at the same one.
- `DataFolder.root(for:)` stays the only place that routes a table.

**This changes phase 2 of the one-folder plan** ([holocron-one-folder-plan.md](holocron-one-folder-plan.md)):

- **Keep:** `plannerURL` and the routing, now driven by `isSchool`.
- **Private lessons:** the code is left in place and does nothing after the move. Settings no longer shows Privacy. Removing the code is a separate reviewed change.

## Order of work, and why

1. **Run the one-folder move as it is** (`scripts/one-folder.sh`, then `--apply`).
   - Your planner folder holds 12 tables today.
   - If a script moved only some of them out while the current app still has the planner folder saved, the app would make blank files in their place.
   - So the move puts everything in one folder first, which the current app reads safely.
2. **Build this version.**
3. **Set up the school folder in the app.** When you add the second class, Holocron offers to set up a school folder and does this in order:
   1. Makes a new school folder.
   2. Copies `periods`, `subjects`, `terms` and `nonteaching` into it and checks each copy.
   3. Moves the class folder's copies of those files into its `Holocron archive`.
   4. Saves the school folder path.

   If any step fails, every file goes back. Nothing is deleted.

## Where things are kept

| Item | Where |
|---|---|
| List of classes | `UserDefaults`, key `classList`: `{ name, path }` for each. On this Mac only. No student data. |
| Open class | `dataFolderPath` (unchanged), so older copies and the script keep working. |
| School folder | `plannerFolderPath` (the same key), used by every class. |
| First run after update | The current folder becomes the first class. Its name comes from the folder above it, for example "6AS 2026". |

Suggested layout. Each class has its own parent folder, so each has its own `Holocron archive`:

```
Teaching/Schools/My School/
  Holocron school/            periods subjects terms nonteaching
  6AS 2026/Holocron/          class folder
  6AS 2026/Holocron archive/
  5B 2026/Holocron/
  5B 2026/Holocron archive/
```

Add Class refuses a folder whose archive would be shared with another class. `archiveRoot` is not moved.

## Renaming or removing a shared subject or period

Lessons, timetable rows, results, lesson notes and report judgements refer to a subject **by name**, and timetable rows refer to a period **by number**. Renaming "Maths" in 6AS updates 6AS straight away (`Database.renameSubject`), but 5B's files are closed.

Holocron never writes into a class that is not open. Instead:

- **On rename or removal,** Holocron reads the other classes' timetables and lessons without changing them. If they use the name, it says so: "5B also uses Maths. You will be asked to match it when you next open 5B."
- **When a class opens,** Holocron looks for subject names or period numbers that are no longer in the shared lists. A banner shows them: "5B uses a subject that is no longer in the list: Maths."
- **Match** renames each one to a subject from the list through the normal save, with undo and every safety rule.
- **Leave** keeps the rows as they are. They show in grey, as an unknown subject does today.
- One check covers renames, removals and edits made by hand in the CSV. No new file is needed.

Changing a bell time, colour or icon needs none of this, because nothing refers to them.

## The menu and the window

**File menu** (inside the existing `CommandGroup(replacing: .newItem)` in [HolocronApp.swift](../Holocron/HolocronApp.swift)):

```
File
  Class                  >  ✓ 6AS            Ctrl+Cmd+1
                              5B             Ctrl+Cmd+2
                              ─────────
                              Add Class…
                              Manage Classes…
  ─────────
  New Student…           Cmd+N
  Log Note…              Cmd+L
  Import Results…
```

- A check mark shows the open class.
- Ctrl+Cmd+1 to 9 switch class, because Cmd+1 to 9 are already used by Go.

**Always visible**, because teaching from the wrong class is the real risk:

- `.navigationSubtitle(model.className)`, so "6AS" shows under the screen name in the title bar.
- A toolbar menu next to the Settings gear, labelled with the class name, with the same items. It shows only when there are two or more classes.
- The Class screen title shows the class too.

## Switching

`AppModel.switchClass(to:)`:

1. **Refuse, with a toast that says why,** when:
   - a sheet is open
   - there are merge conflicts or a failed save
   - a draft or dictation is running
   - an import, results import, year end or Start over is running
   - the other class's folder is missing or still downloading from iCloud
2. `flushOrStop()`. Stop if anything could not be saved.
3. **Close Class screen windows.** A `ClassTarget` holds only a date and a period, so a popped-out board would redraw with the other class's roll.
4. **Forget the open class's state in memory:**
   - Clear undo and redo for every table. `Database.load` only clears a table it reads, and a table that failed to read is skipped.
   - Discard warmed sessions (`WarmSessions.discard(prefix:)`) and cancel drafts through their run tokens.
   - Clear `imageCache`, `noPhoto`, `selectedStudent`, `termSubject`, `lastLessonSubject`, `quoteKey`, `devotionDate` and `weekFilter`.
5. **Open the other class.** Build `DataFolder(url: classURL, plannerURL: schoolURL)`, then `loadAll`. This is `useFolder`, keeping the school folder on purpose.
6. **Run the subject and period check** above. Toast: "Opened 5B".
7. **Keep `nav` and the date,** so switching on Today shows the other class's Today.

## Adding and managing classes

**Add Class…** opens a `SheetFrame` sheet:

- **Name** (required, unique).
- **Folder:** an existing Holocron folder, or a new one.
- **Timetable:**
  - **Start blank.** Bell times and subjects come from the school folder.
  - **Copy this class's timetable to start from.** Copies only `timetable`, then you move the lessons to their own times.
- **For the second class only:** Holocron offers to set up the school folder (see Order of work).
- **An existing folder that has its own** `periods`, `subjects`, `terms` or `nonteaching`:
  - It is told which ones differ from the school folder.
  - Its copies are moved into its archive before the school ones are used.

**Manage Classes…** opens Settings, then Folders, where the planner folder section becomes:

- **Classes:**
  - rename and reorder (which sets the shortcuts)
  - show in Finder
  - remove from the list, with a confirmation that says the files are not touched
  - The open class cannot be removed.
- **School folder:** show in Finder, and choose a different one.

## Other parts of Holocron

| Area | Change |
|---|---|
| Start over, year end | Act on the open class. The school folder is never cleared, as a shared planner folder is today. Confirmations name the class ("Start over 5B"). Year end copies the school files into the class's archive. |
| Import | Bringing in a planner from another folder imports the class tables, and offers the school tables separately with a warning that every class uses them. |
| Siri and Shortcuts | Answer for the open class. With two or more classes, the answer starts with its name ("6AS: Maths next, 11:20"). |
| AI guide | The school folder gets the guide that the planner folder gets today. Each class folder describes its own tables and says where the school folder is. Check the recipes in `AIGuide.swift`. Add a recipe for renaming a subject across classes. |
| `@AppStorage` preferences, update check | Stay app-wide. |
| Weather town | Stored in each class's `settings.csv`. |
| Hours | Each class counts its own. Adding them up across classes is not in this change. |
| Docs | `CLAUDE.md` (Planner folder versus student folder becomes School folder versus class folder), `AGENTS.md`, `docs/DATA.md`, `docs/ARCHITECTURE.md`, `README.md`. |
| `CHANGELOG.md` | "You can now keep more than one class. Switch between them from File, then Class. Classes share bell times, subjects, terms and non-teaching days." |

## Steps

1. Run the one-folder move and check it.
2. Add `isSchool` with four tables, route by it, and rename the planner folder to the school folder in the UI. Add a gate so a folder still in the old layout is neither read nor written.
3. `ClassList` in `Holocron/Core/ClassList.swift`: load, save, first run, the archive check and setting up the school folder. It needs only Foundation, so test it with `swiftc` against temporary folders.
4. The subject and period check, read-only, in `Core`, with the same kind of test.
5. `AppModel.switchClass(to:)` and the refusals.
6. The File, then Class submenu, the subtitle and the toolbar menu.
7. The Add Class sheet, the Match banner, and Classes and School folder in Settings, then Folders.
8. Track Class screen windows and close them on switch.
9. Siri prefix, class names in confirmations, the AI guide, docs and CHANGELOG.
10. Run the `code-reviewer` agent, because this changes which folder each file is read from and written to. Then run `ui-design-check`.

## Testing

On made-up folders only, never the real ones:

- **Saving and undo:**
  - Switch with an unsaved edit. The edit lands in the first class.
  - Switch while a save is failing. The switch is refused.
  - Make an edit, switch, then Undo. Nothing changes in the second class.
- **Shared tables:**
  - Change a bell time in 6AS, switch to 5B. 5B shows the new time.
  - Rename a subject in 6AS. 5B's files are unchanged. Opening 5B shows the Match banner, and Match renames 5B's lessons, timetable and results.
  - Remove a period used by 5B. 5B shows the banner on opening. Its rows are kept.
  - Start over and year end in one class. The school folder is unchanged.
- **Setting up the school folder:**
  - A copy fails partway. Every file goes back.
  - A school file is still downloading from iCloud. Holocron waits and never creates it blank.
- **Windows and tasks:**
  - A Class screen window is open. It closes on switch.
  - A report draft is running. The switch is refused.
- **Managing classes:**
  - Remove a class from the list. Its files are unchanged.
  - Add a class whose folder shares a parent with another class. It is refused.

## What was built (1 Dec 2026)

- **Core.** `TableName.isSchool`; `DataFolder.root(for:)` routes by it; `DataFolder.oldLayoutTables()`. `Core/ClassList.swift` holds `ClassList`, `SchoolFolder` and `ScheduleGaps`. Tested with `swiftc` on made-up folders (37 checks: routing, the old-layout check, the list, the archive rule, copy in with iCloud wait and roll back, moving the class copies, and the gap finder).
- **AppModel.** `switchClass`, `forgetClassState` (empties every table, undo, merge state, caches and warmed sessions), `addClass`, `renameClass`, `moveClass`, `removeClass`, `useSchoolFolder` (copy, check, connect, move the class copies, roll back), the subject match banner, and a warning when a renamed subject is used in another class. `loadAll` stops for an old layout folder.
- **Views.** `Views/ClassViews.swift`: File, then Class (Control+Command+1 to 9), the toolbar class menu, the title bar subtitle, Add Class, the match banner, and Classes in Settings, then Folders. `holdsClass(_:)` on Start over, year end, Import and the report draft sheets. Popped-out Class screens close on a switch.
- **Changed behaviour.** Start over never disconnects or clears the school folder. Year end always copies it. Import leaves the school files alone unless ticked. Privacy is gone from Settings. Siri answers start with the class name when there are two or more classes.
- **Not done here.** Removing the private-lesson code. Running `scripts/one-folder.sh` on the real folders: the teacher does that, with Holocron quit, before opening this build.
