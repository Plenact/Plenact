# Today’s Plan

**Implemented first Planning Rhythm increment — October 16, 2026**

Today now connects three spaces: **Pre** for vision, priorities, intention, capacity, and concerns;
**Today** for the existing capture, Focus, shortcuts, and lower perspective; and **Post** for check-ins
and daily, weekly, and periodic reviews. In the center, a horizontal swipe from the left side opens
Pre; one from the right side opens Post. Inward edge and outward side swipes are both accepted. The center header retains its original layout without
page buttons. Pre/Post retain navigation controls and inward edge swipes back to the center.
VoiceOver actions on the Today heading also open either side. Tapping Today’s title or date opens Choose day; one day tap opens its List in Week view. Swipe down to dismiss without navigating. Holding the Today toolbar action
opens Pre. Tap Today from Pre or Post to return to the top of Today. From the center,
tap Today to open today's Day and tap again to return. Tap Week to return to today's list
from any week or extra list. Tap Week with today's list centered to open its Day.
Hold Week to open Calendar.

**Settings → Appearance & Studio → Gently return to Today** sets the delay on this device.
Choose Off, 4, 6 (default), 8 or 10 seconds. When you open Pre or Post directly from Today
and leave it untouched, Today glows during the final second and the panel slides home.
Touch anywhere to stay, even during the glow. Reopening the same panel after an automatic
return keeps it open. The toolbar shortcut also keeps Pre open. Editing, leaving Today or
switching apps cancels the timer for that visit. VoiceOver and Reduce Motion disable it.

A single `TodayPlanView` owns the draft and persistence baseline across both side spaces. Switching
spaces retains unsaved work. Save keeps the side page open; Discard unsaved plan changes requires
confirmation. Existing guided flows keep their checked saves. Loading and browsing never write.
Unsaved drafts remain in memory and do not survive process termination. The central Today content
retains its existing vertical transition, artwork, shortcuts, and actions.

`TodayPlan.swift` contains the local model/store, source-linked priority UI, and picker. `Plenact.DailyPlans.v1` stores one plan per local date with its captured time zone. Loading never writes. Saving merges other days, checks same-day conflicts, and preserves unsupported/corrupt data. References resolve by owner/Card identity and known creation time, ignoring within-owner List changes. Cross-owner moves or unavailable sources retain saved title/context and require deliberate relinking

The view uses existing presenter-preserving Week and Library wrappers to open originals. Source completion is live, with Notes identified separately from incomplete tasks. This feature does not move tasks or implement automatic draft recovery after termination. Explicit Save is required

The existing offline example workspace snapshot covers the new preference key; root remounting reloads the original plan on restoration. Tests cover persistence, conflict, corruption, owner identity, creation-time reuse, live completion, example restoration, and actual hosted rendering

Automatic review scheduling remains proposed. See [vision](../../../Doc/Design/Planning-Rhythm.md) and [delivery plan](../../../Doc/Design/Planning-Rhythm-Delivery.md)

## Choose priorities

**Your routine** groups dated routine Cards and Notes by template, original activity name, current title and item type. Each weekday can have its own template activity ID. The picker uses the current Day list for the date, including after a move. Independent items, legacy items without routine metadata and items outside dated Day lists stay separate.

Tap the row to toggle the displayed occurrence. Expand its chevron to see other dates and select any number of them. Existing selections take precedence. Otherwise the picker favors open activities on the plan day, then the next available day. Weekly and periodic reviews look ahead from the end of the reviewed period. Earlier occurrences remain available. Search filters individual items before grouping and reveals matching routines even if you normally keep the section collapsed.

Grouping changes only the picker. Each saved priority keeps its existing owner, Card ID and creation timestamp.

## Add priority

Add priority sits beneath Choose priorities. Its shared Card/Note draft saves into On the Table by default when that standalone List exists; otherwise choose an available List. Destinations include dated-week and personal Lists. Add saves the canonical item and selects a link in the open plan; Save on Today's Plan persists that link. Canceling the plan later removes its unsaved link but keeps the explicitly added item. Failed source saves retain the composer draft and add no priority link

