# Fix 02 · Routine copies on a physical iPhone

**Test ID** PLENACT-ROUTINE-02 · **Estimated time** 5 minutes · **Status** Not run

Check that copying a day creates independently editable activities, moving a duplicate leaves its source intact, and discarding restores the saved routine.

## Before you begin

- Use a physical iPhone running a build that includes Fix 02. Record the build below.
- Open **Week → ⋯ → Your routine** with a saved weekly routine such as **My Week**. Start with no pending edits. If **Review** is already visible, finish your own changes before testing.
- Note the original Monday, Tuesday and Wednesday activity counts and Tuesday’s last activity. Use synthetic text throughout.
- **Keep this test in the draft.** Use **Done** inside the activity editor to return to the routine. Avoid **Save routine** and applying the routine to a live week. If a check fails, record the result and proceed to cleanup.

## 1. Copy Monday into Tuesday

1. Expand Monday. Tap **Add activity → Card** and enter `Copy check` as the title.
2. Tap **Add checklist**, then **Add action**. Enter `Pack notebook` and tap **Done**.
3. Note Monday’s activity count including the test Card. Tap **Copy day** (overlapping rectangles beside **Add activity**) and choose **Tuesday**.
4. Expand Tuesday and inspect the end of the list.

**Pass** — Tuesday keeps its existing activities in order, followed by one copy of every Monday activity in Monday’s order. Tuesday’s count increases by Monday’s draft count. Monday remains unchanged.

## 2. Edit only Tuesday’s copy

1. Tap the **Copy check** title on Tuesday. Tapping the time opens scheduling.
2. Change the title to `Tuesday check` and the action to `Pack charger`. Tap **Done**.
3. Reopen both days’ test Cards and compare them.

**Pass** — Monday still reads **Copy check** and **Pack notebook**. Tuesday reads **Tuesday check** and **Pack charger**.

## 3. Duplicate and move

1. On Tuesday, press and hold **Tuesday check** and choose **Duplicate**.
2. Verify there are two copies on Tuesday. Rename the appended copy `Wednesday check` and tap **Done**.
3. Press and hold **Wednesday check** and choose **Move to → Wednesday**.
4. Open the moved Card and inspect its checklist.

**Pass** — Wednesday gains exactly one **Wednesday check** with **Pack charger**. Tuesday retains one **Tuesday check** and no **Wednesday check**. Monday’s test Card remains unchanged.

## 4. Discard and verify cleanup

1. Return to **Your routine**. Tap **Cancel → Discard changes**. If the editor stays open, tap **Done**.
2. Reopen **Week → ⋯ → Your routine** and compare all three days with your starting notes.

**Pass** — The original counts and order are restored. None of the three test titles remain. If the routine differs, record the discrepancy before making further changes.

## Record the run

| Field | Result |
| --- | --- |
| Date and tester | |
| iPhone model and iOS version | |
| App version, build or commit | |
| Routine and initial Mon/Tue/Wed counts | |
| 1 · Copy day | Not run |
| 2 · Edit independently | Not run |
| 3 · Duplicate and move | Not run |
| 4 · Discard and reopen | Not run |
| First unexpected result and reproduction steps | |
| Overall result | Not run |

Mark each check **Pass**, **Fail** or **Blocked**. Record an overall pass only after all four checks pass. Redact personal content from any screenshots.

## Related automated coverage

The manual exercise checks visible editing behavior. A text action does not prove that a linked Step opens the correct child Card. The following tests in [Fix02RoutineCopyTests.swift](Fix02RoutineCopyTests.swift) verify the underlying links separately.

- `testRoutineCopyRelinksStepsInEitherOrderAndKeepsCopiesIndependent` checks both copy orders and independent completion after removing the originals and reloading.
- `testRoutineCopyPreservesOutsideLinksAndRemapsNestedAndRetainedSteps` checks external targets, nested and retained links, same-day duplication and move identity.
