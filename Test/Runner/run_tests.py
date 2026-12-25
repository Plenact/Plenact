#!/usr/bin/env python3
# ==================================================================================================
#  Justin Reina | run_tests.py
#  Purpose : Local synthetic QA. Never deploys, uploads user data, or uses a personal simulator.
#  License : Proprietary unless otherwise specified in the repository
#  Author  : Justin Reina, Firmware/Embedded & Systems Engineering
#  Created : 2026-12-13
#  Last Rev: 2026-12-24
# ==================================================================================================
"""Local synthetic QA. Never deploys, uploads user data, or uses a personal simulator."""

from __future__ import annotations

# ==================================================================================================
# Imports & Globals
# ==================================================================================================
from typing import Any, Optional
import argparse, datetime as dt, hashlib, html, json, os, platform, re, shutil, signal
import subprocess, sys, time
from pathlib import Path


# ==================================================================================================
# Constants & Types
# ==================================================================================================

ROOT = Path(__file__).resolve().parents[2]
TEST = ROOT / "Test"
sys.path.insert(0, str(TEST / "Runner"))
import performance

PROFILES = (
    "developer_test_support",
    "production_test",
    "defense_testing",
    "edge_case_testing",
    "stability_01_03",
    "stability_04_09",
    "schedule_relocation",
)
# Exact selectors keep a rename or deletion from silently shrinking this check.
STABILITY = (
    # 01 · Deleted Step targets and neighboring identity rules
    "ChecklistMigrationTests/testCrossCollectionStepSurvivesTargetDeletionAndReload",
    "ChecklistMigrationTests/testDeletedStepTargetStaysMissingAfterReopenAndNewChild",
    "ChecklistMigrationTests/testDescriptionCreationAndNoteMoveRespectMissingStepInArchivedCard",
    "ChecklistMigrationTests/testStepMoveRespectsCollectionAndRenumberedTarget",
    "ChecklistMigrationTests/testLinkedStepsUseQualifiedIDsRejectCyclesAndReflectReopening",
    "PlanningTemplateHistoryTests/testWeekCopyRemapsLocalDescriptionAndReservesDeletedTargets",
    # 02 · Routine copies, moves and unsaved edits
    "PlanningTemplateHistoryTests/testRoutineCopyRelinksStepsInEitherOrderAndKeepsCopiesIndependent",
    "PlanningTemplateHistoryTests/testRoutineCopyPreservesOutsideLinksAndRemapsNestedAndRetainedSteps",
    "PlanningTemplateHistoryTests/testRoutineDayCopyEditDuplicateAndMoveLeaveSavedRoutineUnchanged",
    "PlanSettingsTests/testRoutineCopyMoveAndClockPreserveDaysAndDuration",
    # 03 · Focus titles in the portable adapter
    "MigrationContentTests/testPortableRichDescriptionAndTimingSurviveReconstruction",
    "MigrationContentTests/testPortableContentRejectsUnknownFieldsAndMissingFiles",
    "MigrationStudioTests/testFocusTitleSurvivesEditedExportAndClearingRestoresFallback",
    "MigrationStudioTests/testEditedTemplateRichLinkAndScheduleReopen",
)
STABILITY_04_09 = (
    "Fix05ProfileSaveTests/testProfilePhotoAndWeekStartSurviveReloadAndAbandonedDraft",
    "LocalProfileStoreTests/testAvatarPhotoFileRoundTripAndRemoval",
    "PlenactBoardDocumentTests/testMondayWeekStartAcrossYearBoundaryAndStoredReload",
    "Fix06StepResolutionTests/testWeekStepFollowsRenumberedChildThroughCompletionAndReopen",
    "PlenactBoardDocumentTests/testWeekRowOpensNoteWithStepsAfterReturningToBoard",
    "PlenactBoardDocumentTests/testCardHeadingStackFromWeekAndStandaloneList",
    "PlenactBoardDocumentTests/testBoardCardSwipeRoutingUsesTheInitialPhysicalRightQuarter",
    "PlenactBoardDocumentTests/testDayViewDragReordersCardsInLiveList",
    "PlanReminderTests/testScheduleEditsReplaceIdentifiersAndCompletionRemovesDesiredAlerts",
    "PlanReminderTests/testNotificationPayloadKeepsExactOwnerAndUTCTrigger",
    "PlanReminderTests/testMultipleStartRemindersHaveDistinctIdentitiesAndReplaceDefaultLead",
    "MigrationStudioTests/testReminderAndInactiveEditedRoundTrip",
    "MigrationStudioTests/testUnknownReminderMetadataRejected",
    "MigrationContentTests/testPortableReminderShapeAndLegacyOmissions",
    "Fix05ProfileSaveTests/testUnencodableProfileDoesNotStartCalendarChange",
    "Fix05ProfileSaveTests/testRejectedWritesAndWeekChangePreservePriorProfile",
    "Fix06StepResolutionTests/testLegacyAndOverriddenLinksAgreeAndDuplicatesStayUnavailable",
    "Fix06StepResolutionTests/testMovingParentKeepsNestedLegacyChildOwner",
    "ChecklistMigrationTests/testStepMoveRespectsCollectionAndRenumberedTarget",
    "SavedPlacesTests/testOptionalBundledDevelopmentConfigurationAppliesWithoutSaving",
    "Fix08StepIndexTests/testRepeatedStepRendering",
    "Fix09NavigationTests/testIndependentRequestsSurviveAndDismissalCancelsOnlyItsOwnRequest",
    "AppReturnTests/testListSwipeResetRecreatesNativeRowsAndPreservesScrollPosition",
    "AppReturnTests/testSwipeCleanupIsRequestedBeforeOnlyLatestNavigationRuns",
    "AppReturnTests/testFocusDeleteSlidesClosedWithoutDeletingOrRebuildingList",
    "AppReturnTests/testFocusSwipeReleaseCannotActivateCardCompletionOrDateTap",
)
DEFENSE = re.compile(
    r"reject|rollback|recover|corrupt|tamper|invalid|fail|unsafe|preserv|atomic|stale|conflict|isolation|immutable|unchanged|symlink|unauthor",
    re.I,
)
EDGE = re.compile(
    r"empty|missing|nil|unknown|duplicate|ambiguous|boundary|midnight|rollover|timezone|time_zone|leap|fold|spring|precision|fraction|overflow|limit|cancel|interrupt|repeated|legacy|unicode|multiline|paste|long|accessibility|reduceMotion",
    re.I,
)
DEVELOPER = {"Capture", "Profile", "Library", "Scheduling"}
MANUAL = [
    "upgrade_preserves_data",
    "backup_restore_recovery",
    "cold_launch_resume_offline",
    "notifications_alarms_permissions",
    "core_card_note_navigation",
    "accessibility_large_text_voiceover",
    "supported_device_os_matrix",
    "distribution_install_symbols_support",
]