## Today's Vision

On the final step, Return advances from Your intention to Make room for, then to Risks or concerns. Done dismisses the keyboard. Pasting multiple lines keeps them in the same field. Only Save today’s vision finishes the step.

Today's Plan provides Start/Resume/Revisit today's vision. The three steps review real dated work, choose/order priorities, and record optional intention/constraints/concerns. Save and continue saves the daily plan plus `visionStep`; finishing clears the step and records `visionCompletedAt`. Existing version-1 daily plans decode with those optional values absent

Candidates exclude completed, divider, and Reference-labelled content. Scheduling suggestions use date mappings and explicit dates, including spanning ranges. The optional Scheduled → On the Table transfer uses the root move callback and updates the current priority reference from the actual destination result. Root checked writes restore previous preference values on a reported store-write failure. This is not a crash-safe multi-store operation journal: termination between a committed move and plan save can leave an unavailable old link requiring manual repair, while the item remains at its saved destination

Default working roles currently recognize standalone Lists by their names. Missing Lists are not recreated automatically. Named-role configuration, durable reference repair across all plans, and a history of every review edit remain future work; submitted Check-in history is available in Daily review

## Today's Review

Start, resume, or revisit the evening review from Today's Plan. Three steps recognize completed work, offer explicit decisions for unfinished work, and save optional reflections. Decisions can leave an item in place, carry it to tomorrow or a chosen calendar day, return it to In the Queue, mark a Card complete, or archive it. Moves preserve dates and details. Reference-labelled content is excluded; Notes enter processing only when deliberately selected as priorities. No List must be empty to finish

Each confirmed action saves its source change and review decision together using a preference transaction journal. Startup rolls back interrupted transactions before loading workspace state; failed writes restore the previous source and plan. Steps and reflections save with the daily plan, and example workspace backup includes them. Unconfirmed text remains a draft until Save and continue or the plan's Save. Historical browsing and configurable working roles remain future work

## Today's Check-in

Start a fresh Check-in with Check in now from Today's Plan. Live progress separates tasks, Notes, and unavailable references. Edit reorders or sets priority links aside; Choose/Add reuse the existing pickers/composer. A selected unfinished Card or Note may be the optional next focus, displayed in Today's Plan. Completed, removed, or unavailable focus links are not presented as current focus

Each Save appends a timestamped Check-in with its note, next focus, plan fields, ordered priority snapshots, and progress counts, while updating the shared plan and preserving Vision/Review metadata. A new Check-in starts with an empty note and carries forward the current plan/focus. Save the note before leaving; leaving a nonempty unsaved note requires explicit discard. Explicitly added canonical items remain saved even if plan edits are discarded. No automatic source movement occurs

Daily review sits immediately above Weekly review. It reads saved plans, shows live progress and next focus for today, and retains Check-in snapshots and evening reflections for earlier days via Review day and Saved days. Browsing never saves or creates records. Optional `checkIns` extends the existing v1 document; legacy single Check-ins are presented without writing, then retained exactly once on the first new Check-in save. Legacy progress/plan snapshots are unavailable and labeled explicitly. `checkIn` remains the latest summary for current-focus compatibility. Existing same-day conflict protection prevents stale sheets overwriting newer Check-ins

## Weekly Review

Open Weekly review from Today's Plan. Choose a week using the app calendar's first weekday or open a saved review. Three saved steps gather available daily plans/reflections and achievement snapshots, process live unfinished In the Queue Cards, and record next-week direction, linked priorities, constraints, and risks. Missing daily records are valid. Reference-labelled Cards, Notes, completed Cards, and already-decided sources stay out of automatic Queue processing

