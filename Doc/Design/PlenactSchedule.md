# PlenactSchedule on iOS

See the shared [PlenactSchedule 1.0 definition](../../../Doc/Strategy/Architecture/PlenactSchedule/1.0/README.md)
and [adoption plan](../../../Doc/Strategy/Architecture/PlenactSchedule/1.0/Adoption.md) in the parent Plenact workspace.

## Try it

1. In New Card, tap the calendar, enable Start date, then tap Start. In an existing
   Card or Note use the plus menu to add a start or tap its existing date.
2. Turn on Flexible. In When, choose Later today. Set Time of day to After Work.
   Expand Additional details, choose Mild and enter a short timing context.
3. Save the schedule. For a new item, finish with Add. Reopen the item and confirm
   the context is present in Additional details and absent from list badges.
4. Compare Tomorrow, This weekend and Soon. A single specific day can trigger a
   placement choice. A range or open intention leaves the item in its current list.
   Reopening Tomorrow on a different day should show the originally chosen date.
5. If you want an alert, add a Start reminder and explicitly select its day and time.
   Check notification permissions and test with a disposable item. A period such
   as After Work does not resolve to a clock reading.
6. Test Cancel, editing only the importance, removing a schedule, moving between
   lists, and restoring the original timing from history. Repeat with a Note.

## Model and persistence

KanbanCard owns startSchedule and finishSchedule. Legacy Date and CardDateKind
properties project into those endpoints. Exact dates keep their existing native
encoding. Optional startIntent and finishIntent supplements carry version 1.0,
frozen civil bounds or an open expression, period, importance, commitment,
flexibility and context. Omitted supplements preserve the old native representation.
Only the item editor shows the timing context. Native data and history can contain
it. Keep backups private. Captured templates strip timing context and edit history.

Resolve calendar windows once using the editing calendar. Inclusion uses Gregorian
day keys. The weekend runs Saturday through Sunday, including just Sunday when
chosen on Sunday. Open intentions have no date. Flexible ends create no deadline.
Exact start and finish checks remain in CardScheduleRules. Calendar and evening
review include window matches. Today’s Focus still draws from the current Day list.
A multi-day window does not clone or move a Card across Day lists.

The general template editor supports Flexible. Applying a template resolves the
phrase against the shifted source anchor for the new occurrence. Guided routine
clocks, review clocks and rescheduling a timed drag retain their narrower controls.
Technical dates and calendar navigation remain independent of item intentions.

## Compatibility and testing

This is native iOS storage. It does not enable cloud synchronization or change the
frozen portable record schema. MigrationContentConverter refuses a lossy Model 1.0
conversion. Do not alternate app versions on a workspace containing new fields.
Before distribution, exercise native backup and restore, physical notification
delivery, time zone changes and screen reader navigation on a test workspace.
Natural-language entry and deriving After Work from a routine are future work.

Run PlenactTests/PlenactScheduleTests and PlenactTests/PlanReminderTests
on an isolated simulator. Also exercise the placement, history, calendar,
template, Focus and schedule regression tests in PlenactBoardDocumentTests.
