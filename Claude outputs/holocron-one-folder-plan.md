# Holocron: one folder for everything

17 Nov 2026. One teacher uses Holocron. Sharing the planner with colleagues will be handled outside the app, so the shared planner folder and the private-lesson split can go.

## What is there now

Checked read-only. Only counts and checksums were read, no row contents.

| | Path | Holds |
|---|---|---|
| Student folder | `~/Documents/Teaching/Schools/My School/6AS 2026/Holocron` (Documents syncs to iCloud) | Student tables, settings, to-do, hours, Class screen files, `lessonsprivate.csv`, `devotion.csv`, `quotes.csv`, `photos/`, `recordings/`, `work/`, `outputs/` |
| Planner folder | `iCloud Drive/Holocron/data/Planner` | The 12 planner tables, plus an older `devotion.csv` and `quotes.csv` |
| Leftover | `iCloud Drive/Holocron/data/Students` | Empty |

What the counts show:

- **Devotion and quotes:** the copies in the two folders are byte for byte the same. Private Devotion is on, so Holocron reads the student copy.
- **Private subjects:** Devotion, Circle Time and DOTTL keep their lessons in `lessonsprivate.csv`.
- **`lessonsprivate.csv`:** 36 rows, all shown in Holocron.
- **`lessons.csv`:**
  - 144 rows in all. 108 are shown in Holocron.
  - 36 are hidden copies for the private subjects. 35 of them match a private row exactly.
  - 1 is an older Devotion, Circle Time or DOTTL lesson that exists only in `lessons.csv`. It is not shown in Holocron today.
- **Clashes:** no shown lesson shares a date and period with another. The two files can be joined safely.
- **iCloud downloads:** no file is waiting to download.

## Options

### A. One flat folder (recommended)

Every CSV in one folder, as Holocron does when no planner folder is chosen.

- **Works with the app as it is today.** With no planner folder saved, `DataFolder.root(for:)` already sends every table to the student folder.
- The script does the move. The code clean-up can follow later, at any pace.
- **Folder:** keep the current student folder, or move it out of `6AS 2026` (named for this year) with `--to`. An example is `~/Documents/Teaching/Holocron`. Year end already archives the year, so one folder that lasts across years fits better.

### B. One folder with subfolders

```
Holocron/
  Planner/    subjects periods timetable dayplan lessons rubrics terms nonteaching dayoverrides units devotion quotes
  Class/      students assessments taskdone plannotes wellbeing behaviour lessonnotes reportjudge reportcomment
              strandcomments interviews work groups, plus photos/ recordings/ work/
  Board/      classsteps needs docs prompts
  Me/         settings todo dottl
```

- Tidier to browse in Finder.
- **Needs app changes first:**
  - `DataFolder.root(for:)` and `fileURL`, the year end archive, Start over and Import
  - iCloud placeholder handling, the AI guide recipes, the merge snapshots and `Holocron archive`
- That is a lot of file-handling code to change for a tidier view.
- **If wanted later:** do A now, then B as a second, small move script once the app reads subfolders.

### C. A folder per school year

```
Holocron/
  subjects.csv periods.csv timetable.csv rubrics.csv units.csv prompts.csv devotion.csv quotes.csv settings.csv todo.csv
  2026/  terms lessons dayplan dayoverrides nonteaching classsteps needs docs dottl students and all student files, photos, work
  2027/  ...
```

- Year end becomes "start the 2027 folder", with no archive move.
- **It is the biggest change:**
  - every table would need a year
  - units and devotions would need to work across years
  - Import, Start over and the hours totals would all change
- Not suggested now.

## Recommended steps

1. **Run the report.** Quit Holocron, then run `scripts/one-folder.sh`. It reads Holocron's saved folders and prints what it would do. Nothing is changed.
2. **Apply.** Run `scripts/one-folder.sh --apply`. To move to a new place as well, run `scripts/one-folder.sh --to ~/Documents/Teaching/Holocron --apply`. With `--to`, the old student folder is copied and left untouched.
3. **Check.** Open Holocron and check Today, Week, Devotion and a Circle Time lesson.
4. **Clean up.** Once happy, delete `iCloud Drive/Holocron/data/Planner` and the empty `data/Students` yourself. The script never deletes anything.
5. **Code clean-up.** A separate change, below.

