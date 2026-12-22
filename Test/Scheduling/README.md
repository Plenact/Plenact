# Scheduling relocation regression suite

A move can change where a Card or Note lives, when it happens, or both. The tests check those decisions independently. See [How Plenact schedules a day](../../Doc/Design/Scheduling-System.md) for the user-facing choices.

## Run from the iOS repository root

```sh
python3 Test/Runner/run_tests.py schedule_relocation
```

Use `--plan` to inspect the selected tests. For the new suite alone, run `ScheduleRelocationTests` in Xcode. The focused profile also includes related board, calendar, capture, intention and reminder tests. The runner uses a disposable simulator and writes the selected methods, results, coverage and diagnostics to a new `Test/out_NNNN/` folder. Check `report.md` and `native.xcresult`. The coverage figure is for the application under this selection. It cannot tell you what fraction of schedule behaviors are covered.

## What the tests protect

| Scenario | Evidence |
| --- | --- |
| Cards and Notes between lists | One destination copy, matching original identity and format. Cancel, wrong-owner and stale-draft checks preserve the source. |
| Across Weeks and Library | Transfers through previous and future Week collections, On the Table, In the Queue, Scheduled, Up for Brew, a personal list and a board. A separate collision test follows a reassigned ID. |
| Drag and drop | An Expected Window moves into a suggested gap, a rejected save leaves the Week intact, and a retry publishes the new position. |
| Duration | Same-day suggestions preserve the two-hour interval. Overnight calendar shifts preserve local start and finish hours. |
| Daylight saving | Both Chicago clock changes, leap day and year rollover. Elapsed hours can differ when preserving local times. |
| Automatic placement | New Cards and Notes across a year boundary, manual list conflicts, single-day choices and ranges without a unique day. |
| Up for Brew | Reminder choices survive. Planning excludes the item until it moves back to an active destination. |
| Alerts | Early notifications, at-event alarm and follow-up times, event identities, missing anchors, new owners and time-only Day changes. |
| Flexible timing | All nine expressions, open dates, saved bounds, explicit reminder anchors and a flexible finish paired with a dated start. |
| Expected Window | Keep, shift, retime, reject invalid bounds and remove clocks. Adding ordinary hours after a reload must leave Expected off. |
| Metadata | Compare both full schedule values, including period, importance, commitment, flexibility and context. |
| Undo and recovery | All 13 timing choices for both formats. Reload the saved calendar, refuse a stale Undo, restore the previous board and calendar, and verify a native backup in an isolated destination. |
| Repeated moves | 1,000 transfers distributed across the 26 format and timing combinations. An additional 100 shifts per format repeatedly move an Expected Window and compare alerts on return. |

## Where to extend coverage

- [Board movement and placement](ScheduleRelocationTests.swift) contains the shared fixtures and base checks.
- [Flexible timing](FlexibleRelocationTests.swift) and [Expected Windows](ExpectedWindowRelocationTests.swift) cover how meaning changes during a move.
- [Reminders](ReminderRelocationTests.swift) inspects planned events before delivery.
- [Integrity](ScheduleIntegrityTests.swift) exercises persistence, conflicts, Undo and backup recovery.
- [Stress](ScheduleRelocationStressTests.swift) checks the schedule, reminders, identity, bookmarks, linked Step metadata and completion history after each transfer. It encodes and decodes each moved item in memory. The separate integrity tests exercise disk storage.

Developer and production profiles include the dedicated suite. All performance workloads require one `relocate/1000` sample. Timing is observational. A wrong result fails even when the move is fast.

Actual drag gestures and OS notification or alarm delivery still need a signed device check when those interfaces change. Use a synthetic delivery, move it to tomorrow, verify a single alert at the new time, then move without a time and check that no timed alert remains.

## Repeatable stress and recovery checks

The focused profile and performance pressure runs include these checks. No personal data or notification delivery is needed.

- [Randomized moves](RandomizedRelocationTests.swift) run 5,000 transfers for each of five fixed seeds. Cards and Notes with different schedules share the same workspace. After every move the test compares all owners and bookmarks to an independent model and checks the moved schedule. To replay a failure, rerun the method with the reported seed and break at the reported step. The seed controls item and destination choices.
- [Interrupted saves](RelocationRecoveryTests.swift) use 100 isolated Week-to-Library scenarios in a temporary preferences suite. Each leaves a journal after preparation, after the calendar write, or after both writes. The test verifies the intermediate state, blocks a second transaction, recovers twice, injects a thrown error and retries successfully. Reopening checks both stores and the reminder source. This simulates interrupted writes in one process. It does not measure durability after power loss.
- [Reminder changes](ReminderChurnTests.swift) shift 500 Card and 500 Note windows through calendar transitions, varying completion, reminder mode and access. They check alert times, request payloads, obsolete identifiers, repeated reconciliation and capacity alongside unrelated reminders. The tests use the app's selection logic with in-memory pending identifiers. They do not schedule real alarms.