# ==================================================================================================
# Core Domain
# ==================================================================================================


####################################################################################################
# @fcn        dump
# @brief      Write a formatted JSON result to the selected path.
# @details    Store the JSON report in the caller's output directory.
#
# @param[in]  path   File or directory being checked.
# @param[in]  value  Input to inspect or transform.
#
# @return     (None)
####################################################################################################
def dump(path: Path, value: Any) -> None:

    path.write_text(json.dumps(value, indent=2, ensure_ascii=False) + "\n")


####################################################################################################
# @fcn        allocate
# @brief      Reserve a fresh numbered results directory for this run.
# @details    Use exclusive directory creation so concurrent runs cannot reuse a number.
#
# @param[in]  parent  Directory that should contain the result.
#
# @return     (Path) Reserved output directory.
####################################################################################################
def allocate(parent: Path) -> Path:

    for n in range(1, 1000000):
        p = parent / f"out_{n:04d}"
        try:
            p.mkdir()
            return p
        except FileExistsError:
            continue
    raise RuntimeError("Output numbering exhausted")


####################################################################################################
# @fcn        inventory
# @brief      Discover executable Swift tests and their suite membership.
# @details    Scan test sources and reject an empty or inconsistent test selection.
#
# @return     (list[dict]) Discovered tests.
####################################################################################################
def inventory() -> list[dict]:

    result = []
    for path in sorted(TEST.rglob("*.swift")):
        owner = None
        for line in path.read_text().splitlines():
            m = re.match(r"^(?:final\s+)?(?:class|extension)\s+(\w+Tests)\b", line)
            if m:
                owner = m[1]
            m = re.match(r"\s+(?:@MainActor\s+)?func\s+(test\w+)\s*\(", line)
            if m:
                if not owner:
                    raise RuntimeError(f"Unclassified test: {path}:{m[1]}")
                result.append(
                    {
                        "id": f"PlenactTests/{owner}/{m[1]}",
                        "file": str(path.relative_to(ROOT)),
                        "name": m[1],
                    }
                )
    ids = [t["id"] for t in result]
    if not result or len(ids) != len(set(ids)):
        raise RuntimeError("Empty inventory or duplicate XCTest selectors")
    return result


