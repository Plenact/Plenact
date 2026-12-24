# ==================================================================================================
#  Justin Reina | performance.py
#  Purpose : Parse public, synthetic performance markers. Never include user content in reports.
#  License : Proprietary unless otherwise specified in the repository
#  Author  : Justin Reina, Firmware/Embedded & Systems Engineering
#  Created : 2026-12-22
#  Last Rev: 2026-12-24
# ==================================================================================================
"""Parse public, synthetic performance markers. Never include user content in reports."""

from __future__ import annotations

# ==================================================================================================
# Imports & Globals
# ==================================================================================================
from typing import Optional
from pathlib import Path
import json
import math
import re
import statistics
from collections import defaultdict


# ==================================================================================================
# Constants & Types
# ==================================================================================================

ROUTES = """
PlenactBoardDocumentTests/testLibraryHeaderStackWithMyWeek
PlenactBoardDocumentTests/testTodayFocusRefreshesLiveWorkspaceEdits
PlenactBoardDocumentTests/testWeekRowOpensNoteWithStepsAfterReturningToBoard
PlenactBoardDocumentTests/testWeekCardActionMenuStack
PlenactBoardDocumentTests/testCardHeadingStackFromWeekAndStandaloneList
PlenactBoardDocumentTests/testWeekRowOpensCardWithArtworkAndLabels
PlenactBoardDocumentTests/testNewCardAddWithFocusedTitleSubmitsOnceAndDismisses
PlenactBoardDocumentTests/testNewCardRepeatedLaunchPreservesTodayFocusAfterCheckedSave
""".split()
PRESSURE = """
ScheduleRelocationTests/testSeededScheduleRelocations
ScheduleRelocationTests/testInterruptedScheduleMovesRecoverAndRetry
ScheduleRelocationTests/testReminderChurnAcrossMoves
ScheduleRelocationTests/testReminderCapacityProtectsUnrelatedRequests
PlenactBoardDocumentTests/testCardMovementPersistsInWeekAndPersonalBoardWithoutChangingOtherBoards
ChecklistMigrationTests/testLinkedStepsUseQualifiedIDsRejectCyclesAndReflectReopening
PlanSettingsTests/testRoutineCopyMoveAndClockPreserveDaysAndDuration
Fix08StepIndexTests/testRepeatedStepRendering
MigrationContentTests/testPinnedDatesResolveFoldOccurrencesAndSpringTransition
MigrationStudioTests/testEditedScheduleUsesPinnedTimeZoneAndPrecision
LocalBackupRestoreTests/testInstallationFailureRestoresPreviousDestination
PlenactBoardDocumentTests/testVerifiedPreferenceWriteRejectsMismatchedReadbackAndAllowsRetry
PlenactBoardDocumentTests/testPlanningStoresRetainWriteErrorsAndOriginalDocuments
PlenactBoardDocumentTests/testEveningReviewTransactionRecoversInterruptedAndFailedWrites
AppReturnTests/testOpenWorkOverridesTimeoutAtEitherLifecycleBoundary
PlanReminderTests/testStartReminderScheduleEditorsRenderAllPrecisionsWithoutSaving
""".split()
REQUIRED = """
PerformanceBenchmarksTests/testWorkspaceScaling
PerformanceEnduranceTests/testRepeatedTodayWeekRendering
PerformanceStackTests/testRoutineAndLinkedSteps
ScheduleRelocationTests/testRepeatedScheduleRelocationAcrossWeeksAndLibrary
PerformanceIntegrityTests/testMutationAndPersistence
PerformanceIntegrityTests/testBackupAndMediaRecovery
""".split()
LEVELS = dict(
    quick=(100, 2),
    nightly=(1000, 10),
    weekly=(10000, 50),
    endurance=(1000, 500),
    limits=(100000, 50),
)
SIZES = [100, 1000, 5000, 10000, 25000, 50000, 100000]
STACK = set("launch today capture week card note routine steps restore save".split())


# ==================================================================================================
# Core Domain
# ==================================================================================================


