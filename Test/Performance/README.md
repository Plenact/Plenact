# Plenact performance and integrity

Run from the PlenactiOS repository root on a Mac with Xcode and an installed iOS Simulator runtime.

```sh
./Test/run_resource_health.sh quick
./Test/run_resource_health.sh nightly
./Test/run_resource_health.sh weekly
./Test/run_resource_health.sh endurance
./Test/run_resource_health.sh limits
```

Use `--plan` to print selectors without running. Use `--runtime` and `--device-type` for other installed simulator configurations. The runner creates a new simulator, uses the synthetic places file, runs serially and deletes only its own simulator and build directory. Never aim stress workloads at a personal install. Test workloads require no sign-in, notifications, personal photos or live data.

| Workload | Largest dataset | Create/edit/move/delete cycles | Today/Week mounts | Save and restore rounds |
|---|---:|---:|---:|---:|
| quick | 100 | 20 | 2 | 1 |
| nightly | 1,000 | 1,000 | 10 | 3 |
| weekly | 10,000 | 1,000 | 50 | 5 |
| endurance | 1,000 | 1,000 | 500 | 10 |
| limits | 100,000 | 1,000 | 50 | 5 |

Developer and production regression runs include the quick checks. Focused bug and edge profiles retain their own selectors. Run endurance before a release. The GitHub workflow supports manual dispatch. Scheduled jobs require the repository variable `PLENACT_PERFORMANCE_SCHEDULE=enabled` and a compatible hosted macOS runner. Monday through Saturday runs use nightly, Sunday uses weekly at 06:25 UTC. Limits stays manual. Hosted jobs may consume billable minutes.

## Read the evidence

Open the latest `Test/out_NNNN/performance.md`. JSON preserves counts, stack allocations and RSS changes. Logs and the native result bundle stay in that ignored directory. The standalone runner compares with the most recent local passing standalone run of the same level, architecture, simulator type, runtime and Xcode. An explicit baseline takes priority.

```sh
./Test/run_resource_health.sh limits --baseline Test/Performance/Reports/v2.2.2-limits.json --runtime com.apple.CoreSimulator.SimRuntime.iOS-27-0
```

The [first limits run](Reports/v2.2.2-limits.md) used a development build of 2.2.2 (1) with the Week fix, Xcode 27.3 and the iPhone 15 Pro Max simulator. It used an isolated source copy and a test simulator reused during development. Use several clean runs on the same machine to calibrate timing thresholds. An automated pass requires complete evidence, successful native results and integrity assertions. Wall times are observations. A passing result can still expose a slow path.

## Resource headroom

Every tier samples the test host before and after each measured operation. Start with quick after a change. Use weekly for 10,000 items and ten years of synthetic Strike Plan history (3,650 daily boards with eight completed objectives each). Quick uses 100 days and nightly and endurance use 1,000. The history check verifies an in-memory JSON round trip independently of the calendar. It does not write ten years of data into preferences.

The resource table in performance.md reports the most demanding sample, reference, remaining margin and percentage. performance.json keeps the raw observations under resources.samples. Watch starts at 80% and over at 100%. These are review warnings. Missing measurements, incorrect content and the existing hard stack gates fail the run. A passing run can still require investigation.

| Reading | Interpretation |
|---|---|
| Sampled footprint | Largest physical footprint at an operation boundary. The provisional 512 MiB review budget includes XCTest and fixture copies. Short peaks can be missed. |
| iOS estimate | On physical iOS, each PLRESOURCE line ends with footprint and additional available process memory in bytes. The report uses the highest simultaneous footprint / (footprint + available). The allowance changes with device pressure. Simulator reports -1 for unavailable. |
| Net after UI teardown | Signed difference from before the first Today mount to 500 ms after releasing the last hosted view. Review at 64 MiB growth. Compare quick, weekly and endurance before investigating retention in Instruments. |
| Largest sample vs free space | Largest individual encoded fixture divided by available test volume bytes before the calendar ladder. Simulator space belongs to the host. Backups and temporary copies need additional space. |
| UI mount and CPU | Provisional 250 ms maximum mount and 150 ms mean process CPU per mount, assessed separately for Today and Week. CPU work can help target energy investigations. Use device profiling for actual power consumption. |

Standalone runs also flag increases of at least 25% against a matching baseline, with minimum increases of 20 ms for median elapsed or mean CPU and 32 MiB for footprint. Recheck on the same machine before adjusting budgets. The runner ignores older automatic baselines without environment metadata.

