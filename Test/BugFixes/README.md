# Bug fix verification

Run the [focused stability profile](../README.md#focused-stability-check-for-fixes-0103) with `./Test/run_stability_01_03.sh` from the project root. A passing run includes all 14 checks below.

| Fix | Regression suite | What must stay true |
| --- | --- | --- |
| 01 | [Deleted Steps](Fix01DeletedStepTests.swift) · 6 tests | A deleted target stays missing after reopening, including when a Step in a different collection references it. |
| 02 | [Routine copies](Fix02RoutineCopyTests.swift) · 4 tests | Copies follow their own children. Moves preserve identity. Unpublished edits leave saved plans intact. |
| 03 | [Focus titles](Fix03FocusTitleTests.swift) · 4 tests | The iOS portable adapter preserves custom titles, unrelated edits and intentional clearing. |

Use the [routine copy walkthrough](Routine-Copy-Manual-Verification.md) for physical controls and the discard dialog. Automated model tests do not exercise those taps.

## Fixes 04–09

Run `./Test/run_stability_04_09.sh` from the project root. Inspect the next numbered output directory for `report.html`, `selected-tests.json`, `private-inputs.log` and `native.xcresult`. A missing test, failure or skip blocks a pass.

| Fix | Coverage | Expected behavior |
| --- | --- | --- |
| 04 | [Portable fields](Fix04PortableReminderTests.swift) | Live and template Cards preserve inactive status and reminder choices. Missing fields retain legacy defaults. Reject malformed and unknown values. |
| 05 | [Profile](Fix05ProfileSaveTests.swift) | Reject encoding or storage failures before changing the calendar. Restore preferences, flags and profile if the week change fails. |
| 06 | [Linked Steps](Fix06StepResolutionTests.swift) | Resolve by override, explicit collection, then containing owner. Never choose an arbitrary duplicate. Preserve nested links across moves. |
| 07 | [Private inputs](Fix07PrivateInputs.sh) | Check Git exclusion, a checkout without personal files, synthetic Debug copying, stale resource removal and optional archive inspection. |
| 08 | [Step rendering](Fix08StepIndexTests.swift) | Ten repeated reads for one parent build the graph once at 80, 500 and 2,000 items. Fix 06 changes both calendar and library snapshots to exercise invalidation. |
| 09 | [Navigation](Fix09NavigationTests.swift) and [swipe behavior](../Planning/AppReturnTests.swift) | Latest tap wins within one surface. Independent routes survive. Dismissal cancels pending work. Native viewport position survives cleanup. |

### FIX 01B — Deleted Step targets across collections

A Step in one collection may still reference a deleted Card in another. Permanent deletion reserves the number in the owning List. Creation and incoming moves consult the same reserved IDs. Undo releases the reservation as it restores the original Card. A surviving List keeps the reservations when a List is removed. Older saves have no deletion history to recover.

### FIX 10 and FIX 11 — Transfer and documentation checks

Run `python3 -m unittest discover -s Tools/UserDataModel -p 'test_*.py'` with the tooling dependencies installed from `Tools/UserDataModel/requirements.txt` in the shared Plenact workspace. The contract check compares Swift Card coding keys and the structural writer with the published 1.0 fields and seven local extensions. The documentation check resolves relative links from each Markdown file, including the parent workspace’s PlenactSchedule definition.

### Transfer and recovery boundaries

The seven iOS Card extensions are `start_intent`, `finish_intent`, `location_options`, `routine_origin`, `today_focus_title`, `inactive` and `plan_reminder`. Edited portable packages can also carry optional `retired_card_ids` on a List. These are retained deletion UUIDs. Import checks their membership against that List and maps them to local IDs. The published 1.0 contract remains unchanged.

Native `inactive` maps to Boolean `inactive`. Native `planReminder` maps to `plan_reminder` using the native Codable field names and seconds from the Foundation reference date for `timeOnlyDay` (2001-01-01 UTC). Clearing either removes its key. Omission means active or no override. Older readers can reject these extensions. This change makes no Desktop or server compatibility claim and requests no notification permissions during conversion.

Profile saves verify staged photo bytes and read back preference values before the calendar operation. Reported failures restore the previous values in process. An abrupt power loss between separate stores remains outside this guarantee.

Before distribution, run `Test/BugFixes/Fix07PrivateInputs.sh /path/to/Plenact.xcarchive` against the actual archive. A clean scan checks known filenames. Earlier Git history remains unchanged.

### Automate first

Use the 26-test Fix 04–09 profile during development. Check the numbered report before setting aside phone time. The test runner creates a separate simulator, uses synthetic places, checks the inventory and rejects skipped or missing tests. Record the failed selector, build, device, OS and numbered report when reporting a regression. Keep personal photos and places out of failure evidence.

| Scenario | Repeatable evidence | Reserve for the phone |
| --- | --- | --- |
| Profile | Fix 05 saves avatar bytes and the changed calendar, reopens the defaults suite, and checks that an abandoned in-memory draft left both intact. Existing tests exercise photo removal and calendar boundaries. | Camera or Photos permissions, tapping Cancel and a real process relaunch when those paths change. |
| Linked Steps | Fix 06 moves a Week child into a List with a conflicting ID, completes it, decodes both owners again and checks title, target and preview count before and after reopening the task. Hosted screens exercise Week and standalone Card entry. | Follow one actual link when navigation or Step interaction changes. |
| Swipes | Hosted Lists exercise viewport restoration, Focus dismissal, swipe routing, drag ordering and tap suppression. | Real finger movement, animation feel and Reduce Motion when gesture or animation code changes. |
| Reminders | Fixed inputs verify the notification owner, UTC trigger, distinct start offsets, replacement after edits and removal on completion. | Permission prompts and actual locked-screen delivery for changes to scheduling or notifications. |

### Short physical iPhone pass

For ordinary development, run only the relevant rows above. No routine phone pass is needed for documentation or test-only edits. This does not waive the production release checklist.

For this stabilization pass, budget about three minutes with a disposable test profile and notifications allowed. Start a reminder for two minutes from now. While waiting, reveal Delete in Focus, switch tabs and return. Check for accidental opens or deletion. Follow a linked Step once, then lock the phone before the reminder time. Verify one alert, then remove the test item. If alerts are suppressed by Focus or notification settings, record the conditions and leave delivery unverified. Check changed photo or gesture controls separately when relevant.

## Adding the next fix

1. Use one Swift file per confirmed defect, following `Fix10ShortDescriptionTests.swift`. Reuse test classes through extensions when existing fixtures apply. Keep each test method in a single file.
2. Reproduce the defect with synthetic data and check the expected behavior after the repair. Include a nearby unaffected case.
3. Register the file in the PlenactTests Sources phase, the BugFixes Xcode group and [layout inventory](../Runner/layout.json). Add the case to this index. Keep the 01–03 profile scoped to those fixes.
4. Verify discovery in the production inventory and run the affected tests. Document manual checks only for behavior the automated tests cannot establish.

## New Card on an iPhone with the keyboard open

Run `./Test/run_developer_test_support.sh --device-type com.apple.CoreSimulator.SimDeviceType.iPhone-15-Pro-Max` from the project root. The production profile also runs these checks.

- The [runner self-test](../Runner/test_runner.py) rejects direct calls to resignFirstResponder or endEditing during Add. On the affected phone, that keyboard action synchronously rebuilt Today before the save stack unwound. This check catches the original regression even when the simulator has enough stack space.
- [Capture tests](../Capture/CaptureTests.swift) exercise Add with a focused title and check for one submission and dismissal. A separate test saves a second Card through the calendar and Board transaction in an isolated suite, runs launch preparation twice and checks both Cards in Today’s Focus.
- [Day ordering tests](../Boards/BoardInteractionTests3.swift) cover untimed Cards, ties, reordered times and section boundaries.

The hosted test invokes the composer’s Add action through a Debug-only hook and uses a test save callback. It does not simulate a physical tap. Startup preparation does not restart the process. For a device release check, open Today with one test Card, use New → Card, then tap Add while the keyboard is visible. Confirm the new Card appears once, close Plenact and open it again without Xcode. Verify Today responds and both Cards remain. Check for an existing save before retrying a failed Add.
