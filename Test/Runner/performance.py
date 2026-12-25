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
import dashboard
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
PerformanceEnduranceTests/testWeekHorizontalPaging
PerformanceEnduranceTests/testWeekNeighborsBeforeIdle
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

    if used <= 0 or capacity <= 0:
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
# @fcn        resource_health
# @brief      Compare measured demand with available capacity or explicit review budgets.
# @details    Keep provisional engineering targets separate from physical device readings.
#
# @param[in]  samples   Task footprint observations by operation and phase.
# @param[in]  metrics   Operation timing summaries.
# @param[in]  storage   Encoded fixture sizes.
# @param[in]  free      Free filesystem bytes.
# @param[in]  level     Workload tier.
# @param[in]  errors    Incomplete measurements.
# @param[in]  baseline  Compatible historical result.
#
# @return     (dict) Review thresholds, remaining margins and baseline warnings.
####################################################################################################
def resource_health(samples: dict, metrics: dict, storage: dict, free: int, level: str,
                    errors: list, baseline: Optional[dict] = None) -> dict:

    maximum, transitions = LEVELS[level]
    days = min(maximum, 3650)
    for op in ("strikeEncode", "strikeDecode"):
        if metrics.get(f"{op}/{days}", {}).get("samples") != 1:
            errors.append("Missing Strike Plan workload " + op)
    for key in (f"strikeDays/{days}", f"calendar/{maximum}"):
        if storage.get(key, 0) <= 0:
            errors.append("Missing stored bytes " + key)
    navigation = f"navigation/{transitions}"
    expected = {key: row["samples"] for key, row in metrics.items()}
    expected[navigation] = 1
    expected["weekPaging/7"] = 1
    if len(samples.get("weekInitial/7/mounted", [])) != 1:
        errors.append("Missing initial Week footprint")
    for key, count in expected.items():
        for phase in ("before", "after"):
            if len(samples.get(key + "/" + phase, [])) != count:
                errors.append("Incomplete footprint observations " + key)
    if free <= 0:
        errors.append("Missing free storage sample")
    mib = 1024 ** 2
    checks, warnings = {}, []
    points = [(used, remaining, name) for name, values in samples.items() for used, remaining in values]
    if any(used <= 0 or remaining < -1 for used, remaining, _ in points):
        errors.append("Invalid memory observation")
    valid = [(u, r, k) for u, r, k in points if u > 0]
    if valid:
        used, _, name = max(valid)
        checks["Sampled footprint"] = (used / mib, 512, "MiB", name)
    device = [(u / (u + r), u, r, k) for u, r, k in valid if r >= 0]
    if device:
        _, used, remaining, name = max(device)
        checks["iOS estimate"] = (used / mib, (used + remaining) / mib, "MiB", name)
    before, after = (samples.get(navigation + "/" + phase) for phase in ("before", "after"))
    if before and after:
        checks["Net after UI teardown"] = ((after[-1][0] - before[0][0]) / mib, 64, "MiB", navigation)
    if free > 0 and storage:
        name = max(storage, key=storage.get)
        checks["Largest sample vs free space"] = (storage[name] / mib, free / mib, "MiB", name)
    for label, field, target in (("UI mount", "maxMS", 250), ("UI CPU per mount", "meanCPU", 150)):
        values = [(row[field], key) for key, row in metrics.items()
                  if key in ("todayLayout/12", "weekLayout/12")]
        if values:
            value, name = max(values)
            checks[label] = (value, target, "ms", name)
    rows = {}
    for label, (value, limit, unit, source) in checks.items():
        percent = 100 * value / limit
        status = "over" if percent >= 100 else "watch" if percent >= 80 else "within"
        rows[label] = dict(value=round(value, 3), limit=round(limit, 3), unit=unit,
                           margin=round(limit - value, 3), percent=round(percent, 2),
                           source=source, status=status)
        if status != "within":
            warnings.append(f"{label} {status} at {percent:.1f}% ({source})")
    if baseline:
        for key, row in metrics.items():
            old = baseline.get("metrics", {}).get(key, {})
            for field, floor in (("medianMS", 20), ("meanCPU", 20), ("footprintBytes", 32 * mib)):
                prior = old.get(field)
                if prior and row.get(field, 0) - prior >= max(floor, prior * 0.25):
                    warnings.append(f"{key} {field} increased {100 * (row[field] / prior - 1):.1f}%")
    return dict(checks=rows, warnings=warnings, samples=dict(samples), freeBytes=free)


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
    samples = defaultdict(list)
    free = 0
    stack, storage, completed, errors = {}, {}, [], []
    last = None
    frames = {}
    initialization = []
    paging = []
    mount = []
    for line in log.splitlines():
        match = re.search(r"\b(PLSTACK|PLPERF|PLBYTES|PLBEGIN|PLDONE|PLFRAMES|PLINIT|PLRESOURCE|PLFREE|PLPAGE|PLPAGEMOUNT) (.+)", line)
        if not match:
            continue
        fields = match[2].split()
        if match[1] == "PLPAGE":
            paging.append((int(fields[0]), float(fields[1])))
        elif match[1] == "PLPAGEMOUNT":
            mount.append(float(fields[0]))
        elif match[1] == "PLRESOURCE":
            name, size, phase, used, available = fields
            samples[f"{name}/{size}/{phase}"].append((int(used), int(available)))
        elif match[1] == "PLFREE":
            free = int(fields[0])
        elif match[1] == "PLSTACK":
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
    if ([index for index, _ in paging] != [*range(1, 7), *range(5, -1, -1)] or len(mount) != 1
            or any(not math.isfinite(ms) or ms <= 0 for ms in mount + [gap for _, gap in paging])):
        errors.append("Incomplete Week paging measurements")
    metrics = {}
    for key, values in rows.items():
        wall = sorted(x[0] for x in values)
        if not all(math.isfinite(x) and x >= 0 for row in values for x in row):
            errors.append("Invalid metric " + key)
        metrics[key] = dict(
            samples=len(values),
            firstMS=round(values[0][0], 3),
            medianMS=round(statistics.median(wall), 3),
            maxMS=round(wall[-1], 3),
            meanCPU=round(statistics.mean(x[1] for x in values), 3),
            footprintBytes=max((v[0] for phase in ("before", "after")
                                for v in samples.get(key + "/" + phase, [])), default=0),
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
    resources = resource_health(samples, metrics, storage, free, level, errors, baseline)
    if paging:
        gaps = [ms for _, ms in paging]
        frames["paging"] = dict(mountMS=mount, gapsMS=gaps, worstMS=round(max(gaps), 2),
                                medianMS=round(statistics.median(gaps), 2))
        if max(gaps) > 50:
            resources["warnings"].append(f"Week paging display gap reached {max(gaps):.1f} ms")
    return dict(
        resources=resources,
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
    health = report["resources"]
    overview = [
        "## Resource headroom", "",
        "Review budgets are provisional. Only the iOS estimate uses device memory allowance.",
        "Free space is for the test volume. Negative net growth means memory was released.", "",
        "| Measure | Source | Used | Reference | Remaining | % | Review |",
        "|---|---|---:|---:|---:|---:|---|",
    ]
    for label, row in health["checks"].items():
        overview.append(
            f"| {label} ({row['unit']}) | {row['source']} | {row['value']} | {row['limit']} "
            f"| {row['margin']} | {row['percent']} | {row['status']} |"
        )
    overview += ["", *["- " + warning for warning in health["warnings"]]]
    for key in ("todayLayout/12", "weekLayout/12"):
        row = report["metrics"].get(key)
        if row:
            overview.append(f"- {key} — first {row['firstMS']} ms, median {row['medianMS']} ms, "
                            f"maximum {row['maxMS']} ms over {row['samples']} mounts")
    if "iOS estimate" not in health["checks"]:
        overview.append("- Device memory allowance unavailable. Run on hardware to measure it.")
    overview += ["- CPU time is a work indicator. Battery use and leaks require device profiling.", ""]
    lines = [
        "# Plenact performance · " + report["level"],
        "",
        "[Open the Resource Health dashboard](ResourceHealth.html)",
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
        *overview,
        "App initialization (ms) — " + str(report["initializationMS"]),
        "",
        "Display link observations — " + str({k: v for k, v in report["frames"].items() if k != "paging"}),
        "",
        *([f"Seven-list Week initial layout — {page['mountMS'][0]:.1f} ms"]
          if (page := report["frames"].get("paging")) and page["mountMS"] else []),
        *([f"Week paging · median worst gap {page['medianMS']} ms · longest {page['worstMS']} ms "
           f"across {len(page['gapsMS'])} transitions"]
          if page else []),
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
        "| Operation / size | N | Median ms | Max ms | Total CPU ms | Max sampled RSS MiB | Footprint MiB | Δ median ms |",
        "|---|---:|---:|---:|---:|---:|---:|---:|",
    ]
    for name, row in sorted(report["metrics"].items()):
        lines.append(
            f"| {name} | {row['samples']} | {row['medianMS']} | {row['maxMS']} | {row['cpuMS']} | {row['maxObservedRSS'] / 1048576:.1f} | {row['footprintBytes'] / 1048576:.1f} | {row.get('delta', '—')} |"
        )
    lines += ["", "## Stored bytes", ""] + [
        f"- {k} — {v}" for k, v in report["storageBytes"].items()
    ]
    if report.get("cloudSync"):
        lines += ["", "## Local cloud sync regression", "", report["cloudSync"]]
    (out / "performance.md").write_text("\n".join(lines) + "\n")
    dashboard.render(out, report)