For physical confirmation use a dedicated test phone and the matching test selectors from run.py quick --plan in Xcode. Save the XCTest console output locally and run `./Test/run_resource_health.sh quick --device-log /path/to/console.log`. This offline mode marks the result as observations only. Missing workload evidence is reported and returns a nonzero exit status. It does not copy the raw log or use the results as an automated baseline. The standalone runner always creates a simulator. Never infer phone memory capacity from simulator RSS or Mac RAM.

## PERF-01 · Stack safety

Debug XCTest hosts emit a marker when a sampled depth increases on a thread. Locations include app initialization, Today, Week menu construction, Card and Note rendering, Add, linked Steps, routine application, calendar save and backup install. No probe is compiled into Release. High-water observations at these locations can miss deeper calls elsewhere.

The main-thread reporting budget is the smaller of the actual allocation and 1,008 KiB, the usable stack seen in the affected iPhone reports. Worker checks use their actual thread allocation. Under 40% is healthy, 40% through under 60% calls for monitoring, 60% through 75% calls for investigation, and above 75% fails the run. Two existing Week and Card checks keep their tighter 512 KiB bound. Review these limits against device samples. If a checkpoint disappears, investigate test coverage before renaming or removing it.

## PERF-02 · Scaling and responsiveness

The ladder runs 100, 1,000, 5,000, 10,000, 25,000, 50,000 and 100,000 synthetic items up to the selected maximum. Each step builds one dense list, searches for the last record, orders times, plans local reminder events, reschedules windows, encodes and decodes the calendar, and writes and reads a temporary file. The decoded workspace and stored bytes must match. Timings count operations once per size. The last started and last finished sizes distinguish a workload failure from a completed measurement. The largest completed step is a lower bound for this fixture, never a supported device capacity.

The Week paging test opens seven lists of eight items each and animates the native scroll offset through all seven and back. It reports the longest display-link interval per transition, flags gaps above 50 ms for review, and checks the final offsets. It excludes initial layout and does not synthesize finger gestures.

App initialization measures the app initializer, excluding process startup and first paint. UI tests alternate hosted Today and Week roots containing 12 items. Display-link intervals include the cost of mounting whole views. These are neither tab taps nor exact dropped-frame counts. A simulated memory-warning callback exercises the controller without exhausting the host. RSS samples include the test process and extra copies retained for comparisons. CPU is elapsed process CPU time, which can exceed wall time. Calendar bytes measure encoded size and media bytes measure the JPEG. Timing and memory changes warrant repeat runs and Instruments before attributing a cause.

## PERF-03 · Stress and data integrity

Every workload also runs the [scheduling transfer test](../Scheduling/README.md). The report requires a single `relocate/1000` sample for 1,000 transfers across Weeks and Library destinations. Each transfer checks the moved item after encoding and decoding. Earlier baselines have no comparison for this measurement.

Fixed dates, data patterns and deterministic item IDs make runs repeatable. Isolation identifiers, generated edit records and timestamps can vary. Tests check exact membership and fields, preserved edit history, retired IDs, bookmarks, links, completion history, reminders and saved calendar equality. A 100-item calendar uses actual save and reopen paths. Each backup round uses a separate 20-item workspace with an inline image and attachment. Recovery verifies the original bytes, restored image dimensions and the decoded calendar. A simulated disk-full error tests rollback, protection of the retained recovery point, explicit undo and successful retry.

Additional selectors cover rejected writes, interrupted saves, daylight saving time, pinned zones, lifecycle policy, routine changes and navigation. The longer workloads exercise a 1,000-item Step chain, repeated routine application and repeated opening and closing of a Week Card. Notification requests are planned in memory. The suite never delivers them.

## Before release

Use an isolated physical test device for a short confirmation after changes to rendering, launch, persistence or notification delivery. Use a synthetic profile, record the build, OS and device, then cold-launch, visit Week from the toolbar, Today’s Focus and Day, open a complex Card and Note, add with the keyboard visible, background and resume, and verify after relaunch. Use Instruments for actual launch time, frame hitches, allocations and leaks. Device limits, true low-memory termination, real power loss and live notification delivery require separate evidence. Keep raw device diagnostics out of source control.

Pressure runs also include the [seeded moves, transaction recovery and reminder checks](../Scheduling/README.md#repeatable-stress-and-recovery-checks). These are correctness checks without timing thresholds.