Weekly records use `Plenact.WeeklyReviews.v1` in local preferences. Identity includes start date, time zone, and first weekday; saved records retain those boundaries. Latest saves replace that week's record with same-record conflict checks and preserve other weeks. Explicit Save progress and Save and continue persist drafts; closing unsaved edits asks before discarding. Confirmed Queue actions save immediately with the review decision through the shared recovery journal. Example backup/restoration includes the weekly store

Past reviews display saved reflections/decisions and aggregate currently saved daily records; the Queue is explicitly live, not a historical reconstruction. Next-week links do not automatically populate daily plans or move tasks. There is no scheduled Sunday reminder, immutable review revision history, or automatic weekly goal system in this increment

## Periodic Review

Open Periodic review after Weekly review in Today's Plan. Begin a named date range (or single-date checkpoint), look back at overlapping saved weekly reflections, assess objectives, and record next-period direction, linked priorities, and risks/constraints. All reflections and objectives are optional. Save progress persists the current step; Save and continue advances. Saved checkpoints are available through the checkpoint menu; unsaved edits block switching and require confirmation before dismissal

`PeriodicReview.swift` contains the interface and versioned `Plenact.PeriodicReviews.v1` local store. Each checkpoint has a UUID, captured date boundaries and time zone, saved progress, and timestamps. New checkpoints inherit objective identities/status/next steps from the latest saved review ending strictly before their start, while preserving an independent starting snapshot. Current-period progress begins empty. Changing a past review never silently rewrites later checkpoints. Achieved/paused/let-go statuses keep an objective's history without deleting it

Weekly references are read live and include entire overlapping weeks, clearly disclosed in the UI. Missing weekly reviews do not block reflection. Existing checkpoint objectives are local snapshots, not shared mutable global goals. No objective automatically creates or moves Cards, schedules reminders, or populates daily/weekly priorities. Example workspace backup includes the new key. Tests cover carry-forward identity and snapshots, conflict/corruption handling, range overlap, read-only opening, and backup restoration

## Library Help

`LibraryHelp.swift` bundles searchable offline reference articles grouped into life planning, individual app use, the five Planning Rhythm flows, and first-week v1.0 guidance. LibraryBrowseFilter.help excludes user collections and uses the same selection/checkmark/dismissal behavior as the other filters. Help hides the recent/Coming Soon shelves and searches guide bodies instead of user Cards

The Library owns article presentation so sheets remain stable while rows scroll. Articles use native text with scalable fonts, selectable paragraphs, headings, and an optional Today’s Plan entry point. Reading/searching Help does not mutate planning records or create tutorial content. Update the guide catalog alongside feature behavior

## iPad Today plan summary — October 17

Today on iPad presents a read-only Today's Plan panel beneath the heading, replacing the former large adaptive upper spacer. It shows the saved intention, up to three ordered priority links with live completion/Note/unavailable states, and a valid next focus from Check-in. Additional priorities are disclosed with a count. Open today's plan uses the existing editor and Planning Rhythm entry points; the empty state offers Plan today

The panel observes the daily-plan preference data, reloads on foregrounding and local date changes, and resolves sources through the current calendar access. It does not create or save a plan merely by appearing. Unreadable saved data produces an explicit message and remains unchanged. iPhone's panel order and spacing are unchanged; overflowing iPad content scrolls naturally


### Check-in moods

Each Check-in optionally records a `CheckInMood` value (emoji and label) on its history entry. The menu offers Great, Good, Okay, Low, Struggling, and Custom. Custom accepts one emoji grapheme and a nonempty trimmed feeling of up to 40 characters; Save waits for both fields. New Check-ins always start with no mood selection. Mood-only entries are valid; leaving unsaved mood input prompts for explicit discard. Daily review shows the saved mood next to the entry time. Optional decoding preserves earlier entries without a mood, and mood values remain independent of future preset changes. No mood score or inferred assessment is recorded.

## Your routine

Open **Your routine** from Account, Week → …, Library → Templates or Weekly Review. The dashboard reads the Week template selected by `PlanningRoutineLibrary.defaultWeekID`. A saved week is an independent plan and may differ from the current default.

