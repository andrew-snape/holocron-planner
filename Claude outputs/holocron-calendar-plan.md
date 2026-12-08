# Holocron calendar plan: Events

Written 9 Dec 2026. A detailed plan for item 2.13 Events and duties in [holocron-teacher-plan.md](holocron-teacher-plan.md), which sketched `events.csv` (`date, start, end, title, kind`). This plan builds on that and makes the choices it left open.

## What you'll get

- Add an event in a few seconds: assembly, staff meeting, yard duty, incursion, excursion, parent meeting, a due date or anything else. Give it a date, an optional start and end time, a title, a kind and a note.
- Yard duty and other regular things can repeat every week or every Week A or Week B, until a date you choose.
- Events show up where you already look: dots on the sidebar mini calendar, a list on Today, the Week grid header, Print week, and (only if you switch it on) the Class screen.
- A new Events screen under Plan shows a month at a time, with a list of what is coming up.
- Everything stays in a plain CSV file in the class folder, like the rest of Holocron. Nothing leaves the Mac.

In the app this is called **Events**, not Calendar. Settings already has a pane called Calendar (terms and days off), and two things with the same name would be confusing.

## Choices made (with reasons)

| Question | Choice | Why |
|---|---|---|
| Which folder? | **Class folder** (`isSchool` false) | Titles like "SSG with a parent" or "Meet Mum re: reading" often include student names. The school folder's AI guide must hold no student information. The cost: with two classes open in the same year, an assembly would have to be added to each. That is rare for one teacher, so it is worth it. |
| Part of the planner? (`isPlanner`) | **Yes** | Import (planner) and Start over (planner only) then treat events with the lessons and timetable, which is where a dated school-year item belongs. Year end copies every table, so events are archived either way. |
| Columns | `id, date, start, end, title, kind, note, repeat, until` now. `hours` and `done_hours` are added with Phase 3 (older files read them as empty) | An `id` lets two Macs merge safely (`RowMerge` already falls back to `id`) and lets delete and undo find the row. `start` and `end` blank means all day. |
| Kinds | `Lists.eventKinds`: Assembly, Staff meeting, Yard duty, Incursion, Excursion, Parent meeting, Due date, Special day, Other | Short fixed list, so each kind gets a small icon and colour. Other covers the rest. |
| Repeats | `repeat` is blank, `weekly`, `weekA` or `weekB`, with `until` as the last date | Yard duty follows the fortnight, and Holocron already knows Week A and B (`weekLetter`). Repeats skip weekends, non-teaching days and dates outside term. No monthly or custom rules in v1. |
| Change one week of a repeat? | Not in v1 | "Skip this date" needs extra rows and rules. For v1, edit the whole series or add a one-off event. Listed under Later. |
| Hours | Off by default. A per-event **Count in Hours** switch adds the minutes as a DOTTL row once the day has passed | `dottl` already has a Yard duty type. Adding automatically could double count if you also log it by hand, so it is your choice per event. `done_hours` records the dates already counted so a minute is never added twice. |
| Own screen? | **Yes**, a small Events screen under Plan, no number shortcut | Keys 1 to 0 are all used. You can still add events from Today, Week and the mini calendar without opening the screen. |
| Whole-day things | Leave as they are | Days off stay in `nonteaching`, camps and carnivals stay in `dayoverrides` (they change the timetable). Events are timed items inside a normal day. The Events screen shows both kinds of day as labels, read only, so the month looks complete. |

## Phases

### Phase 1. The table and adding events (M)

Data (all in `Holocron/Core`):

- `Schema.swift`: add `case events`, its `header`, `isPlanner` true, `isSchool` false. Add `Lists.eventKinds`.
- `AIGuide.swift`: a line in `describe` (the build fails without it) and a recipe with a sample row, including how `repeat` and `until` work and that `id` must be unique.
- `Starter.swift`: a blank file, no starter rows.
- New `Database+Events.swift`: `events(on date:)` that expands repeats (weekly, Week A, Week B, up to `until`, skipping weekends, non-teaching days and dates outside term), sorted all day first and then by start time. Plus `addEvent`, `updateEvent`, `deleteEvent` (through undo), each ending with `db.touch(.events)`.
- `RowMerge.swift`: no change needed. The default key is already `id`.
- Check `DataFolder.oldLayoutTables()`: it stops loading when a non-school planner table sits in the school folder. A new `events.csv` is only ever made in the class folder, so this should not trigger, but test it.