####################################################################################################
# @fcn        select
# @brief      Resolve the requested QA profile against the test inventory.
# @details    Choose tests by profile and delegate performance workloads to the route selector.
#
# @param[in]  profile  Suite selection requested by the caller.
# @param[in]  tests    Discovered test inventory.
#
# @return     (list[dict]) Tests for the requested profile.
####################################################################################################
def select(profile: str, tests: list[dict]) -> list[dict]:

    if profile == "production_test":
        return tests
    if profile == "schedule_relocation":
        prefixes = (
            "PlenactTests/PlanReminderTests/",
            "PlenactTests/PlenactScheduleTests/",
            "PlenactTests/ScheduleRelocationTests/",
        )
        movement = (
            "testTimedDrop",
            "testListMove",
            "testMoveUndo",
            "testBrewMove",
            "testStartDay",
            "testNewCaptureSunday",
            "testExplicitCapture",
            "testExpectedDelivery",
            "testExpectedRequires",
            "testPlanningCardsMove",
            "testUntimedDay",
            "testScheduleDaySelection",
            "testComingSoonResolvesTimeOnly",
            "testCardMovement",
            "testCrossBoardMove",
        )
        return [
            t
            for t in tests
            if t["id"].startswith(prefixes)
            or (
                t["id"].startswith("PlenactTests/PlenactBoardDocumentTests/")
                and t["name"].startswith(movement)
            )
        ]
    if profile in ("stability_01_03", "stability_04_09"):
        selectors = STABILITY if profile == "stability_01_03" else STABILITY_04_09
        by_id = {t["id"]: t for t in tests}
        required = ["PlenactTests/" + selector for selector in selectors]
        missing = set(required) - by_id.keys()
        if missing:
            raise RuntimeError("Missing stability tests: " + ", ".join(sorted(missing)))
        return [by_id[key] for key in required]
    if profile == "developer_test_support":
        smoke = {t["id"] for t in performance.selection(tests, stress=False)}
        return [
            t
            for t in tests
            if t["id"] in smoke
            or t["id"] in {
                "PlenactTests/PlenactBoardDocumentTests/testWorkspaceNoticeMeetsToolbarAndPassesNewButtonTouchesThrough",
                "PlenactTests/AppReturnTests/testTodayCardDisplaySettings",
                "PlenactTests/AppReturnTests/testTodayAccountFitsAtMaximumTextSize",
                "PlenactTests/AppReturnTests/testHostedTodayToolbar",
                "PlenactTests/AppReturnTests/testHostedWeekToolbar",
                "PlenactTests/AppReturnTests/testTodayToolbarShortcut",
                "PlenactTests/AppReturnTests/testWeekToolbarShortcut",
                "PlenactTests/PlenactBoardDocumentTests/testTodayTabRequestScrollsExistingContentToTop",
            }
            or Path(t["file"]).parts[1] in DEVELOPER
            or Path(t["file"]).stem
            in {"PersistenceWriteTests", "StrikePlanTests", "PlanReminderTests", "PlanningTemplateHistoryTests"}
            or t["id"].startswith("PlenactTests/PlanningTemplateHistoryTests/")
        ]
    pattern = DEFENSE if profile == "defense_testing" else EDGE
    return [
        t
        for t in tests
        if pattern.search(t["name"])
        or (
            profile == "defense_testing"
            and Path(t["file"]).stem
            in {"PersistenceWriteTests", "ReviewRecoveryTests", "LocalBackupRestoreTests"}
        )
    ]


####################################################################################################
# @fcn        verify_summary
# @brief      Require a passing result for every selected test.
# @details    Treat skipped, failed and unaccounted tests as incomplete evidence.
#
# @param[in]  summary   Test totals reported by Xcode.
# @param[in]  expected  Number of selected tests.
#
# @return     (dict) Passed, failed and skipped counts.
####################################################################################################
def verify_summary(summary: dict, expected: int) -> dict:

    passed = int(summary.get("passedTests", 0))
    failed = int(summary.get("failedTests", 0))
    skipped = int(summary.get("skippedTests", 0))
    # expected includes explicitly selected methods; missing/unrecognized selectors must not pass silently
    if passed + failed + skipped != expected:
        raise RuntimeError(f"Expected {expected} tests, result reports {passed + failed + skipped}")
    if int(summary.get("expectedFailures", 0)):
        raise RuntimeError("Expected failures require review; not a release pass")
    if failed or skipped:
        raise RuntimeError(
            f"{failed} failed and {skipped} skipped tests; no silent exclusions allowed"
        )
    if summary.get("result") not in ("Passed", "Success"):
        raise RuntimeError("Result summary does not report Passed")
    return {"passed": passed, "failed": failed, "skipped": skipped}


