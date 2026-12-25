#!/usr/bin/env python3
# ==================================================================================================
#  Justin Reina | run.py
#  Purpose : Run the performance suite in a new simulator, then delete only that device.
#  License : Proprietary unless otherwise specified in the repository
#  Author  : Justin Reina, Firmware/Embedded & Systems Engineering
#  Created : 2026-12-22
#  Last Rev: 2026-12-24
# ==================================================================================================
"""Run the performance suite in a new simulator, then delete only that device."""

from __future__ import annotations

# ==================================================================================================
# Imports & Globals
# ==================================================================================================
import argparse, json, platform, plistlib, shutil, sys, time
from pathlib import Path


# ==================================================================================================
# Constants & Types
# ==================================================================================================

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "Runner"))
import run_tests as qa
import performance as perf


# ==================================================================================================
# Core Domain
# ==================================================================================================


####################################################################################################
# @fcn        configure
# @brief      Prepare a simulator test configuration for the requested workload.
# @details    Write a dedicated test run file so changes remain local to the simulator run.
#
# @param[in]  products  Build products containing the simulator test configuration.
# @param[in]  level     Requested workload level.
#
# @return     (Path) Generated test configuration path.
####################################################################################################
def configure(products: Path, level: str) -> Path:

    files = list(products.glob("Plenact*.xctestrun"))
    if len(files) != 1:
        raise RuntimeError("Expected exactly one Plenact test manifest")
    path = files[0]
    data = plistlib.loads(path.read_bytes())
    targets = [t for c in data.get("TestConfigurations", []) for t in c["TestTargets"]]
    if not targets:
        targets = [data["PlenactTests"]]
    for target in targets:
        target.setdefault("EnvironmentVariables", {})["PLENACT_PERF_LEVEL"] = level
    path.write_bytes(plistlib.dumps(data))
    return path


# ==================================================================================================
# CLI (argparse)
# ==================================================================================================


