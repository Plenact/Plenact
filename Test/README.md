# Plenact tests

Start with the [test operations and Support playbook](../Doc/Testing/README.md): prerequisites, selection, numbered output, release acceptance, and failure triage. See [verification and blockers](../Doc/Testing/Release-Confidence-Status.md) before treating the gate as release-ready.

## Scheduling relocation

Run `python3 Test/Runner/run_tests.py schedule_relocation` for the focused simulator checks.
See [Scheduling](Scheduling/README.md) for the scenario matrix, stress workload and evidence.

## Performance and integrity

Run \`python3 Test/Performance/run.py quick\` from the project root. See the
[performance guide](Performance/README.md) for stack budgets, the scaling ladder,
nightly workloads, elapsed time and memory reports, and integrity checks.

## Focused stability check for Fixes 01–03

Run `./Test/run_stability_01_03.sh` from the project root on macOS with Xcode.
Use `Test\run_stability_01_03.bat --plan` on Windows to inspect selection only.
The runner uses a fresh QA Simulator and writes results to the next `Test/out_nnnn/`.
Check `report.html` for PASSED and 14 passing tests. See `selected-tests.json` for
the exact methods and `native.xcresult` for individual failures. A missing selector,
failure or skip blocks a pass.

| Fix | Automated checks |
| --- | --- |
| 01 | Six tests cover deleted Step targets across collections and after reload, archived references, owner identity, movement and Description links. |
| 02 | Four tests cover batch and nested links, copy order, independent edits, duplicate, move, timing and reopening without saving. |
| 03 | Four tests cover portable Focus titles, fallback, clearing, unrelated edits, malformed data, rich links and schedules. |

These are model and persistence checks. Use the [iPhone walkthrough](BugFixes/Routine-Copy-Manual-Verification.md)
for touch targets and the actual discard dialog when the UI changes. Desktop interoperability
and release acceptance still require separate checks.

## Focused stability check for Fixes 04–09

Run `./Test/run_stability_04_09.sh` on macOS or `Test\run_stability_04_09.bat --plan` for a Windows inventory.
Expect 26 passing XCTest methods and a successful private-input check. The QA runner uses a synthetic Debug profile on every checkout.
See [verification details and iPhone checks](BugFixes/README.md#fixes-0409).

## Run a profile

On macOS with Xcode:

```sh
./Test/run_developer_test_support.sh
./Test/run_defense_testing.sh
./Test/run_edge_case_testing.sh
./Test/run_production_test.sh --python /path/to/qa-venv/bin/python3
```

Matching `.bat` entry points support Windows planning (`--plan`); native iOS execution requires macOS/Xcode. Each invocation creates a new `Test/out_nnnn/` beside the runners. These ignored folders retain reports and diagnostics without overwriting earlier runs.

Production fails on failed/skipped/missing tests, missing coverage, or missing release prerequisites. A clean commit, reviewed coverage floor, and matching device/distribution acceptance evidence are required for release approval. Planning output never counts as execution. No runner deploys, commits, restores personal data, or selects a personal simulator.

## Organization

| Directory | Responsibility |
| --- | --- |
| Boards | Cards, Notes, attachments, sections, movement, interactions, archive and activity |
| [BugFixes](BugFixes/README.md) | Regression tests and device checks organized by fix number |
| Capture | New-item creation and multiline/paste behavior |
| [Scheduling](Scheduling/README.md) | Moving schedules, reminder planning, Undo and repeated transfers |
| Planning | Calendar, app return, reminders, settings, review, templates and history |
| Profile | Local profile, personal direction/reflections, saved places |
| Library | Saved label filters |
| Persistence | Checked writes, backup, restore, recovery, and checklist migration |
| Migration | Portable/native migration and edited-export compatibility |
| Support | Shared XCTest helpers and hosted-view fixtures |
| Runner | Profile orchestration, inventory, reporting, and runner self-tests |

Existing XCTest class/method identities and Xcode membership are retained. Register new Swift files in the test target. Production includes every inventoried method; other profiles overlap and use documented domain/risk naming rules.

## Manual verification

- [Fix 02 · Routine copies on a physical iPhone](BugFixes/Routine-Copy-Manual-Verification.md)

## Evidence

- [Detailed feature coverage and historical acceptance notes](Coverage-Notes.md)
- [Release-confidence verification and blockers](../Doc/Testing/Release-Confidence-Status.md)
- [Operations and Support playbook](../Doc/Testing/README.md)
- [Launch reliability risks](../Doc/RISKS.md)

Counts and line coverage are evidence, not production guarantees. Device, distribution, notification delivery, performance/soak, and supported-OS acceptance remain explicit release responsibilities.