####################################################################################################
# @fcn        evidence_errors
# @brief      Check the manual evidence against this commit and build.
# @details    Verify reviewer, artifact, device details, timestamps and required checks.
#
# @param[in]  evidence  Manual checks supplied for the release.
# @param[in]  commit    Git revision under review.
# @param[in]  build     App build under review.
#
# @return     (list[str]) Reasons to reject the supplied evidence.
####################################################################################################
def evidence_errors(evidence: dict, commit: str, build: str) -> list[str]:

    errors = []
    if evidence.get("commit") != commit:
        errors.append("Manual evidence commit does not match this run")
    if evidence.get("build") != build or not build:
        errors.append("Manual evidence app build/version does not match this run")
    for key in ["reviewedBy", "reviewedAtUTC", "artifactReference", "deviceOSDetails"]:
        if not isinstance(evidence.get(key), str) or not evidence[key].strip():
            errors.append("Missing manual evidence: " + key)
    try:
        stamp = dt.datetime.fromisoformat(evidence.get("reviewedAtUTC", "").replace("Z", "+00:00"))
        if stamp.tzinfo is None or stamp > dt.datetime.now(dt.timezone.utc) + dt.timedelta(
            minutes=5
        ):
            errors.append("Invalid review time")
    except ValueError:
        errors.append("Invalid review time")
    for key in MANUAL:
        check = evidence.get("checks", {}).get(key, {})
        if check.get("status") != "passed" or not check.get("evidence"):
            errors.append("Manual check incomplete: " + key)
    return errors


####################################################################################################
# @class      Run (class)
# @brief      Manage timed subprocesses and their QA evidence.
# @details    Keep step status and output together for the final report.
#
# @section    Purpose
#      Local synthetic QA. Never deploys, uploads user data, or uses a personal simulator.
#
# @return     (Run) Instance of Run.
####################################################################################################
class Run:
    ################################################################################################
    # @fcn        __init__
    # @brief      Initialize the result directory, timeout and step history.
    # @details    Keep a separate step history for each execution.
    #
    # @param[in]  out      Directory for this run's evidence.
    # @param[in]  timeout  Maximum run time in seconds.
    #
    # @return     (None)
    ################################################################################################
    def __init__(self, out: Path, timeout: float) -> None:

        self.out = out
        self.timeout = timeout
        self.steps = []


    ################################################################################################
    # @fcn        command
    # @brief      Run a timed QA step and capture its output and status.
    # @details    Limit each subprocess to its deadline and keep its log with the numbered run.
    #
    # @param[in]  label    Step identifier used for the output log.
    # @param[in]  args     Command and arguments in execution order.
    # @param[in]  cwd      Subprocess working directory.
    # @param[in]  timeout  Maximum run time in seconds.
    #
    # @return     (str) Captured command log.
    ################################################################################################
    def command(
        self, label: str, args: list, cwd: Path = ROOT, timeout: Optional[float] = None
    ) -> str:

        log = self.out / (label + ".log")
        start = time.time()
        step = {
            "name": label,
            "command": list(map(str, args)),
            "log": log.name,
            "startedAtUTC": dt.datetime.now(dt.timezone.utc).isoformat(),
        }
        self.steps.append(step)
        print(label, flush=True)
        env = os.environ.copy()
        env["PYTHONDONTWRITEBYTECODE"] = "1"
        with log.open("w") as f:
            p = subprocess.Popen(
                list(map(str, args)),
                cwd=cwd,
                stdout=f,
                stderr=subprocess.STDOUT,
                env=env,
                start_new_session=True,
            )
            try:
                deadline = start + (timeout or self.timeout)
                while True:
                    remaining = deadline - time.time()
                    if remaining <= 0:
                        raise subprocess.TimeoutExpired(args, timeout or self.timeout)
                    try:
                        code = p.wait(timeout=min(2, remaining))
                        break
                    except subprocess.TimeoutExpired:
                        if label == "native-tests":
                            with log.open("rb") as check:
                                check.seek(max(0, log.stat().st_size - 65536))
                                if b"exceeded execution time allowance" in check.read():
                                    raise TimeoutError(
                                        "Native test exceeded its execution allowance; run stopped without retry"
                                    )
            except BaseException:
                os.killpg(p.pid, signal.SIGTERM)
                try:
                    p.wait(timeout=10)
                except subprocess.TimeoutExpired:
                    os.killpg(p.pid, signal.SIGKILL)
                    p.wait()
                step.update(exitCode=124, durationSeconds=round(time.time() - start, 2))
                raise
        step.update(exitCode=code, durationSeconds=round(time.time() - start, 2))
        if code:
            raise RuntimeError(f"{label} failed ({code}); see {log}")
        return log.read_text()