- Tap a weekday to find its activities. Tap a title for details, or tap the start time to adjust it. A clock change preserves the duration of a timed block with matching start and finish precision.
- When a title and item type match exactly once on another day, choose which days to update. Only the original day starts selected. Check each day before applying, especially for common titles.
- Hold an activity to move, copy, duplicate or remove it. Use the reorder control to drag within a day. Copying a day appends to the destination and can produce duplicates.
- **Review** summarizes edits. Saving checks the original library snapshot and uses the existing version history. Cancel and discard leave the saved routine intact. Choosing **Empty week** keeps saved templates.
- **Shape a new routine** uses the guided builder. Unfinished dashboard builder drafts use the local key `Plenact.WeekBuilderDraft.v1`, separate from onboarding. Publishing creates a Library template. Confirm the default separately.
- **Preview adding to a week** requires calendar access. It offers an explicit, additive copy of the entire routine. It never merges or replaces existing activities.

### Verification

1. Open a saved week, change a routine clock for two days, review and save. Check the new revision, the unchanged saved week and a newly created week.
2. Add a second matching activity on one day. Verify that this day is skipped when extending a change from another day.
3. Try copying, moving and reordering, then discard. Reopen and verify the original order and times.
4. Start the guided builder, keep a draft and reopen it. Preview adding to a populated week, then cancel and check its original items.

## Routine, plan and reflection

A Week routine describes a repeatable intention. A dated week records how it fits into life. Editing a dated Card or Note changes that instance. Reviewing a pattern never writes back to the routine on its own.

### Where to look

- Open a newly generated Card or Note → **Info & History** → **From your routine**. Compare its original day and schedule with its current details, completion reflections and edit history.
- Open **Weekly Review** → **How did your routine fit?** on the first step. The counts cover active, linked activities originally placed through today for the current default routine. Adjusted and completed can overlap. Items outside the reviewed four-week range, archived items, inactive items and undated destinations are outside the observation set.
- A matching weekday move within the same week or a repeated new start time in at least three distinct weeks out of four can prompt one optional suggestion. The review week is the last week in that range. Duplicate occurrences for one activity and day are excluded from the evidence. Earlier revisions do not vote. A destination with a matching activity is skipped to avoid creating a duplicate.
- **Preview adjustment** opens an independent draft. Review and save explicitly to change newly generated weeks. Cancel leaves the routine and existing plans alone. **Keep my routine** and **Leave for later** belong to that weekly review when saved. They do not schedule a reminder or permanently suppress later suggestions.

### Native data and compatibility

Each new dated Week-template instance stores optional `routineOrigin` metadata with the template UUID, source activity ID, revision UUID when available, original names, day key and start/finish snapshots. Moves retain this association. Independent copies and captured templates clear it. Legacy content stays unlinked. The optional `routineResponse` records the choice on a weekly review. Both use the native Codable storage path. The portable 1.0 migration schema has no corresponding fields and its strict source checks can reject these records. Use native backups for preservation. Cross-platform schema support is pending.

### Verification

Create three new weeks from a test routine with a Monday walk. Move each walk to Tuesday. Review the third week after Monday. Preview the suggested move and cancel, then verify the original routine and dated weeks. Repeat with only two moves, duplicate one source occurrence, or change the routine revision. No suggestion should use those insufficient or ambiguous observations. Automated examples are in `PlanSettingsTests`.

## Day and Week templates

Library → Templates (or + → Templates → Browse all templates) manages local routines. `PlanningTemplates.swift` stores versioned independent snapshots under `Plenact.PlanningTemplates.v1`; `PlanningTemplatesView.swift` provides capture, edit, duplicate/delete, default selection, and preview/apply. The default is Jmr, a timed seven-day routine. Work Week (a reusable copy of the original example layout) and Vacation Day remain editable starting points. Example Week remains available separately. An absent store reads bundled starting points without writing; choosing Empty week persists automatic loading off. Existing content is never migrated or refilled.