####################################################################################################
# @fcn        main
# @brief      Execute the selected simulator performance workload.
# @details    Run the performance suite in a new simulator, then delete only that device.
#
# @return     (int) Process exit status.
####################################################################################################
def main() -> int:

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("level", choices=perf.LEVELS, nargs="?", default="quick")
    parser.add_argument("--plan", action="store_true")
    parser.add_argument("--baseline", type=Path)
    parser.add_argument("--device-log", type=Path, help="Review a physical XCTest console capture offline")
    parser.add_argument(
        "--device-type", default="com.apple.CoreSimulator.SimDeviceType.iPhone-15-Pro-Max"
    )
    parser.add_argument("--runtime")
    args = parser.parse_args()
    if args.device_log:
        report = perf.summarize(args.device_log.read_text(errors="replace"), args.level)
        if "iOS estimate" not in report["resources"]["checks"]:
            parser.error("No physical device memory allowance found in capture")
        out = qa.allocate(qa.TEST)
        report["status"] = "OBSERVATIONS ONLY"
        perf.save(out, report)
        print(out / 'ResourceHealth.html')
        print(out / "performance.md", *report["resources"]["warnings"], *report["errors"], sep="\n")
        return int(bool(report["errors"]))
    selected = perf.selection(qa.inventory())
    if args.plan:
        if args.level == "weekly":
            print("Local cloud sync regression (8 categories, 10000 writes)")
        print(args.level, perf.LEVELS[args.level], *[t["id"] for t in selected], sep="\n")
        return 0
    out = qa.allocate(qa.TEST)
    print(out, flush=True)
    run = qa.Run(out, 3600)
    device = None
    errors = []
    metadata = {}
    previous = None
    derived = out / "DerivedData"
    cloud = None
    try:
        if args.level == "weekly":
            try:
                cloud = qa.check_cloud(run)
            except Exception as exc:
                cloud = "FAILED (see cloud-sync.log)"
                errors.append(f"Cloud sync regression failed — {exc}")
        if shutil.disk_usage(out).free < 8 * 1024**3:
            raise RuntimeError("Less than 8 GiB available for build and disposable simulator")
        metadata["xcode"] = run.command("xcode", ["xcodebuild", "-version"]).strip()
        metadata["host"] = platform.machine()
        qa.dump(out / "selected-tests.json", selected)
        metadata["commit"] = run.command("commit", ["git", "rev-parse", "HEAD"]).strip()
        metadata["dirty"] = bool(run.command("changes", ["git", "status", "--porcelain"]).strip())
        run.command(
            "runner-tests",
            [
                sys.executable,
                "-m",
                "unittest",
                "discover",
                "-s",
                "Test/Runner",
                "-p",
                "test_runner.py",
            ],
        )
        qa.check_headers(run)
        runtimes = json.loads(
            run.command("runtimes", ["xcrun", "simctl", "list", "runtimes", "--json"])
        )["runtimes"]
        available = [r for r in runtimes if r["isAvailable"] and ".iOS-" in r["identifier"]]
        runtime = (
            args.runtime
            or max(available, key=lambda r: tuple(map(int, r["version"].split("."))))["identifier"]
        )
        metadata.update(runtime=runtime, deviceType=args.device_type)
        candidates = ([(args.baseline, json.loads(args.baseline.read_text()))] if args.baseline
                      else perf.dashboard.peers(qa.TEST, time.time_ns(), []))
        for path, baseline in candidates:
            if (
                baseline.get("status") != "PASSED" or baseline.get("severity") == "Critical"
                or baseline.get("level") != args.level
                or any(
                    metadata[k] != baseline.get("environment", {}).get(k)
                    for k in ("xcode", "host", "runtime", "deviceType")
                )
            ):
                if args.baseline:
                    raise RuntimeError(
                        "Choose a passing baseline with matching workload and environment"
                    )
                continue
            previous = baseline
            metadata["baseline"] = str(path)
            metadata["baselineRun"] = baseline.get("run", path.parent.name)
            break
        device = run.command(
            "create",
            [
                "xcrun",
                "simctl",
                "create",
                "Plenact Performance " + out.name,
                args.device_type,
                runtime,
            ],
        ).strip()
        run.command("boot", ["xcrun", "simctl", "boot", device])
        run.command("ready", ["xcrun", "simctl", "bootstatus", device, "-b"])
        destination = ["-destination", "platform=iOS Simulator,id=" + device]
        run.command(
            "build",
            [
                "xcodebuild",
                "build-for-testing",
                "-project",
                "Plenact.xcodeproj",
                "-scheme",
                "Plenact",
                *destination,
                "-derivedDataPath",
                derived,
                "CODE_SIGNING_ALLOWED=YES",
                "CODE_SIGN_IDENTITY=-",
                "PLENACT_DEVELOPMENT_PLACES_INPUT="
                + str(qa.TEST / "BugFixes/Fix07Places.example.json"),
            ],
        )
        products = derived / "Build/Products"
        manifest = configure(products, args.level)
        info = plistlib.loads(
            (products / "Debug-iphonesimulator/Plenact.app/Info.plist").read_bytes()
        )
        metadata["build"] = (
            info["CFBundleShortVersionString"] + " (" + info["CFBundleVersion"] + ")"
        )
        result = out / "native.xcresult"
        timeout = "120" if args.level == "quick" else "1500"
        run.command(
            "native-tests",
            [
                "xcodebuild",
                "test-without-building",
                "-xctestrun",
                manifest,
                *destination,
                "-resultBundlePath",
                result,
                "-parallel-testing-enabled",
                "NO",
                "-test-timeouts-enabled",
                "YES",
                "-default-test-execution-time-allowance",
                timeout,
                "-maximum-test-execution-time-allowance",
                timeout,
                *["-only-testing:" + t["id"] for t in selected],
            ],
        )
        summary = json.loads(
            run.command(
                "summary",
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
        metadata["native"] = qa.verify_summary(summary, len(selected))
    except (Exception, KeyboardInterrupt) as exc:
        errors.append(str(exc) or "Interrupted")
    finally:
        if device:
            try:
                run.command("delete", ["xcrun", "simctl", "delete", device], timeout=90)
            except Exception as exc:
                errors.append(str(exc))
        log = out / "native-tests.log"
        report = perf.summarize(
            log.read_text(errors="replace") if log.exists() else "", args.level, previous
        )
        if cloud:
            report["cloudSync"] = cloud
        report["errors"].extend(errors)
        report.update(environment=metadata, status="FAILED" if report["errors"] else "PASSED")
        perf.save(out, report)
        print(out / 'ResourceHealth.html')
        for warning in report["resources"]["warnings"]:
            print("RESOURCE REVIEW", warning)
        qa.dump(out / "steps.json", run.steps)
        print(report["status"], out / "performance.md", *report["errors"], sep="\n")
        if derived.exists():
            shutil.rmtree(derived)
    return int(report["status"] != "PASSED")


# ==================================================================================================
# Entry Point
# ==================================================================================================

if __name__ == "__main__":
    sys.exit(main())
