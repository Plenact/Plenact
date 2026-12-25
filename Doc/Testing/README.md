# Plenact test operations and Support playbook

Run the [Cloud Synchronization Regression Suite](../../Test/CloudSync/README.md) with `./Test/run_cloud_sync.sh` from PlenactiOS. It uses synthetic data and local databases. Live staging and native sync are separate acceptance steps.

See [implementation status and current blockers](Release-Confidence-Status.md) before interpreting this infrastructure as release approval.

## Start here

Run from any directory. Entry points live in `Test/`, with all output beside them in a new `out_0001`, `out_0002`, … directory. Allocation is atomic and shared by all four profiles: existing results are never overwritten. A run always writes `summary.json`, `report.md`, `report.html`, and `gate-junit.xml`, including prerequisite failures and interruptions handled by the runner. Abrupt machine/process termination can leave partial evidence; an absent final summary is never a pass.

| Entry point (`.bat` and `.sh`) | Purpose | Native selection |
| --- | --- | --- |
| `run_developer_test_support` | Iteration across creation, profile, Library, reminders, template history, and checked saves | Capture/Profile/Library plus persistence-write, reminder, and template-history suites |
| `run_production_test` | Full automated pre-release verification and release-readiness gate | Every inventoried XCTest, no exclusions or automatic retries |
| `run_defense_testing` | Protect stored content and fail safely | Recovery/restore/write suites plus named rejection, corruption, rollback, conflict, preservation, and isolation regressions |
| `run_edge_case_testing` | Exercise difficult inputs and transitions | Named empty/missing/duplicate/ambiguous, time/calendar, precision, cancellation, interruption, legacy, paste, and accessibility regressions |

Selections are generated from real XCTest methods at each run. `inventory.json` lists all methods; `selected-tests.json` gives exact selectors and source paths. Review the selection whenever adding or renaming tests: defense/edge matching is a transparent naming-based starting point, not proof of exhaustive risk coverage. The production profile always includes all tests, including new ones. The other profiles intentionally overlap.

Defense here means local defensive correctness, not penetration testing or certification. Edge-case testing is a bounded regression suite, not a randomized fuzzer, long-duration soak, disk-exhaustion test, or measured performance benchmark. Those remain additional release-confidence work. Current hosted tests do not replace physical gesture or alarm-delivery acceptance.

## Platform and prerequisites

- Native iOS execution requires **macOS, full Xcode, Git, selected command-line developer directory, Python 3.9+, and an installed iOS Simulator runtime** compatible with the project. The result parser uses modern `xcresulttool get test-results summary` and `xccov`; unsupported tools fail visibly rather than assuming success.
- On a Mac use the executable `.sh` file. `.bat` files are Windows entry points to the same Python engine; Windows can use `--plan`, but actual iOS testing fails clearly because Xcode cannot run there. They do not silently run a reduced Windows suite or connect to a Mac over SSH.
- The default device type is iPhone 17; override with `--device-type IDENTIFIER` and optionally `--runtime IDENTIFIER` for an installed supported pair. Each run creates its **own** `Plenact QA out_nnnn` simulator, boots it, and shuts it down afterward. No personal simulator is selected, reset, erased, or deleted. QA simulators are retained for diagnosis; remove them later through Xcode when their evidence is no longer needed.
- Weekly and production runs require Swift and PHP 8.1+ with PDO SQLite. Both also require Python packages pinned in `Tools/UserDataModel/requirements.txt`. Prepare an isolated environment explicitly; the runner does not install anything:

```sh
python3.12 -m venv $HOME/Library/Caches/Plenact/CloudSync/openssl-venv
$HOME/Library/Caches/Plenact/CloudSync/openssl-venv/bin/python3 -m pip install -r Tools/UserDataModel/requirements.txt
```

No profile contacts live APIs, deploys, publishes, restores a personal backup, or uploads user content. The existing native tests use synthetic fixtures and isolated storage; retain that rule for future tests.

## Everyday developer use

```sh
./Test/run_developer_test_support.sh --plan
./Test/run_developer_test_support.sh
./Test/run_defense_testing.sh
./Test/run_edge_case_testing.sh
```

Windows planning example:

```bat
Test\run_developer_test_support.bat --plan
```

`--plan` writes an inventory and selection only, marked **PLAN_ONLY**. Its successful exit means planning completed; it does not establish that any test ran. Normal execution collects code coverage even for a subset, but that coverage measures only that profile's execution. Do not present it as full application coverage.