####################################################################################################
# @fcn        selection
# @brief      Select route checks and optional stress cases by test identifier.
# @details    Resolve every required identifier before starting a performance run.
#
# @param[in]  tests   Discovered test inventory.
# @param[in]  stress  Include the pressure scenarios.
#
# @return     (list[dict]) Ordered test cases to run.
####################################################################################################
def selection(tests: list[dict], stress: bool = True) -> list[dict]:

    ids = ["PlenactTests/" + name for name in ROUTES + REQUIRED + (PRESSURE if stress else [])]
    by_id = {t["id"]: t for t in tests}
    missing = set(ids) - by_id.keys()
    if missing:
        raise RuntimeError("Missing performance coverage: " + ", ".join(sorted(missing)))
    return [by_id[key] for key in ids]


####################################################################################################
# @fcn        assess
# @brief      Classify a stack sample against the configured headroom thresholds.
# @details    Reject impossible readings before calculating the fraction of stack in use.
#
# @param[in]  used      Observed stack usage in bytes.
# @param[in]  capacity  Available stack size in bytes.
#
# @return     (str) Stack usage category.
####################################################################################################
def assess(used: int, capacity: int) -> str:

    if not 0 < used <= capacity:
        raise ValueError("Invalid stack observation")
    ratio = used / capacity
    return (
        "fail"
        if ratio > 0.75
        else "investigate"
        if ratio >= 0.60
        else "monitor"
        if ratio >= 0.40
        else "healthy"
    )


####################################################################################################
# @fcn        summarize
# @brief      Aggregate stack and timing samples and compare a compatible baseline.
# @details    Keep route stack measurements separate from workload metrics.
#
# @param[in]  log       Captured workload output.
# @param[in]  level     Requested workload level.
# @param[in]  baseline  Previous measurements for comparison.
#
# @return     (dict) Measurements and comparison results.
####################################################################################################
def summarize(log: str, level: str, baseline: Optional[dict] = None) -> dict:

    rows = defaultdict(list)
    stack, storage, completed, errors = {}, {}, [], []
    last = None
    frames = {}
    initialization = []
    for line in log.splitlines():
        match = re.search(r"\b(PLSTACK|PLPERF|PLBYTES|PLBEGIN|PLDONE|PLFRAMES|PLINIT) (.+)", line)
        if not match:
            continue
        fields = match[2].split()
        if match[1] == "PLSTACK":
            op, lane, used, size = fields
            key = op + "." + lane
            used, size = int(used), int(size)
            budget = min(size, 1008 * 1024) if lane == "main" else size
            if key not in stack or used / budget > stack[key]["used"] / stack[key]["budget"]:
                stack[key] = dict(
                    used=used,
                    allocation=size,
                    budget=budget,
                    headroom=budget - used,
                    percent=round(100 * used / budget, 2),
                    status=assess(used, budget),
                )
        elif match[1] == "PLPERF":
            actual, name, size, elapsed, cpu, before, after = fields
            if actual != level:
                errors.append("Unexpected workload " + actual)
            rows[name + "/" + size].append((float(elapsed), float(cpu), int(before), int(after)))
        elif match[1] == "PLINIT":
            initialization.append(float(fields[0]))
        elif match[1] == "PLFRAMES":
            frames = dict(intervals=int(fields[0]), longestMS=round(float(fields[1]), 3))
        elif match[1] == "PLBYTES":
            storage["/".join(fields[:2])] = int(fields[2])
        elif match[1] == "PLDONE":
            completed.append(" ".join(fields))
        else:
            last = " ".join(fields)
    metrics = {}
    for key, values in rows.items():
        wall = sorted(x[0] for x in values)
        if not all(math.isfinite(x) and x >= 0 for row in values for x in row):
            errors.append("Invalid metric " + key)
        metrics[key] = dict(
            samples=len(values),
            medianMS=round(statistics.median(wall), 3),
            maxMS=round(wall[-1], 3),
            cpuMS=round(sum(x[1] for x in values), 3),
            maxObservedRSS=max(max(x[2:]) for x in values),
            rssChange=values[-1][3] - values[0][2],
        )
        if any(min(x[2:]) <= 0 for x in values):
            errors.append("Missing RSS " + key)
    for key, sample in stack.items():
        if sample["status"] == "fail":
            errors.append("Stack budget exceeded: " + key)
    missing = STACK - {k.split(".")[0] for k in stack}
    if missing:
        errors.append("Missing stack samples: " + ", ".join(sorted(missing)))
    maximum, transitions = LEVELS[level]
    for n in SIZES:
        if n > maximum:
            break
        if f"scale {n}" not in completed:
            errors.append(f"Incomplete scale {n}")
        for (
            op
        ) in "generate search sort reminders reschedule encode decode atomicWrite read".split():
            if f"{op}/{n}" not in metrics:
                errors.append(f"Missing {op}/{n}")
    if f"transitions {transitions}" not in completed:
        errors.append("Incomplete Today/Week exercise")
    if not initialization:
        errors.append("Missing initialization timing")
    if not frames.get("intervals"):
        errors.append("Missing display intervals")
    for op in ["todayLayout", "weekLayout"]:
        if metrics.get(op + "/12", {}).get("samples") != transitions // 2:
            errors.append("Incomplete " + op)
    cycles = dict(quick=1, nightly=3, weekly=5, endurance=10, limits=5)[level]
    if metrics.get("relocate/1000", {}).get("samples") != 1:
        errors.append("Incomplete schedule relocation")
    for op in "mutate save reopen backup restore".split():
        expected = 1 if op == "mutate" else cycles
        if sum(v["samples"] for k, v in metrics.items() if k.startswith(op + "/")) != expected:
            errors.append("Incomplete " + op)
    if baseline:
        for table, key in ((metrics, "medianMS"), (stack, "used")):
            previous = baseline["stack" if table is stack else "metrics"]
            for name in table.keys() & previous.keys():
                table[name]["delta"] = round(table[name][key] - previous[name][key], 3)
    return dict(
        level=level,
        initializationMS=initialization,
        frames=frames,
        stack=stack,
        metrics=metrics,
        storageBytes=storage,
        completed=completed,
        lastStarted=last,
        errors=sorted(set(errors)),
    )