####################################################################################################
# @fcn        check_cloud
# @brief      Require all eight local synchronization categories on a fresh 10,000-write workload.
# @details    Use the selected model interpreter for production and the standalone launcher for weekly.
#
# @param[in]  run     Recorder for commands and their output.
# @param[in]  python  Optional model validation interpreter.
#
# @return     (str) Relative evidence path after verification.
####################################################################################################
def check_cloud(run: Run, python: Optional[str] = None) -> str:
    folder = run.out / "cloud-sync"
    command = [python, TEST / "CloudSync/run.py"] if python else ["sh", TEST / "run_cloud_sync.sh"]
    run.command("cloud-sync", command + ["--operations", "10000", "--output", folder])
    evidence = json.loads((folder / "report.json").read_text())
    rows = evidence["categories"]
    if (
        [row["number"] for row in rows] != list(range(1, 9))
        or any(row["status"] != "PASS" for row in rows)
        or rows[-1]["details"]["operations"] != 10000
        or not (folder / "report.md").is_file()
    ):
        raise RuntimeError("Incomplete or failed cloud synchronization regression evidence")
    return "cloud-sync/report.md"


####################################################################################################
# @fcn        check_headers
# @brief      Run both documentation scanners and their regression fixtures.
# @details    Fail before starting a simulator when a source header or scanner fixture fails.
#
# @param[in]  run  Recorder for commands and their output.
#
# @return     (None)
####################################################################################################
def check_headers(run: Run) -> None:

    run.command(
        "python-header-tests",
        [
            sys.executable,
            "-m",
            "unittest",
            "discover",
            "-s",
            "Test/Runner",
            "-p",
            "test_python_headers.py",
        ],
    )
    run.command("python-headers", [sys.executable, "Test/Runner/python_headers.py"])
    run.command(
        "header-tests",
        [
            sys.executable,
            "-m",
            "unittest",
            "discover",
            "-s",
            "Test/Runner",
            "-p",
            "test_swift_headers.py",
        ],
    )
    run.command(
        "swift-headers",
        [
            sys.executable,
            "Test/Runner/swift_headers.py",
            "--report",
            run.out / "swift-headers.json",
        ],
    )


####################################################################################################
# @fcn        finish
# @brief      Record completed and omitted steps in the QA summary.
# @details    Write summary.json and report.md even when some steps could not run.
#
# @param[in]  out     Directory for this run's evidence.
# @param[in]  report  Results collected for this run.
# @param[in]  steps   Recorded execution steps.
#
# @return     (None)
####################################################################################################
def finish(out: Path, report: dict, steps: list[dict]) -> None:

    report["steps"] = steps
    expected = ["environment", "runner-self-tests", "native-tests", "native-summary", "coverage"]
    if report["profile"] in ("developer_test_support", "production_test"):
        expected += ["python-header-tests", "python-headers", "header-tests", "swift-headers"]
    if report["profile"] == "production_test":
        expected += [
            "release-notes",
            "tool-dependencies",
            "cloud-sync",
            "model-publication",
            "model-tooling",
            "release-tooling",
            "release-build",
            "static-analysis",
        ]
    report["notRun"] = [x for x in expected if x not in {step["name"] for step in steps}]
    report["finishedAtUTC"] = dt.datetime.now(dt.timezone.utc).isoformat()
    dump(out / "summary.json", report)
    lines = [
        "# Plenact test report",
        "",
        f"Profile: **{report['profile']}**",
        f"Status: **{report['status']}**",
        f"Commit: `{report.get('commit', 'unknown')}`",
        "",
        f"Selected native tests: {report.get('selectedTests', 0)}",
        "",
    ]
    if report.get("cloudSync"):
        lines.append(f"Local cloud sync regression — {report['cloudSync']}")
    if report.get("performance"):
        lines.append("Performance evidence — ResourceHealth.html, performance.md and performance.json")
    for msg in report.get("blockers", []):
        lines.append("- " + msg)
    lines += [
        "",
        "Native results: " + str(report.get("native", "Not established")),
        "Application line coverage: "
        + (
            f"{report['applicationLineCoverage']:.2%}"
            if "applicationLineCoverage" in report
            else "Not established"
        ),
        "",
        "Not run: " + ", ".join(report["notRun"]),
        "",
        "## Steps",
        "",
    ] + [f"- {s['name']}: exit {s.get('exitCode', 'interrupted')}; {s['log']}" for s in steps]
    lines += [
        "",
        "Results describe automated checks only. See the release checklist for physical-device and distribution acceptance.",
        "Logs/results may include synthetic content and local machine paths. Review before sharing.",
    ]
    (out / "report.md").write_text("\n".join(lines) + "\n")
    (out / "report.html").write_text(
        '<!doctype html><meta charset="utf-8"><title>Plenact QA</title><pre>'
        + html.escape("\n".join(lines))
        + "</pre>"
    )
    # Machine-readable failure status for CI consumers; detailed native results remain in xcresult.
    import xml.etree.ElementTree as ET

    root = ET.Element(
        "testsuite",
        name="Plenact " + report["profile"],
        tests="1",
        failures="0" if report["exitCode"] == 0 else "1",
    )
    case = ET.SubElement(root, "testcase", name="automation_gate")
    if report["status"] == "PLAN_ONLY":
        root.set("skipped", "1")
        ET.SubElement(case, "skipped", message="Planning only; no tests executed")
    if report["exitCode"]:
        ET.SubElement(case, "failure", message=report["status"]).text = "\n".join(
            report.get("blockers", [])
        )
    ET.ElementTree(root).write(out / "gate-junit.xml", encoding="utf-8", xml_declaration=True)


