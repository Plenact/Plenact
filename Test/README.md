# Plenact tests

Start with the [test operations and Support playbook](../Doc/Testing/README.md): prerequisites, selection, numbered output, release acceptance, and failure triage. See [verification and blockers](../Doc/Testing/Release-Confidence-Status.md) before treating the gate as release-ready.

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
| Capture | New-item creation and multiline/paste behavior |
| Planning | Calendar, app return, reminders, settings, review, templates and history |
| Profile | Local profile, personal direction/reflections, saved places |
| Library | Saved label filters |
| Persistence | Checked writes, backup, restore, recovery, and checklist migration |
| Migration | Portable/native migration and edited-export compatibility |
| Support | Shared XCTest helpers and hosted-view fixtures |
| Runner | Profile orchestration, inventory, reporting, and runner self-tests |

Existing XCTest class/method identities and Xcode membership are retained. Register new Swift files in the test target. Production includes every inventoried method; other profiles overlap and use documented domain/risk naming rules.

## Evidence

- [Detailed feature coverage and historical acceptance notes](Coverage-Notes.md)
- [Release-confidence verification and blockers](../Doc/Testing/Release-Confidence-Status.md)
- [Operations and Support playbook](../Doc/Testing/README.md)
- [Launch reliability risks](../Doc/RISKS.md)

Counts and line coverage are evidence, not production guarantees. Device, distribution, notification delivery, performance/soak, and supported-OS acceptance remain explicit release responsibilities.