####################################################################################################
# @fcn        save
# @brief      Write the performance report and its readable summary.
# @details    Produce performance.json for automation and performance.md for review.
#
# @param[in]  out     Directory for this run's evidence.
# @param[in]  report  Results collected for this run.
#
# @return     (None)
####################################################################################################
def save(out: Path, report: dict) -> None:

    (out / "performance.json").write_text(json.dumps(report, indent=2, sort_keys=True) + "\n")
    lines = [
        "# Plenact performance · " + report["level"],
        "",
        "Result — " + report["status"],
        "",
        *["- " + message for message in report["errors"]],
        "",
        "Compared with — "
        + str(report.get("environment", {}).get("baseline", "No comparable run")),
        "",
        "Last scale started — " + str(report["lastStarted"]),
        "",
        "App initialization (ms) — " + str(report["initializationMS"]),
        "",
        "Display link observations — " + str(report["frames"]),
        "",
        "| Stack checkpoint | Used B | Budget B | Free B | % | Status | Δ B |",
        "|---|---:|---:|---:|---:|---|---:|",
    ]
    for name, row in sorted(report["stack"].items()):
        lines.append(
            f"| {name} | {row['used']} | {row['budget']} | {row['headroom']} | {row['percent']} | {row['status']} | {row.get('delta', '—')} |"
        )
    lines += [
        "",
        "| Operation / size | N | Median ms | Max ms | Total CPU ms | Max sampled RSS MiB | Δ median ms |",
        "|---|---:|---:|---:|---:|---:|---:|",
    ]
    for name, row in sorted(report["metrics"].items()):
        lines.append(
            f"| {name} | {row['samples']} | {row['medianMS']} | {row['maxMS']} | {row['cpuMS']} | {row['maxObservedRSS'] / 1048576:.1f} | {row.get('delta', '—')} |"
        )
    lines += ["", "## Stored bytes", ""] + [
        f"- {k} — {v}" for k, v in report["storageBytes"].items()
    ]
    (out / "performance.md").write_text("\n".join(lines) + "\n")