Capturing excludes archived content and activity, resets completion, and retains list/board appearance, mixed Card/Note presentation, checklists and attachment references. Applying assigns fresh item/checklist/action/attachment identities, remaps local links, removes external card links, shifts date-bearing schedules using source and destination calendars, and preserves time-only values. Drawing preview/stroke files remain editable and protected by template-aware media cleanup.

Default routines apply only when creating an unsaved week (rollover, Week selection, Calendar or Day navigation). Existing weeks take precedence, including saved empty weeks. Manual preview is read-only; Add preserves active items, while Replace requires confirmation and clears only active items in the selected dated day/week. Archives and undated destination lists remain. Preview detects target changes before saving; calendar/current-Board publication uses the existing recovery journal. Template edits use optimistic store comparison and preserve corrupt bytes. Full workspace backup/restore includes templates and media.

Template edits affect future applications; planned days/weeks are independent. Use the item editor for template text, kind, dates and checklists, or capture a planned day/week for richer layout/media changes.

## Library catalog filters

Library offers All, Lists, Boards, Labels, Examples, Templates and Help. Templates embeds the same stateful Day/Week manager used by the standalone view, adds mixed List starters and the existing Card/Note starting points, and marks the default Week. Examples groups optional List/Board/Week/full-month content with previews, draft creation and the existing confirmed load/undo/restore callbacks. Both catalog filters search their own content and omit the personal recents/Coming Soon shelves. + menu browse shortcuts select these views.

Card/Note starters reuse QuickNoteComposer and create in a chosen Week list only after Add. `LibraryTemplateCapture` resolves the latest owning week, reserves archived IDs and retains existing content; checked Week saving handles publication. Browsing and searching are read-only.

Jmr contains four timed Cards per day (28 total), with date-and-time schedules rendered as time ranges on dated lists. Weekdays include Wake 04:00–04:30, Morning Starbucks Pow-wow 05:00–06:30, Work 07:00–17:00 and Gym 17:00–18:00. Saturday includes Wake 05:00–05:30, Starbucks 06:00–07:30, Gym 09:00–11:00 and Car Wash 12:00–12:30. Sunday includes Wake 04:00–04:30, Starbucks 05:00–06:30, Gym 07:00–08:30 and Church 09:00–12:30. Gym descriptions preserve the user's flexible daily routine. Source times use America/Chicago and apply as local wall-clock times in the destination calendar.

The optional `bundledRoutineRevision` field upgrades older v1 template libraries in memory, retaining their templates and adding/selecting Jmr once. Read-only loading does not rewrite preferences or scheduled weeks. Explicit edits persist the revision, so subsequent default choices and deletion are respected.


## Review invitations and reminders

`ReviewRhythm.swift` adds configurable evening/weekly invitations on Today, manual
review entry, per-period Later/Skip, and optional local notifications (off initially).
Tap Today → Planning rhythm to try either review now or configure its cadence.
Today's Review now distinguishes keeping an item on the Table for tomorrow from
moving it into tomorrow's dated Day list. Weekly Review can bring a Queue item onto
the Table. Due dates remain visible in both decision flows and are never reset by
carrying work. See [the full contract](../../../Doc/Design/Review-Rhythm-Invitations.md),
including the distinction between in-app suppression and repeating notifications.


### Template settings entry point

Plan Settings → Planning Templates retains the default-Week picker and day/week capture controls. Its repeated template listings are replaced by **Open Templates in Library**. Browsing, editing, application and **Reload saved templates** use Library → Templates. The reload button is hidden in the Settings sheet. Navigation waits for both Settings sheets to dismiss and clears the Library search/filter scope to show the retained template library. Unsaved Plan Settings changes offer save/discard/keep-editing before leaving; navigation itself creates no templates or exports. The Examples filter remains separate from the saved template library.

The Settings row and sheet title both read **Planning Templates**. The Library button has no section heading in Settings; the Day & Week templates heading remains with the actual listings in Library.