# ==================================================================================================
# CLI (argparse)
# ==================================================================================================


####################################################################################################
# @fcn        main
# @brief      Select a QA profile and record its results.
# @details    Local synthetic QA. Never deploys, uploads user data, or uses a personal simulator.
#
# @return     (int) Process exit status.
####################################################################################################
def main() -> int:

    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("profile", choices=PROFILES)
    ap.add_argument(
        "--plan",
        action="store_true",
        help="Write selection and prerequisites only; never counts as a pass",
    )
    cache = Path.home() / "Library/Caches/Plenact/CloudSync/openssl-venv/bin/python"
    ap.add_argument(
        "--python",
        default=str(cache) if cache.is_file() and not os.environ.get("VIRTUAL_ENV") else sys.executable,
        help="Python with Tools/UserDataModel/requirements.txt installed",
    )
    ap.add_argument("--timeout", type=int, default=1800, help="Timeout per command in seconds")
    ap.add_argument("--runtime", help="Installed iOS Simulator runtime identifier")
    ap.add_argument("--device-type", default="com.apple.CoreSimulator.SimDeviceType.iPhone-17")
    ap.add_argument("--release-evidence", type=Path)
    ap.add_argument(
        "--min-line-coverage",
        type=float,
        help="Reviewed fraction 0..1; required for a production release pass",
    )
    args = ap.parse_args()
    out = allocate(TEST)
    print("Results:", out, flush=True)
    run = Run(out, args.timeout)
    report = {
        "profile": args.profile,
        "status": "RUNNING",
        "exitCode": 1,
        "startedAtUTC": dt.datetime.now(dt.timezone.utc).isoformat(),
        "blockers": [],
    }
    device = None
    try:
        tests = inventory()
        chosen = select(args.profile, tests)
        if not chosen:
            raise RuntimeError("Profile selects zero tests")
        dump(out / "inventory.json", tests)
        dump(out / "selected-tests.json", chosen)
        report["selectedTests"] = len(chosen)
        report["commit"] = subprocess.check_output(
            ["git", "rev-parse", "HEAD"], cwd=ROOT, text=True
        ).strip()
        report["workingTree"] = subprocess.check_output(
            ["git", "status", "--porcelain"], cwd=ROOT, text=True
        )
        # Include exact test source hashes so dirty development runs remain traceable.
        dump(
            out / "source-hashes.json",
            {
                str(p.relative_to(ROOT)): hashlib.sha256(p.read_bytes()).hexdigest()
                for base in ["Src", "Test", "Tools", "Server/model1",
                             "Doc/Strategy/Architecture/User-Data-Model/Contracts"]
                for p in (ROOT / base).rglob("*")
                if p.is_file()
                and p.suffix in (".swift", ".py", ".json", ".sh", ".bat", ".php", ".sql", ".png", ".bin", ".html")
                and not any(
                    x.startswith("out_") or x in ("__pycache__", "node_modules", ".resource-history")
                    for x in p.relative_to(ROOT).parts
                )
            },
        )
        dump(
            out / "manual-release-template.json",
            {
                "commit": report["commit"],
                "build": "VERSION (BUILD)",
                "reviewedBy": "",
                "reviewedAtUTC": "",
                "artifactReference": "",
                "deviceOSDetails": "",
                "checks": {key: {"status": "pending", "evidence": ""} for key in MANUAL},
            },
        )
        if args.profile == "production_test":
            report["cloudSync"] = "PLANNED (8 categories, 10000 local writes)"
        if args.plan:
            report.update(status="PLAN_ONLY", exitCode=0)
            return 0
        if platform.system() != "Darwin":
            raise RuntimeError(
                "iOS testing requires macOS + Xcode. Run the matching .sh on the Mac; .bat on Windows supports --plan only."
            )
        if args.min_line_coverage is not None and not 0 < args.min_line_coverage <= 1:
            raise RuntimeError(
                "Coverage floor must be a positive fraction greater than 0 and at most 1"
            )
        report["xcode"] = run.command("environment", ["xcodebuild", "-version"])
        report["os"] = platform.platform()
        run.command(
            "runner-self-tests",
            [
                sys.executable,
                "-m",
                "unittest",
                "discover",
                "-s",
                str(TEST / "Runner"),
                "-p",
                "test_runner.py",
            ],
        )
        if args.profile in ("developer_test_support", "production_test"):
            check_headers(run)
        if args.profile in ("stability_04_09", "production_test"):
            run.command("private-inputs", ["sh", TEST / "BugFixes" / "Fix07PrivateInputs.sh"])
        if args.profile == "production_test":
            run.command("release-notes", [sys.executable, "Tools/release_notes.py", "--check"])
            run.command(
                "tool-dependencies",
                [args.python, "-c", "import ssl, sys; "
                 "ssl.OPENSSL_VERSION.startswith('OpenSSL ') and ssl.OPENSSL_VERSION_INFO >= (1, 1, 1) "
                 "or sys.exit('Use OpenSSL Python per Test/CloudSync/README.md'); "
                 "import jsonschema, openapi_spec_validator, jcs"],
            )
            report["cloudSync"] = "FAILED (see cloud-sync.log)"
            report["cloudSync"] = check_cloud(run, args.python)
            run.command(
                "model-publication", [args.python, "Tools/UserDataModel/publication_gate.py"]
            )
            run.command(
                "model-tooling",
                [
                    args.python,
                    "-m",
                    "unittest",
                    "discover",
                    "-s",
                    "Tools/UserDataModel",
                    "-p",
                    "test_*.py",
                ],
            )
            run.command(
                "release-tooling",
                [
                    args.python,
                    "-m",
                    "unittest",
                    "discover",
                    "-s",
                    "Tools",
                    "-p",
                    "test_release_notes.py",
                ],
            )
        runtimes = json.loads(
            run.command("simulator-runtimes", ["xcrun", "simctl", "list", "runtimes", "--json"])
        )["runtimes"]
        available = [r for r in runtimes if r.get("isAvailable") and ".iOS-" in r["identifier"]]
        runtime = (
            args.runtime
            or max(available, key=lambda r: tuple(int(n) for n in r["version"].split(".")))[
                "identifier"
            ]
        )
        if runtime not in [r["identifier"] for r in available]:
            raise RuntimeError("Requested iOS runtime unavailable")
        device = run.command(
            "create-qa-simulator",
            ["xcrun", "simctl", "create", "Plenact QA " + out.name, args.device_type, runtime],
        ).strip()
        report["simulator"] = {"id": device, "runtime": runtime, "deviceType": args.device_type}
        run.command("boot-qa-simulator", ["xcrun", "simctl", "boot", device])
        run.command("wait-qa-simulator", ["xcrun", "simctl", "bootstatus", device, "-b"])
        base = [
            "xcodebuild",
            "-project",
            "Plenact.xcodeproj",
            "-scheme",
            "Plenact",
            "-destination",
            "platform=iOS Simulator,id=" + device,
            "-derivedDataPath",
            out / "DerivedData",
            "CODE_SIGNING_ALLOWED=NO",
            "PLENACT_DEVELOPMENT_PLACES_INPUT="
            + str(TEST / "BugFixes" / "Fix07Places.example.json"),
        ]
        result = out / "native.xcresult"
        command = base + [
            "test",
            "-enableCodeCoverage",
            "YES",
            "-parallel-testing-enabled",
            "NO",
            "-test-timeouts-enabled",
            "YES",
            "-default-test-execution-time-allowance",
            "120",
            "-maximum-test-execution-time-allowance",
            "120",
            "-resultBundlePath",
            result,
        ]
        if args.profile != "production_test":
            command += ["-only-testing:" + t["id"] for t in chosen]
        # No retries and no skip-testing: a failure remains a failure.
        try:
            run.command("native-tests", command)
        finally:
            if (
                args.profile in ("production_test", "developer_test_support")
                and (out / "native-tests.log").exists()
            ):
                observations = performance.summarize(
                    (out / "native-tests.log").read_text(errors="replace"), "quick"
                )
                observations["status"] = (
                    "FAILED"
                    if observations["errors"] or run.steps[-1].get("exitCode") != 0
                    else "PASSED"
                )
                observations["environment"] = dict(commit=report["commit"], dirty=bool(report["workingTree"]))
                if report.get("cloudSync"):
                    observations["cloudSync"] = report["cloudSync"]
                performance.save(out, observations)
                report["performance"] = "performance.md"
        if report.get("performance") and observations["errors"]:
            raise RuntimeError("; ".join(observations["errors"]))
        summary = json.loads(
            run.command(
                "native-summary",
                [
                    "xcrun",
                    "xcresulttool",
                    "get",
                    "test-results",
                    "summary",
                    "--path",
                    result,
                    "--compact",
                ],
            )
        )
        dump(out / "native-summary.json", summary)
        report["native"] = verify_summary(summary, len(chosen))
        coverage = json.loads(
            run.command("coverage", ["xcrun", "xccov", "view", "--report", "--json", result])
        )
        dump(out / "coverage.json", coverage)
        target = next(
            (t for t in coverage.get("targets", []) if t.get("name") == "Plenact.app"), None
        )
        if not target or target.get("executableLines", 0) <= 0:
            raise RuntimeError("Missing application coverage evidence")
        report["applicationLineCoverage"] = target["lineCoverage"]
        if args.min_line_coverage is not None and target["lineCoverage"] < args.min_line_coverage:
            raise RuntimeError("Application line coverage is below the reviewed floor")
        blockers = []
        if args.profile == "production_test":
            release_app = out / "DerivedData/Build/Products/Release-iphonesimulator/Plenact.app"
            run.command("release-build", base + ["-configuration", "Release", "build"])
            run.command(
                "release-private-inputs",
                ["sh", TEST / "BugFixes" / "Fix07PrivateInputs.sh", release_app],
            )
            run.command("static-analysis", base + ["analyze"])
            import plistlib

            info = plistlib.loads(
                (
                    out
                    / "DerivedData/Build/Products/Release-iphonesimulator/Plenact.app/Info.plist"
                ).read_bytes()
            )
            report["build"] = f"{info['CFBundleShortVersionString']} ({info['CFBundleVersion']})"
            report["endCommit"] = subprocess.check_output(
                ["git", "rev-parse", "HEAD"], cwd=ROOT, text=True
            ).strip()
            report["endWorkingTree"] = subprocess.check_output(
                ["git", "status", "--porcelain"], cwd=ROOT, text=True
            )
            if report["endCommit"] != report["commit"]:
                blockers.append("Source commit changed during the release run")
            if report["endWorkingTree"]:
                blockers.append("Working tree changed or remains dirty at release verification")
            if report["workingTree"]:
                blockers.append("Production release requires a clean committed working tree")
            if args.min_line_coverage is None:
                blockers.append("No reviewed application line-coverage floor supplied")
            if args.release_evidence:
                evidence = json.loads(args.release_evidence.read_text())
                dump(out / "manual-release-evidence.json", evidence)
                blockers += evidence_errors(evidence, report["commit"], report["build"])
            else:
                blockers.append(
                    "Physical-device/distribution release evidence has not been supplied"
                )
        report["blockers"] = blockers
        report.update(
            status="AUTOMATION_PASSED_RELEASE_BLOCKED" if blockers else "PASSED",
            exitCode=3 if blockers else 0,
        )
    except KeyboardInterrupt:
        report.update(status="INTERRUPTED", exitCode=130)
        report["blockers"].append("Operator interrupted this run")
    except Exception as exc:
        import traceback

        (out / "runner-error.log").write_text(traceback.format_exc())
        report.update(status="FAILED", exitCode=1)
        report["blockers"].append(str(exc))
    finally:
        if (out / "native.xcresult").exists() and not (out / "native-summary.json").exists():
            for label, command in [
                (
                    "native-summary-partial",
                    [
                        "xcrun",
                        "xcresulttool",
                        "get",
                        "test-results",
                        "summary",
                        "--path",
                        out / "native.xcresult",
                        "--compact",
                    ],
                ),
                (
                    "coverage-partial",
                    ["xcrun", "xccov", "view", "--report", "--json", out / "native.xcresult"],
                ),
            ]:
                try:
                    dump(
                        out / (label + ".json"), json.loads(run.command(label, command, timeout=60))
                    )
                except Exception:
                    pass  # Preserve the primary failure and diagnostic command log
        if device:
            try:
                run.command(
                    "shutdown-qa-simulator", ["xcrun", "simctl", "shutdown", device], timeout=60
                )
            except Exception as exc:
                report["blockers"].append("QA simulator cleanup: " + str(exc))
                report.update(status="FAILED", exitCode=1)
        finish(out, report, run.steps)
        print(report["status"], out / "report.html", flush=True)
    return report["exitCode"]


# ==================================================================================================
# Entry Point
# ==================================================================================================

if __name__ == "__main__":
    sys.exit(main())
