# Cloud Synchronization Regression Suite

Run from PlenactiOS on a Mac with Swift, PHP CLI with PDO SQLite, and Python 3.9 or newer. This suite runs standalone and inside weekly and production checks. It never loads hosting credentials, opens the app store, contacts staging or runs server migrations. Use only synthetic inputs.

## Setup and execution

Use CPython linked to OpenSSL 1.1.1 or newer. The example uses Python 3.12. Install the pinned dependencies once if needed. An activated Python environment takes precedence over the cache.

```sh
envdir="$HOME/Library/Caches/Plenact/CloudSync/openssl-venv"
python3.12 -m venv "$envdir"
"$envdir/bin/python" -m pip install -r Tools/UserDataModel/requirements.txt
```

```sh
./Test/run_cloud_sync.sh
./Test/run_cloud_sync.sh --operations 10000 --seed 2401
```

The default run performs 1,000 seeded writes. For weekly or pre-release checks use 10,000 and compare runs on the same Mac. Set --max-p95-ms only against an agreed local budget. Use --output with a new path to override Test/out_cloud_*. Reports are report.md and report.json. A complete passing run requires exit code zero and eight PASS rows. Missing prerequisites, interrupted runs and missing reports give no release evidence. An individual failure leaves later scenarios running.

| Category | Evidence |
| --- | --- |
| 01 Data fidelity | Verify the frozen 1.0 pin, exercise PHP reads and auth helpers, run 1.2 contract tests and compare all populated fixture fields across a SQLite reopen. |
| 02 Transaction integrity | Use the real 1.0 PHP transaction engine and graph validator. Inject SQL failures before revision, transaction receipt, operation receipt and counter writes. Compare pre/post table contents, retry, reject conflicting and invalid writes, then read back records. The private 1.2 service also exercises session ownership, two database reopens, stale saves, retry, an interrupted insert and corruption detection. The SQLite adapter translates upserts and removes MySQL row locks. |
| 03 Concurrent editing | Two SQLite connections read one revision before racing. Exactly one wins and a reconciled change preserves the winner. This tests optimistic concurrency in a local simulation. |
| 04 Offline recovery | Exercise PHP snapshot and change reads, then simulate out-of-order delivery, an interrupted acknowledgement, restart, exact retry, changed retry and deletion conflicts in a durable outbox. |
| 05 Cross-platform compatibility | Swift JSON codec, simulated desktop edit or supplied WinRT result, SQLite revision readback and Swift decoding. Verify the one expected edit and the remaining document. |
| 06 Media integrity | PHP upload chunks, retry behavior, private file publication, corruption, ranges and SQLite binary readback. |
| 07 Backup and disaster recovery | SQLite backup, rejected truncation, restore, simulated epoch rotation and retained edit reconciliation. Also run PHP deletion journal and lifecycle policy tests. |
| 08 Performance and stress | Seeded Strike Plan objective writes compared to an independent in-memory record map. Validate a 365-day workspace with inspiration moments and 730 Chicago reminder times across daylight changes. The p95 measures local objective writes including commit. |

## Weekly and pre-TestFlight use

Run `./Test/run_resource_health.sh weekly` for combined local synchronization and simulator resource evidence. The production profile also requires the local suite, using the interpreter selected by `--python`. Each combined run stores the two cloud reports under `Test/out_NNNN/cloud-sync/`. The parent command fails on a nonzero suite exit, missing report, incomplete categories or a workload other than 10,000 writes. Standalone runs remain configurable. The Windows codec leg remains separate.

## Optional Windows codec leg

Transfer only the generated to-windows.json to the Windows checkout. Build DemoWorkspaceTest with App/Scripts/Build.ps1 -Test. From the PlenactWin root in **Command Prompt** use binary-safe redirection.

```bat
Test\WinUI\x64\Debug\DemoWorkspaceTest.exe --sync-probe to-windows.json > from-windows.json
```

Check the command succeeded. Transfer the result back to the Mac and run the following from PlenactiOS.

```sh
./Test/run_cloud_sync.sh --windows-result /path/to/from-windows.json
```

The runner checks the supplied document's contents. It cannot verify which program generated it. The WinRT command uses the synthetic workspace ID and a Unicode title, edits the outcome note and skips the normal desktop store entirely.

## Release boundary

The private service remains pinned to Model 1.0. Model 1.2 checks use a synthetic snapshot and test-only persistence. No result here verifies physical-device sync, native outboxes, MySQL lock behavior, HTTPS delivery, real backup restoration, production latency or a 1.2 server. Require separate isolated staging evidence and both native adapters before enabling live synchronization.

## Native Strike Plan handoff

In a combined development checkout, run ./Tools/Continuity/run.sh from the parent workspace.
StrikePlanTests.testPortableStrikePlans saves synthetic objectives to isolated preferences and
exports one ordered Model 1.2 group through StrikeBook.portablePlans(resolve:). Only the test
maps the known fixture Card. Production callers must supply durable owner-qualified identities
and reject stale links. The test never uploads a user workspace or changes notification settings.

The parent runner checks this group inside a complete synthetic workspace, reopens SQLite and
tests the desktop projection. This is separate from the simulated Windows edit in category five.
