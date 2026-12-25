# Plenact tests

Run the [Cloud Synchronization Regression Suite](CloudSync/README.md) with `./Test/run_cloud_sync.sh` from PlenactiOS. It uses synthetic data and local databases. Live staging and native sync are separate acceptance steps.

Start with the [test operations and Support playbook](../Doc/Testing/README.md): prerequisites, selection, numbered output, release acceptance, and failure triage. See [verification and blockers](../Doc/Testing/Release-Confidence-Status.md) before treating the gate as release-ready.

## Resource health

On a Mac with Xcode and an iOS Simulator runtime, run from the repository root.

```sh
./Test/run_resource_health.sh
./Test/run_resource_health.sh weekly
```

Open `ResourceHealth.html` in the printed folder for the [offline dashboard and Git replay instructions](Performance/README.md#resource-health-dashboard). Review warnings separately from the test verdict.

Choose the first command for a quick check or the second for the weekly and pre-TestFlight workload.
Weekly runs include both the 10,000-item simulator workload and 10,000 synthetic database writes.
The production profile requires the same local sync suite using its model interpreter.
See [cloud test prerequisites](CloudSync/README.md) for PHP and Python setup.
From inside `Test/`, use `./run_resource_health.sh weekly`. The launcher prints a new
numbered output directory at startup and the report path when finished.

- Weekly runs also require all eight categories in `Test/out_NNNN/cloud-sync/report.md` to pass.
- Open `Test/out_NNNN/performance.md` for the resource table, warnings and stack checkpoints.
- Keep `performance.json` for rebuilding the dashboard. Compact comparisons survive numbered folder cleanup in ignored `Test/.resource-history/`.
- Review `native-tests.log` and `native.xcresult` for individual simulator tests.

A passing run can still have resource warnings. Review the headroom table before release.
Add `--plan` to preview test selection without starting a simulator or writing a report.
See [performance and integrity](Performance/README.md) for all workloads and device log analysis.

## Scheduling relocation

Run `python3 Test/Runner/run_tests.py schedule_relocation` for the focused simulator checks.
See [Scheduling](Scheduling/README.md) for the scenario matrix, stress workload and evidence.

## Spacing after definitions

Leave exactly two empty lines after a completed Swift or Python function, method,
initializer or class before the next header, declaration or statement. Keep
decorators and attributes with the declaration. No extra lines are needed at
the end of a file, before a closing brace or before a continuing branch.
The documentation checks enforce this convention, including for nested helpers.
Run them after formatting, since Python formatters may shorten gaps inside classes.

## Python documentation

Run `python3 Test/Runner/python_headers.py` from the repository root with Python
3.9 or later and Git. The checker reads tracked and new non-ignored Python
sources without importing them. Run its fixtures with
`python3 -m unittest discover -s Test/Runner -p 'test_python_headers.py'`.
Developer support, production and performance runs write `python-header-tests.log`
and `python-headers.log` before the Swift checks.

Use [the checker](Runner/python_headers.py) as a working example. Keep a shebang
first when present, followed by the file banner, module description and imports.
For existing files the creation date records the earliest available Git history.
Use four spaces and aim for 100 columns. Use exactly 100 columns for file and
section dividers (`# ` followed by 98 equals signs). Use `@class` for classes and
`@fcn` for functions and methods. Include the class name, its base or kind in
parentheses and an `@section Purpose` group. Place the header immediately above
the first decorator or definition. Start each border at the declaration indentation
and fill through column 100 with hash signs. Prefix fields with a hash and a
space. Use a single indented hash for each empty separator line.
Separate the summary, class purpose, inputs and result with one blank line.
Document each input in signature order except the implicit method receiver.
Keep the result type in sync with the Python annotation. Review the prose and
type choices manually when behavior changes.

## Swift documentation

Run `python3 Test/Runner/swift_headers.py` from the project root on macOS with
Xcode selected. This checks the working tree, including new Swift files visible
to Git. Ignored build products are excluded. No simulator or third-party
packages are required.

Developer support, production and performance runs check the scanner fixtures
and source headers before creating a simulator. Plan-only and focused profiles
skip this step. See `header-tests.log`, `swift-headers.log` and
`swift-headers.json` in the numbered results folder. Exit 1 indicates header
issues and exit 2 indicates a tooling failure in the standalone check.

Follow [the Swift template](../Doc/Style/style.swift). The checker matches file
names, type summaries and purpose sections, and the signatures of functions,
initializers and member properties with accessors or observers. Use external
labels in `@fcn`, internal names in `@param`, and `[in,out]` only when the
parameter itself is inout. Keep one empty comment line between groups.
Only `Src/App.swift` carries author and revision fields. Review the accuracy
of the prose when behavior changes without a change in signature.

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