### What the script does

| Step | Detail |
|---|---|
| Safety checks | Reads every file with Holocron's own checks (no UTF-16, known columns, private flags in any case) and stops on one it cannot read. Stops if Holocron is open, a file is still in iCloud, `--to` is not empty, or two shown lessons share a date and period. Also stops if it looks like it has run before. |
| Backup | Copies every CSV from both folders into `Holocron archive/Before one folder <time>/` and checks each copy by SHA-256 before changing anything. |
| Planner tables | Copied into the one folder. Where both folders hold a table, it keeps the copy Holocron reads today. That is the planner copy, except `devotion.csv` and `quotes.csv` while private Devotion is on. |
| Lessons | `lessonsprivate.csv` is joined into `lessons.csv`. A hidden row is kept when its date and period is free. A hidden row that differs from a shown lesson is saved as `lessons-left-out.csv` in the backup, and `--apply` stops unless `--allow-left-out` is added. `lessonsprivate.csv` is then moved into the backup. |
| Settings | `private_devotion` and `private_subject_*` are removed, so the current app does not look for `lessonsprivate.csv` again. |
| Checks and undo | Every write is atomic and read back. Any failure puts every file back. |
| Holocron's settings | Only after everything checks out: `plannerFolderPath` is removed, and `dataFolderPath` is set when `--to` is used. |
| Untouched | The planner folder, `outputs/`, photos, recordings and work files. |

The script was tested on made-up folders in a temporary directory. The tests covered quoted commas and line breaks, hidden and orphaned lessons, differing copies, a waiting iCloud file, running twice, a non-empty `--to`, and a write failure that rolled back. The `code-reviewer` agent reviewed it, and its findings are fixed. It has not been run on the real folders.

## Code clean-up after the move (phase 2)

> **Changed 1 Dec 2026 by the class switcher plan** ([holocron-class-switcher-plan.md](holocron-class-switcher-plan.md)):
> - **Keep** `plannerURL` and `DataFolder.root(for:)`.
> - **Add** `isSchool` beside `isPlanner`, covering only `periods`, `subjects`, `terms` and `nonteaching`, so two classes can share them. `isPlanner` stays for the Import, year end and Start over scopes.
> - Done in the class switcher: the folder settings, the planner messages, the Privacy pane and the AI guide.
> - **Still to remove,** in its own reviewed change: `lessonsprivate`, `mergeLessons`, the private switches and `privateTables`. They do nothing after the move.

Remove, in one reviewed change:

- **Folders:**
  - `DataFolder.plannerURL` and `privateTables`
  - the planner folder setting in Settings, then Folders
  - `AppModel.plannerKey` and the planner messages
- **Private lessons:**
  - `TableName.lessonsprivate`
  - `AppModel.mergeLessons` with its hidden-row handling
  - the private subject switches
  - the private Devotion switch (`setPrivateDevotion`)
- **`TableName.isPlanner`:** keep it only if it still groups tables for the AI guide, or remove it.
- **AI guide:**
  - Make it one guide in one folder. Today there is a planner copy and a student copy.
  - The Describe Holocron Shortcuts action must still leave out student information.
  - Check the recipes in `AIGuide.swift`.
- **Docs:**
  - Change the Data safety rules in `CLAUDE.md` (Planner folder versus student folder, Private lessons) and `AGENTS.md`.
  - Update `docs/DATA.md` and `docs/ARCHITECTURE.md`.
  - Update the File coordination notes in `docs/ROADMAP.md`.
  - Add a CHANGELOG bullet.
- **Keep:**
  - the name masking in `LessonDrafter`, because lesson text can still leave the Mac through your own sharing
  - Siri's student-name rules
- **Older copies of Holocron** on another Mac would still work with the one folder, because they read it as "no planner folder chosen".
- Run the `code-reviewer` agent before committing.