Each native test has a 120-second execution allowance, and the per-command timeout defaults to 1800 seconds; use `--timeout SECONDS` for a deliberate change. No automatic retry hides a first failure. A native execution-allowance message stops the command before Xcode can restart into remaining tests; partial diagnostic/coverage extraction is attempted and never changes failure into success. A timeout terminates the command process group and fails the run. A retained result can be incomplete. Run profiles sequentially on a workstation to avoid resource contention.

## Weekly and pre-TestFlight checks

Before every TestFlight release, run the weekly workload on the candidate revision from the repository root. Activate the environment above with `source $HOME/Library/Caches/Plenact/CloudSync/openssl-venv/bin/activate` or use the [cached environment](../../Test/CloudSync/README.md).

```sh
./Test/run_resource_health.sh weekly
```

Open `ResourceHealth.html` in the printed folder for the [offline dashboard and Git replay instructions](../../Test/Performance/README.md#resource-health-dashboard). Review warnings separately from the test verdict.

- [ ] Check the printed output directory for a passing run and complete evidence. Resolve failed checks and rerun after relevant changes.
- [ ] Confirm all eight local categories passed in `cloud-sync/report.md`, including 10,000 writes. Retain the adjacent JSON and `cloud-sync.log`. A missing or failed report blocks the check. The weekly runner still collects resource measurements if the local sync check fails.
- [ ] Review `performance.md` even when the run passes. Compare first and repeat Today and Week mounts, CPU, memory growth and the highest stack checkpoint. Investigate warnings and record the release decision.
- [ ] Retain `performance.md` and `performance.json` with the candidate build and commit. Confirm suspected user-facing stalls or memory pressure on a dedicated physical device.

The [resource suite](../../Test/Performance/README.md) uses a disposable simulator. This manual check complements the production gate and device acceptance below.

## Production release gate

```sh
./Test/run_production_test.sh --python $HOME/Library/Caches/Plenact/CloudSync/openssl-venv/bin/python3
```

The production profile independently requires the same 10,000-write local synchronization checks using its `--python` environment. It also runs runner self-tests, model publication validation, model/tooling regressions, release-notes tooling tests, the complete native suite with coverage, a Release simulator build, and static analysis. It does not publish or create a signed App Store archive. It does not run server integration tests against production or a staging database. Existing server-only checks require their separately prepared environment and remain outside this iOS release gate.

A successful XCTest command is insufficient: parsed results must account for every inventoried test with no failures or skips. Missing/malformed results, zero/missing app coverage, command failures, or timeout fail the run. Test exclusions and automatic retries are not supported. An intentional environment-dependent skip must be investigated and resolved for the gate; it is not silently waived.

Every successful native run produces a measured application line-coverage baseline. There is deliberately no invented percentage threshold. Review the full production baseline, identify critical untested paths, and choose a justified floor. Pass that reviewed fraction as `--min-line-coverage`, such as `0.70` **only if that is the floor actually approved**. A numeric floor does not replace risk review or prove branch/scenario coverage.

A release pass additionally requires:

1. A clean committed working tree, including the exact source and test changes under review.
2. A supplied and met application line-coverage floor.
3. A completed `manual-release-template.json`, with commit and `VERSION (BUILD)` matching this run, named reviewer/time, device/OS details, the distribution artifact reference, and evidence for every required check.

Copy the template outside the ignored output tree for durable release records, fill it after actual acceptance, then run:

```sh
./Test/run_production_test.sh \
  --python $HOME/Library/Caches/Plenact/CloudSync/openssl-venv/bin/python3 \
  --min-line-coverage APPROVED_FRACTION \
  --release-evidence /absolute/path/to/release-evidence.json
```

Replace the placeholder with a positive number greater than 0 and at most 1. The runner checks evidence completeness and identity; it cannot independently authenticate a human attestation or prove a TestFlight binary came from the recorded source. The release owner remains responsible for that provenance. Evidence must be rerun/reviewed after relevant changes. No `.bat` or `.sh` file grants release approval by itself.

### Status and exit codes

| Status | Exit | Meaning |
| --- | --- | --- |
| `PASSED` | 0 | Selected automated checks passed; for production the release prerequisites also passed |
| `PLAN_ONLY` | 0 | Inventory generated, no execution; never release evidence |
| `AUTOMATION_PASSED_RELEASE_BLOCKED` | 3 | Automated production checks passed, but clean source, coverage policy, or manual release evidence is missing |
| `FAILED` | 1 | A prerequisite, command, test count/result, skip, coverage, or cleanup check failed |
| `INTERRUPTED` | 130 | Operator interrupted execution |

For automation, run production **without `--plan`**, preserve all nonzero exit codes, and archive the output folder regardless of success. Do not convert exit 3 into release approval. No remote CI permissions or self-hosted runner exposure are configured by these scripts.

## Required device and distribution acceptance

Record expected/actual outcome, build/device/iOS, date, reviewer, and evidence for each item:

- **Upgrade preserves data:** install over a representative earlier build; compare Cards, Notes, schedules, media, templates, labels, reflections, and settings. Never use the user's only data copy as a fixture.
- **Backup and recovery:** export synthetic representative content, restore/compare all supported fields and originals, test Undo and rejection of invalid input; retain exact build and artifacts. Simulator-only recovery controls do not prove physical-device recovery availability.
- **Launch/resume/offline:** fresh and large-workspace launch, interruptions during restoration/reveal, lock/unlock, offline/connected, Reduce Motion, midnight/week rollover. Resolve or explicitly block release for the TestFlight launch-stall investigation in [RISKS](../RISKS.md).
- **Notifications/alarms/permissions:** allow/deny/revoke, actual scheduled delivery on a physical device, changed/canceled/completed plans, app background/lock, time zone and daylight-saving transitions; record applicable OS limitations.
- **Core navigation:** create/edit/reopen Cards/Notes from Focus/Day/Week/Library, checklists/paste, headers/covers/Gallery, swipe versus tap, delete/Undo, and return state.
- **Accessibility:** large text, VoiceOver action labels/order, Reduce Motion, light/dark/contrast, and readable error states.
- **Supported matrix:** record actual oldest/current supported OS and representative device sizes. Simulator runs on one latest runtime are insufficient.
- **Distribution/support:** install the intended signed/TestFlight artifact, retain matching archive/dSYMs, verify version/build reporting, known issues, and recovery/escalation guidance. Test a Release simulator build as an automated check, not a substitute for the distributed binary.

## Output inventory and retention

`summary.json` is the machine-readable top-level outcome. `report.html`/`report.md` are the human entry points. Command `.log` files retain exact output; `steps` includes arguments and exit codes. `source-hashes.json`, commit and dirty-state evidence identify the run. `native.xcresult` contains Xcode test diagnostics/attachments; `native-summary.json` contains parsed counts. `coverage.json` contains target/file/function line-coverage data. `DerivedData` supports diagnosis but is bulky. The manual evidence template starts pending.

These folders are ignored by Git. Copy a completed release's report, source identity, selection, native summary, coverage, manual evidence, and `.xcresult` into the team's controlled release evidence storage **before** cleanup; no central retention storage is configured automatically. Keep the matching signed archive/dSYMs separately. Do not publish logs automatically. They may include machine paths and test attachments, including bundled developer-default fixtures; inspect and redact before sharing with customers. Do not assume all evidence is safe for external distribution. Do not request a user's private workspace or backup by default.

## Support triage playbook

1. Obtain app version/build, device/iOS, approximate incident time/time zone, affected action, expected/actual result, and whether the issue survives a safe reopen. Do not begin with reinstalling, clearing data, or restoring a backup.
2. Find the release's retained verification pack and known issues. Confirm the reported build matches it; current checkout tests cannot retroactively validate an older binary.
3. For developer reproduction use synthetic data on a dedicated QA simulator. Start with developer support; use defense for data preservation/recovery or edge cases for time/input/interruption conditions. Run the full production profile after a fix before release acceptance.
4. Read `summary.json` and the first failed command log. Distinguish environment/preflight, test assertion, result-parser/count mismatch, intentional skip, coverage, manual evidence, or timeout. Inspect `native.xcresult` in Xcode for assertion details and attachments.
5. Preserve the original failed output folder. A rerun gets a new folder. Compare outcomes; do not erase the first failure or repeatedly retry until green. Investigate nondeterminism and resource contention.
6. For suspected data loss, save failure, corrupted recovery, launch stalls, or alarm delivery failures, escalate to the release owner with the minimal diagnostic bundle. Preserve user data and original evidence. Never have a support script run destructive recovery automatically.
7. Record reproduction, affected builds, fix/verification references, remaining risk, and a user-safe workaround. Update the regression selection, known issues, and release checklist as appropriate.

## Maintenance

Keep XCTest class/method identities stable during file moves. Register new Swift files in the Xcode target and retain unique selectors; the inventory/count checks detect mismatches, but review the target itself too. Maintain profile rules in `Test/Runner/run_tests.py`, its self-tests, and documentation together. Add tests for meaningful failure contracts and customer incidents; avoid inflating counts with mirrored implementation assertions. Production testing is a maintained process, not a one-time runner installation.
