# ==================================================================================================
#  Justin Reina | test_runner.py
#  Purpose : Exercise QA selection, performance reporting and evidence checks.
#  License : Proprietary unless otherwise specified in the repository
#  Author  : Justin Reina, Firmware/Embedded & Systems Engineering
#  Created : 2026-12-13
#  Last Rev: 2026-12-24
# ==================================================================================================
"""Exercise QA selection, performance reporting and evidence checks."""

from __future__ import annotations

# ==================================================================================================
# Imports & Globals
# ==================================================================================================
import importlib.util, json, tempfile, unittest
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from unittest.mock import patch


# ==================================================================================================
# Constants & Types
# ==================================================================================================

spec = importlib.util.spec_from_file_location("qa_runner", Path(__file__).with_name("run_tests.py"))
qa = importlib.util.module_from_spec(spec)
spec.loader.exec_module(qa)


# ==================================================================================================
# Core Domain
# ==================================================================================================


####################################################################################################
# @class      RunnerTests (TestCase)
# @brief      Check suite selection, execution limits and test evidence.
# @details    Run each case independently through unittest discovery.
#
# @section    Purpose
#      Exercise QA selection, performance reporting and evidence checks.
#
# @return     (RunnerTests) Test case for the selected method.
####################################################################################################
class RunnerTests(unittest.TestCase):
    ################################################################################################
    # @fcn        test_review_priority
    # @brief      Distinguish advisory thresholds from hard failures.
    # @details    Test all five grades and incomplete weekly evidence.
    #
    # @return     (None)
    ################################################################################################
    def test_review_priority(self) -> None:
        grade = qa.performance.dashboard.severity
        report = dict(status="PASSED", level="quick", stack={}, resources=dict(checks={}, warnings=[]))
        for flag, expected in [("healthy", "Healthy"), ("monitor", "Monitor"),
                               ("investigate", "Investigate"), ("fail", "Critical")]:
            report["stack"] = {"main": {"status": flag}}
            self.assertEqual(grade(report, []), expected)
        report["stack"] = {}
        report["resources"]["checks"]["CPU"] = {"status": "over"}
        self.assertEqual(grade(report, []), "Warning")
        self.assertEqual(grade(dict(report, status="FAILED"), []), "Critical")
        self.assertEqual(grade(dict(report, level="weekly"), []), "Critical")
        rows = [dict(status="PASS", details={"operations": 10000}) for _ in range(8)]
        self.assertEqual(grade(dict(report, level="weekly"), rows), "Warning")
        self.assertEqual(grade(dict(report, environment={"native": {"failed": 1}}), []), "Critical")
        self.assertEqual(report["status"], "PASSED")


    ################################################################################################
    # @fcn        test_retained_history
    # @brief      Preserve compatible measurements after numbered output cleanup.
    # @details    Verify deduplication, malformed input handling and folder reuse.
    #
    # @return     (None)
    ################################################################################################
    def test_retained_history(self) -> None:
        import os
        dashboard = qa.performance.dashboard
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            out = root / "out_0001"
            out.mkdir()
            report = qa.performance.summarize("", "quick")
            report.update(status="PASSED", errors=[], environment=dict(xcode="X", host="arm64",
                          runtime="iOS", deviceType="Phone", baseline="/private/debug/report.json"))
            report["metrics"] = {"test": dict(medianMS=21, meanCPU=17, footprintBytes=1234)}
            path = out / "performance.json"
            qa.dump(path, report)
            os.utime(path, (100, 100))
            for _ in range(2):
                dashboard.render(out, report)
            self.assertEqual(len(dashboard.peers(root, 200000000000, [])), 1)
            path.unlink()
            (out / "ResourceHealth.html").unlink()
            out.rmdir()
            skipped = []
            (root / ".resource-history/bad.json").write_text("{")
            peers = dashboard.peers(root, 200000000000, skipped)
            self.assertEqual(skipped, ["bad.json"])
            self.assertEqual(peers[0][1]["metrics"], report["metrics"])
            self.assertNotIn("/private/", peers[0][0].read_text())
            out.mkdir()
            qa.dump(path, report)
            html = dashboard.render(out, report).read_text()
            payload = json.loads(html.split('id="data">')[1].split("</script>")[0])
            self.assertEqual(len(payload["history"]), 1)
            self.assertEqual(len(list((root / ".resource-history").glob("*-out_0001.json"))), 2)


    ################################################################################################
    # @fcn        test_dashboard
    # @brief      Render a resource report and isolate matching history from explicit Git replays.
    # @details    Verify offline rendering with failed evidence, missing logs and untrusted labels.
    #
    # @return     (None)
    ################################################################################################
    def test_dashboard(self) -> None:
        import os
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            out = root / "out_0004"
            out.mkdir()
            perf = qa.performance
            report = perf.summarize("", "weekly")
            report.update(status="FAILED", environment=dict(xcode="X", host="arm64", runtime="iOS",
                          deviceType="Phone", commit="a" * 40, dirty=False, build="</script><bad>"))
            perf.save(out, report)
            html = (out / "ResourceHealth.html").read_text()
            self.assertNotIn("</script><bad>", html)
            self.assertIn('"history": []', html)
            self.assertIn('"cloud": []', html)
            for name, status, level in [("out_0001", "PASSED", "weekly"), ("out_0002", "FAILED", "weekly"),
                                        ("out_0003", "PASSED", "quick")]:
                peer = root / name
                peer.mkdir()
                qa.dump(peer / "performance.json", dict(report, level=level, status=status))
                os.utime(peer / "performance.json", (100, 100))
            with self.assertRaises(ValueError):
                perf.dashboard.render(out, report, root / "out_0003")
            (out / "native-tests.log").write_text("PLRESOURCE weekLayout 12 after 1048576 -1\n")
            perf.dashboard.render(out, report, root / "out_0001")
            html = perf.dashboard.render(out, report).read_text()
            payload = json.loads(html.split('id="data">')[1].split("</script>")[0])
            self.assertEqual([x["run"] for x in payload["history"]], ["out_0001"])
            self.assertEqual(payload["replays"][0]["run"], "Git replay")
            self.assertEqual(payload["memory"], [["weekLayout", 1]])
            self.assertEqual(payload["report"]["status"], "FAILED")


    ################################################################################################
    # @fcn        test_cloud_gate
    # @brief      Require complete local synchronization evidence for both entry points.
    # @details    Reject a failed command, short workload, missing category or failed scenario.
    #
    # @return     (None)
    ################################################################################################
    def test_cloud_gate(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            run = qa.Run(Path(temp), 10)
            folder = run.out / "cloud-sync"
            folder.mkdir()
            (folder / "report.md").write_text("Synthetic")
            rows = [dict(number=n, status="PASS") for n in range(1, 9)]
            rows[-1]["details"] = {"operations": 10000}
            qa.dump(folder / "report.json", dict(categories=rows))
            with patch.object(run, "command") as command:
                self.assertEqual(qa.check_cloud(run), "cloud-sync/report.md")
                self.assertEqual(command.call_args.args[1][0], "sh")
                qa.check_cloud(run, "model-python")
                self.assertEqual(command.call_args.args[1][0], "model-python")
                for invalid in [rows[:-1], [dict(rows[0], status="FAIL")] + rows[1:],
                                rows[:-1] + [dict(rows[-1], details={"operations": 1000})]]:
                    qa.dump(folder / "report.json", dict(categories=invalid))
                    with self.assertRaises(RuntimeError):
                        qa.check_cloud(run)
                command.side_effect = RuntimeError("failed command")
                with self.assertRaisesRegex(RuntimeError, "failed command"):
                    qa.check_cloud(run)


    ################################################################################################
    # @fcn        test_performance_thresholds_and_missing_samples
    # @brief      Verify performance thresholds and missing samples.
    # @details    Check the behavior of perf.summarize and perf.assess against the fixture.
    #
    # @return     (None)
    ################################################################################################
    def test_performance_thresholds_and_missing_samples(self) -> None:

        perf = qa.performance
        self.assertEqual(
            [perf.assess(n, 100) for n in (39, 40, 60, 75, 76)],
            ["healthy", "monitor", "investigate", "investigate", "fail"],
        )
        sample = perf.summarize("PLSTACK week main 900000 8372224\nPLBEGIN scale 1000", "nightly")
        self.assertEqual(sample["stack"]["week.main"]["budget"], 1008 * 1024)
        self.assertEqual(sample["lastStarted"], "scale 1000")
        self.assertIn("Stack budget exceeded: week.main", sample["errors"])
        self.assertIn("Incomplete scale 1000", sample["errors"])
        self.assertTrue(perf.summarize("", "quick")["errors"])


    ################################################################################################
    # @fcn        test_resource_headroom
    # @brief      Verify device allowance, teardown recovery and simulator fallback.
    # @details    Keep missing observations distinct from a zero allowance on hardware.
    #
    # @return     (None)
    ################################################################################################
    def test_resource_headroom(self) -> None:

        log = """PLRESOURCE navigation 2 before 104857600 104857600
PLRESOURCE navigation 2 after 83886080 20971520
PLRESOURCE weekLayout 12 before 104857600 209715200
PLPERF quick weekLayout 12 250 120 110 120
PLRESOURCE weekLayout 12 after 125829120 104857600
PLFREE 1048576000
PLBYTES calendar 100 1048576"""
        report = qa.performance.summarize(log, "quick")
        self.assertEqual(qa.performance.assess(1100000, 1008 * 1024), "fail")
        rows = report["resources"]["checks"]
        self.assertEqual(rows["iOS estimate"]["percent"], 80)
        self.assertEqual(rows["iOS estimate"]["status"], "watch")
        self.assertEqual(rows["Sampled footprint"]["value"], 120)
        self.assertEqual(rows["Net after UI teardown"]["value"], -20)
        self.assertEqual(rows["UI mount"]["status"], "over")
        self.assertEqual(rows["Largest sample vs free space"]["percent"], 0.1)
        zero = qa.performance.summarize(log.replace("80 20971520", "80 0"), "quick")
        self.assertEqual(zero["resources"]["checks"]["iOS estimate"]["margin"], 0)
        simulator = qa.performance.summarize("PLRESOURCE navigation 2 before 104857600 -1", "quick")
        self.assertNotIn("iOS estimate", simulator["resources"]["checks"])
        self.assertIn("Incomplete footprint observations navigation/2", simulator["errors"])
        slower = qa.performance.summarize(log.replace("250 120", "350 170"), "quick", report)
        self.assertTrue(any("medianMS increased" in w for w in slower["resources"]["warnings"]))


    ################################################################################################
    # @fcn        test_week_paging_report
    # @brief      Separate page transition gaps from initial Week layout time.
    # @details    Verify both directions and reject missing or duplicated page evidence.
    #
    # @return     (None)
    ################################################################################################
    def test_week_paging_report(self) -> None:

        pages = [*range(1, 7), *range(5, -1, -1)]
        log = "PLPAGEMOUNT 425\n" + "\n".join(f"PLPAGE {i} 16.7" for i in pages)
        result = qa.performance.summarize(log, "weekly")
        self.assertNotIn("Incomplete Week paging measurements", result["errors"])
        self.assertEqual(result["frames"]["paging"]["worstMS"], 16.7)
        slow = qa.performance.summarize(log.replace("PLPAGE 6 16.7", "PLPAGE 6 90"), "weekly")
        self.assertTrue(any("Week paging" in w for w in slow["resources"]["warnings"]))
        partial = qa.performance.summarize(log.replace("PLPAGE 6 16.7", ""), "weekly")
        self.assertIn("Incomplete Week paging measurements", partial["errors"])


    ################################################################################################
    # @fcn        test_performance_selection_and_delta
    # @brief      Verify performance selection and delta.
    # @details    Expect RuntimeError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_performance_selection_and_delta(self) -> None:

        perf = qa.performance
        inventory = qa.inventory()
        chosen = perf.selection(inventory)
        with self.assertRaisesRegex(RuntimeError, "Missing performance coverage"):
            perf.selection([t for t in inventory if t != chosen[0]])
        baseline = perf.summarize("PLPERF quick search 100 5 4 100 200", "quick")
        current = perf.summarize("PLPERF quick search 100 7 4 100 210", "quick", baseline)
        self.assertEqual(current["metrics"]["search/100"]["delta"], 2)
        self.assertIn(
            "Unexpected workload quick",
            perf.summarize("PLPERF quick search 100 7 4 100 210", "weekly")["errors"],
        )


    ################################################################################################
    # @fcn        test_schedule_suite_includes_each_file_and_requires_stress_evidence
    # @brief      Verify schedule suite includes each file and requires stress evidence.
    # @details    Exercise the case with layout.json.
    #
    # @return     (None)
    ################################################################################################
    def test_schedule_suite_includes_each_file_and_requires_stress_evidence(self) -> None:

        tests = qa.inventory()
        dedicated = [t for t in tests if Path(t["file"]).parts[1] == "Scheduling"]
        expected = json.loads((qa.TEST / "Runner" / "layout.json").read_text())["Scheduling"]
        self.assertEqual({Path(t["file"]).stem for t in dedicated}, set(expected))
        for profile in ("schedule_relocation", "developer_test_support", "production_test"):
            selected = qa.select(profile, tests)
            self.assertTrue(all(t in selected for t in dedicated))
        self.assertIn(
            "ScheduleRelocationTests/testRepeatedScheduleRelocationAcrossWeeksAndLibrary",
            qa.performance.REQUIRED,
        )
        sample = "PLPERF quick relocate 1000 7 4 100 210"
        self.assertNotIn(
            "Incomplete schedule relocation", qa.performance.summarize(sample, "quick")["errors"]
        )
        self.assertIn(
            "Incomplete schedule relocation",
            qa.performance.summarize(sample.replace("1000", "999"), "quick")["errors"],
        )


    ################################################################################################
    # @fcn        test_capture_save_does_not_force_keyboard_layout
    # @brief      Verify capture save does not force keyboard layout.
    # @details    Exercise the case with App/WorkspaceContentActions.swift and
    #             Features/Capture/NewItemComposer.swift.
    #
    # @return     (None)
    ################################################################################################
    def test_capture_save_does_not_force_keyboard_layout(self) -> None:

        # On device, a synchronous responder action nested Today rendering inside Add.
        # Simulator stacks can mask this even when the offending call is present.
        import re

        paths = {
            "App/WorkspaceContentActions.swift": ("addCard", "saveToolbarCapture"),
            "Features/Capture/NewItemComposer.swift": ("requestCreation", "commitCreation"),
        }
        for path, names in paths.items():
            source = (qa.ROOT / "Src" / path).read_text()
            for name in names:
                with self.subTest(method=name):
                    match = re.search(
                        r"^( *)[^\n/]*\bfunc +" + name + r"\s*\(.*?^\1\}",
                        source,
                        re.MULTILINE | re.DOTALL,
                    )
                    self.assertIsNotNone(
                        match, "Review capture guard after moving or renaming " + name
                    )
                    body = re.sub(r"//[^\n]*|/\*.*?\*/", "", match.group(), flags=re.DOTALL)
                    self.assertNotRegex(
                        body,
                        r"\b(?:resignFirstResponder|endEditing)\b",
                        "Leave keyboard dismissal to the composer after saving",
                    )


    ################################################################################################
    # @fcn        test_numbered_outputs_never_overwrite_and_are_race_safe
    # @brief      Verify numbered outputs never overwrite and are race safe.
    # @details    Check the behavior of tempfile.TemporaryDirectory and ThreadPoolExecutor
    #             against the fixture.
    #
    # @return     (None)
    ################################################################################################
    def test_numbered_outputs_never_overwrite_and_are_race_safe(self) -> None:

        with tempfile.TemporaryDirectory() as d:
            p = Path(d)
            (p / "out_0001").mkdir()
            (p / "out_0001/evidence").write_text("retained")
            with ThreadPoolExecutor(max_workers=8) as pool:
                paths = list(pool.map(lambda _: qa.allocate(p), range(12)))
            self.assertEqual(len(set(paths)), 12)
            self.assertEqual((p / "out_0001/evidence").read_text(), "retained")


    ################################################################################################
    # @fcn        test_inventory_and_every_profile_have_unique_real_methods
    # @brief      Verify inventory and every profile have unique real methods.
    # @details    Check the behavior of qa.inventory and qa.select against the fixture.
    #
    # @return     (None)
    ################################################################################################
    def test_inventory_and_every_profile_have_unique_real_methods(self) -> None:

        tests = qa.inventory()
        self.assertGreater(len(tests), 800)
        for profile in qa.PROFILES:
            selected = qa.select(profile, tests)
            self.assertTrue(selected)
            self.assertTrue(set(t["id"] for t in selected) <= set(t["id"] for t in tests))
        self.assertEqual(qa.select("production_test", tests), tests)


    ################################################################################################
    # @fcn        test_stability_includes_inline_actor_and_rejects_missing_tests
    # @brief      Verify stability includes inline actor and rejects missing tests.
    # @details    Expect RuntimeError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_stability_includes_inline_actor_and_rejects_missing_tests(self) -> None:

        inventory = qa.inventory()
        chosen = qa.select("stability_01_03", inventory)
        ids = {t["id"] for t in chosen}
        self.assertEqual(len(ids), 14)
        self.assertTrue(all(Path(t["file"]).parent == Path("Test/BugFixes") for t in chosen))
        developer = {t["id"] for t in qa.select("developer_test_support", inventory)}
        self.assertTrue(
            {key for key in ids if "/PlanningTemplateHistoryTests/" in key} <= developer
        )
        self.assertEqual(len(ids), len(chosen))
        self.assertIn(
            "PlenactTests/PlanningTemplateHistoryTests/testWeekCopyRemapsLocalDescriptionAndReservesDeletedTargets",
            ids,
        )
        for removed in ids:
            with self.assertRaisesRegex(RuntimeError, "Missing stability tests"):
                qa.select("stability_01_03", [t for t in inventory if t["id"] != removed])


    ################################################################################################
    # @fcn        test_stability_04_09_fails_closed
    # @brief      Verify stability 04 09 fails closed.
    # @details    Expect RuntimeError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_stability_04_09_fails_closed(self) -> None:

        tests = qa.inventory()
        selected = qa.select("stability_04_09", tests)
        self.assertEqual(len(selected), 26)
        for removed in selected:
            with self.assertRaisesRegex(RuntimeError, "Missing stability tests"):
                qa.select("stability_04_09", [t for t in tests if t != removed])


    ################################################################################################
    # @fcn        test_zero_missing_failed_and_skipped_results_fail_closed
    # @brief      Verify zero missing failed and skipped results fail closed.
    # @details    Expect RuntimeError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_zero_missing_failed_and_skipped_results_fail_closed(self) -> None:

        for s in [
            {},
            {"result": "Passed", "passedTests": 0},
            {"result": "Passed", "passedTests": 1, "skippedTests": 1},
            {"result": "Failed", "passedTests": 1, "failedTests": 1},
        ]:
            with self.assertRaises(RuntimeError):
                qa.verify_summary(s, 2)
        self.assertEqual(qa.verify_summary({"result": "Passed", "passedTests": 2}, 2)["passed"], 2)


    ################################################################################################
    # @fcn        test_manual_evidence_requires_exact_commit_build_and_every_check
    # @brief      Verify manual evidence requires exact commit build and every check.
    # @details    Check the behavior of qa.evidence_errors against the fixture.
    #
    # @return     (None)
    ################################################################################################
    def test_manual_evidence_requires_exact_commit_build_and_every_check(self) -> None:

        evidence = {
            "commit": "abc",
            "build": "1.8 (10)",
            "reviewedBy": "QA",
            "reviewedAtUTC": "2026-01-01T00:00:00Z",
            "artifactReference": "TestFlight build 10",
            "deviceOSDetails": "Test phone / OS",
            "checks": {
                key: {"status": "passed", "evidence": "Recorded device acceptance"}
                for key in qa.MANUAL
            },
        }
        self.assertEqual(qa.evidence_errors(evidence, "abc", "1.8 (10)"), [])
        self.assertTrue(qa.evidence_errors(evidence, "other", "1.8 (10)"))
        evidence["checks"][qa.MANUAL[0]]["status"] = "pending"
        self.assertTrue(qa.evidence_errors(evidence, "abc", "1.8 (10)"))


    ################################################################################################
    # @fcn        test_failed_commands_preserve_exit_code_and_log
    # @brief      Verify failed commands preserve exit code and log.
    # @details    Expect RuntimeError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_failed_commands_preserve_exit_code_and_log(self) -> None:

        with tempfile.TemporaryDirectory() as d:
            run = qa.Run(Path(d), 10)
            with self.assertRaises(RuntimeError):
                run.command(
                    "failure", [qa.sys.executable, "-c", 'print("diagnostic");raise SystemExit(7)']
                )
            self.assertEqual(run.steps[0]["exitCode"], 7)
            self.assertIn("diagnostic", (Path(d) / "failure.log").read_text())


    ################################################################################################
    # @fcn        test_command_timeout_is_not_a_pass
    # @brief      Verify command timeout is not a pass.
    # @details    Expect subprocess.TimeoutExpired for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_command_timeout_is_not_a_pass(self) -> None:

        import subprocess

        with tempfile.TemporaryDirectory() as d:
            run = qa.Run(Path(d), 0.05)
            with self.assertRaises(subprocess.TimeoutExpired):
                run.command("timeout", [qa.sys.executable, "-c", "import time;time.sleep(10)"])
            self.assertEqual(run.steps[0]["exitCode"], 124)


    ################################################################################################
    # @fcn        test_reports_escape_html_and_produce_machine_failure
    # @brief      Verify reports escape html and produce machine failure.
    # @details    Exercise the case with summary.json.
    #
    # @return     (None)
    ################################################################################################
    def test_reports_escape_html_and_produce_machine_failure(self) -> None:

        with tempfile.TemporaryDirectory() as d:
            p = Path(d)
            qa.finish(
                p,
                {
                    "profile": "defense_testing",
                    "status": "FAILED",
                    "exitCode": 1,
                    "blockers": ["<private>"],
                },
                [],
            )
            self.assertIn("&lt;private&gt;", (p / "report.html").read_text())
            self.assertEqual(json.loads((p / "summary.json").read_text())["exitCode"], 1)
            self.assertIn('failures="1"', (p / "gate-junit.xml").read_text())


    ################################################################################################
    # @fcn        test_plan_reports_are_not_test_passes
    # @brief      Verify plan reports are not test passes.
    # @details    Exercise the case with summary.json.
    #
    # @return     (None)
    ################################################################################################
    def test_plan_reports_are_not_test_passes(self) -> None:

        with tempfile.TemporaryDirectory() as d:
            p = Path(d)
            qa.finish(
                p,
                {
                    "profile": "production_test",
                    "status": "PLAN_ONLY",
                    "exitCode": 0,
                    "blockers": [],
                },
                [],
            )
            self.assertIn("<skipped", (p / "gate-junit.xml").read_text())
            self.assertIn("native-tests", json.loads((p / "summary.json").read_text())["notRun"])
            self.assertIn("release-notes", json.loads((p / "summary.json").read_text())["notRun"])


    ################################################################################################
    # @fcn        test_native_timeout_stops_before_xcode_restart
    # @brief      Verify native timeout stops before xcode restart.
    # @details    Expect TimeoutError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_native_timeout_stops_before_xcode_restart(self) -> None:

        with tempfile.TemporaryDirectory() as d:
            run = qa.Run(Path(d), 15)
            with self.assertRaises(TimeoutError):
                run.command(
                    "native-tests",
                    [
                        qa.sys.executable,
                        "-u",
                        "-c",
                        'import time; print("exceeded execution time allowance"); time.sleep(10)',
                    ],
                )
            self.assertEqual(run.steps[0]["exitCode"], 124)


# ==================================================================================================
# Entry Point
# ==================================================================================================

if __name__ == "__main__":
    unittest.main()