## Scheduled activity reminders and alarms

Cards and Notes with a saved date and time can now receive local reminders, optional iOS 26+ alarms, and a single optional follow-up. Enable them from Plan Settings → Reminders & Alarms → Scheduled Plan items. Per-item choices live in Details → Reminder & Alarm. See [implementation and beta checklist](../../../Doc/Plan-Reminders.md) for scheduling rules, device limits, and release validation

## Personal reflections

A little perspective now includes A question to sit with beneath its landscape. A curated set of 12 stable questions covers becoming, relationships, meaning, and direction. The local calendar week selects one question; Another question retains a different choice for that week. Not now suppresses the invitation for the current local day. Saving a new response rests the invitation until the next week, with no backlog of missed weeks. No notification or AI service is involved

Reflections & questions always opens the question collection and dated history, including when invitations are disabled. Responses retain the question wording and original creation date, can be edited or explicitly deleted, and optionally record Helpful / Not for me / Another time feedback after saving. Unsaved writing blocks swipe dismissal and offers Keep writing or Discard on Close. Settings are available from the panel and Plan Settings → Planning → Personal reflections; their Save is independent of the parent Plan Settings draft

`PersonalReflection.swift` owns the versioned device-local `Plenact.PersonalReflections.v1` document. Reading does not create data; explicit writes verify readback and reject corrupt/unsupported records or stale edits. Native backup validation recognizes the store, and the existing complete example-workspace backup retains/restores it. There is no portable-model adapter or automatic Card/Note creation in this first increment. AI discussion, cross-reflection interpretation, reminder notifications, and guided revisiting remain future work

Try: Today → scroll down → Reflect → write a sentence → Save → choose optional usefulness feedback → Done. Reopen Reflections & questions, edit the response, and try the question collection. Another question and Not now affect only the invitation; disabling it preserves the history


### Template version history

Library → Templates → a Day or Week template’s … menu → Version history shows saved snapshots, change summaries, timestamps, and read-only previews. The current template’s first changed save also captures its previous content as “Before version history”; its original save time is unknown. New templates start with a creation revision. Unchanged saves and changing the default Week selection do not add revisions

Restore this version requires confirmation, uses the same optimistic library comparison as editing, and appends a new revision. Previous versions remain available, making restoration reversible. Only the selected reusable template changes; existing scheduled plans are independent. Duplicates start their own history. Deleting a template removes its history with it

Optional `PlanningRoutineLibrary.revisions` stores full `PlanningTemplateRevision` snapshots in the existing `Plenact.PlanningTemplates.v1` payload, committed alongside the current templates. Older libraries decode without revisions. Historical attachments participate in retention. Native backups preserve revision bytes and media. Portable Model 1.0 has no revision representation: its strict converter refuses revision-bearing libraries rather than silently discarding history. Cloud synchronization is not implemented here

`PlanningTemplateHistoryTests` covers first edits, no-op saves, reversible restores, conflicts, invalid snapshots, independent copy/delete behavior, media retention, native backup preservation, and read-only rendering

## A Chiropractor’s Week

In **Library → Templates**, look directly below **My Week**, or search for **Alan**. Choose **Preview & apply** to inspect the routine. **Edit template** lets you tailor its hours before applying it. It is also available under **Choose a routine** in Getting Started.

The 37 Cards are examples for a clinic owner. Monday, Tuesday and Thursday include patient visit blocks, Wednesday protects time for a workshop and a new service idea, and Friday pairs morning visits with a practice review. The weekend leaves room for relationships, reflection and rest. Keep individual appointment details and patient records in the clinic system.

Bundled routine revision 13 inserts this Week once after the My Week ID, or at the end if My Week was removed. It preserves existing templates and the selected default. Loading leaves stored bytes and live Weeks untouched. A saved deletion is respected. Example subtitles follow the built-in IDs so duplicates do not inherit a personal attribution.
