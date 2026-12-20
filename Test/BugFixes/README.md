# Bug fix verification

Run the [focused stability profile](../README.md#focused-stability-check-for-fixes-0103) with `./Test/run_stability_01_03.sh` from the project root. A passing run includes all 13 checks below.

| Fix | Regression suite | What must stay true |
| --- | --- | --- |
| 01 | [Deleted Steps](Fix01DeletedStepTests.swift) · 5 tests | A new Card never takes over a deleted target still referenced within the scanned collection. |
| 02 | [Routine copies](Fix02RoutineCopyTests.swift) · 4 tests | Copies follow their own children. Moves preserve identity. Unpublished edits leave saved plans intact. |
| 03 | [Focus titles](Fix03FocusTitleTests.swift) · 4 tests | The iOS portable adapter preserves custom titles, unrelated edits and intentional clearing. |

Use the [routine copy walkthrough](Routine-Copy-Manual-Verification.md) for physical controls and the discard dialog. Automated model tests do not exercise those taps.

## Adding the next fix

1. Use one Swift file per confirmed defect, following `Fix04ShortDescriptionTests.swift`. Reuse test classes through extensions when existing fixtures apply. Keep each test method in a single file.
2. Reproduce the defect with synthetic data and check the expected behavior after the repair. Include a nearby unaffected case.
3. Register the file in the PlenactTests Sources phase, the BugFixes Xcode group and [layout inventory](../Runner/layout.json). Add the case to this index. Keep the 01–03 profile scoped to those fixes.
4. Verify discovery in the production inventory and run the affected tests. Document manual checks only for behavior the automated tests cannot establish.