Screens (all in `Holocron/Views`):

- New `EventsView.swift`: the Events screen. A month grid (built like the sidebar mini calendar in `RootView.swift`) with up to three event lines per day and "+2 more", and an Upcoming list beside it covering the next 14 school days. Uses `PageHeader`, `.card()`, `EmptyNote` and the Theme colours.
- `EventSheet` using `SheetFrame`: date, all day switch, start and end time (snapped to 5 minutes, with the bell times offered as quick picks), title, kind, note, repeat and until. Buttons "Add event" or "Save", and "Delete" with `role: .destructive` and a confirmation ("Delete this event and all its repeats?" for a series).
- `AppModel.swift`: `case events` under Plan, titled "Events", icon `calendar.badge.clock`, no shortcut key.
- Right-click a day in the sidebar mini calendar, Today or Week to get **Add event on this day**.

Other touch points: `HelpContent.swift` (table description near line 394 and help text near line 446), `MergeSheet.swift` label (near line 123, "the event on 13 Oct"), and undo for delete. Done in the first release. `JumpSearch` (find events by title with Cmd+K) moved to Phase 2.

### Phase 2. Showing events everywhere (S to M)

- **Sidebar mini calendar**: a small dot under days with an event.
- **Today**: events in the side panel ("Today" and "Tomorrow"). Timed events also show as a thin row between lesson blocks at the right time, like `BreakRow`.
- **Week grid**: event titles under each day's name in the header, with "+1" when there is not room.
- **Print week**: events listed under each day's heading.
- **Events screen**: whole-day labels from `nonteaching` and `dayoverrides`, read only, with "Change in Settings" as the way to edit them.

### Phase 3. Class screen, Siri and Hours (S)

- **Class screen**: a "Today" events strip on the Welcome board. **Off by default** (it is on the projector), switched on in Settings. Only kinds you tick are shown, with Parent meeting and Due date unticked by default.
- **Siri and Shortcuts**: the Today and Tomorrow answers mention events. Follow the existing rules: titles are read only when `siri_names` is on and no Class screen is open. Otherwise Siri says the kind and time only ("Yard duty at 10:50").
- **Hours**: the Count in Hours switch. After the day ends, add a DOTTL row (type from the kind, Yard duty for yard duty, Meeting for staff meetings) with the event's minutes, and record the date in `done_hours`. Shown in Hours like any DOTTL row, so it can be edited or deleted there.

### Later (not in v1)

- **Import a school calendar file** (`.ics`), chosen with a file picker and read in code. Shows a preview with ticks before adding anything. Nothing is sent anywhere.
- **Show events from the Mac's Calendar app** (EventKit), read only. Needs a permission prompt, a privacy review and a Settings switch, so it waits.
- **Skip or move one date of a repeat.**
- **School-wide events in the school folder**, if you ever teach two classes at once. Would need a rule that keeps student names out (for example, only Assembly, Staff meeting and Special day kinds go there).

## Checks

- Build in Debug and Release (outside iCloud).
- Compile `Schema.swift`, `CSV.swift`, `Dates.swift` and `Database+Events.swift` with `swiftc` and a small script against a temporary folder. Test: a missing `events.csv` is created blank, repeats skip weekends, non-teaching days and the gap between terms, Week A and Week B land on the right weeks, `until` is respected, and Count in Hours never adds the same date twice. Never run this against the real data folder.
- Open the app with a temporary class folder and add, edit, repeat and delete an event. Undo the delete. Reload.
- Run the `code-reviewer` agent (new file written to the class folder) and `ui-design-check` (new screen and sheet).
- Update `docs/DATA.md` (new table, columns, kinds), `docs/FEATURES.md`, `docs/ARCHITECTURE.md` (new files), and add bullets under `## Unreleased` in `Holocron/CHANGELOG.md`, for example: "Events. Add assemblies, yard duty, meetings and excursions, with repeats each week or each Week A or B. They show on Today, Week, Print week and the sidebar calendar."

## Suggested order

Phase 1 and the sidebar dots and Today list from Phase 2 as one release (about a week of work). Then the rest of Phase 2 and Phase 3 as the next release.
