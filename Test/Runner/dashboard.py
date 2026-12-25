# ==================================================================================================
#  Plenact | dashboard.py
#  Purpose : Build an offline reliability dashboard from local synthetic test evidence.
#  License : Proprietary unless otherwise specified in the repository
#  Author  : Plenact
#  Created : 2026-12-24
#  Last Rev: 2026-12-24
# ==================================================================================================
"""Rebuild ResourceHealth.html beside a saved performance.json without running the simulator."""

# ==================================================================================================
# Imports & Globals
# ==================================================================================================
import argparse
from datetime import datetime, timezone
import json
import math
from pathlib import Path
import re
import shutil
import tempfile
from typing import Optional

ENVIRONMENT = ("xcode", "runtime", "host", "deviceType")


####################################################################################################
# @fcn        summary
# @brief      Extract comparable values from one workload.
# @details    Preserve revision and dirty state and omit absent measurements from comparisons.
#
# @param[in]  path    Saved performance report path.
# @param[in]  report  Parsed workload.
#
# @return     (dict) Trend data for this run.
####################################################################################################
def summary(path: Path, report: dict) -> dict:
    env = report.get("environment", {})
    data = {}
    for label, row in report["resources"]["checks"].items():
        data[label + " · " + row["unit"]] = row["value"]
    for name, row in report["metrics"].items():
        if name in ("todayLayout/12", "weekLayout/12"):
            data[name.split("Layout")[0].title() + " first · ms"] = row["firstMS"]
        data[name + " median · ms"] = row["medianMS"]
    for name, row in report["stack"].items():
        data[name + " stack · %"] = row["percent"]
    if report.get("database", {}).get("sqlite_write_p95_ms") is not None:
        data["SQLite write p95 · ms"] = report["database"]["sqlite_write_p95_ms"]
    longest = report.get("longestMS", report.get("frames", {}).get("longestMS"))
    if longest is not None:
        data["Navigation longest · ms"] = longest
    if not all(math.isfinite(v) for v in data.values()):
        raise ValueError("Nonfinite measurement")
    return dict(run=report.get("run", path.parent.name), build=env.get("build"), commit=(env.get("commit") or "")[:8],
                dirty=env.get("dirty"), date=datetime.fromtimestamp(report.get("capturedNS", path.stat().st_mtime_ns) / 1e9, timezone.utc)
                .strftime("%Y-%m-%d %H:%M UTC"), values=data)


####################################################################################################
# @fcn        severity
# @brief      Grade the evidence independently of the test verdict.
# @details    Flag missing required results and distinguish budget pressure from failure.
#
# @param[in]  report  Current performance results.
# @param[in]  cloud   Verified local synchronization categories.
#
# @return     (str)
####################################################################################################
def severity(report: dict, cloud: list) -> str:
    required = report.get("cloudSync") or (report["level"] == "weekly" and report["status"] != "OBSERVATIONS ONLY")
    if (report["status"] == "FAILED" or report.get("errors")
            or (report.get("environment", {}).get("native") or {}).get("failed")
            or any(row["status"] != "PASS" for row in cloud)
            or (required and (len(cloud) != 8 or (cloud[-1].get("details") or {}).get("operations") != 10000))):
        return "Critical"
    flags = {row["status"] for row in [*report["resources"]["checks"].values(), *report["stack"].values()]}
    if "fail" in flags:
        return "Critical"
    if "over" in flags or any(w.startswith("Week paging display gap") for w in report["resources"]["warnings"]):
        return "Warning"
    if ("investigate" in flags or (report.get("frames", {}).get("longestMS") or 0) > 250
            or any("increased" in w for w in report["resources"]["warnings"])):
        return "Investigate"
    if flags.intersection({"watch", "monitor"}) or report["resources"]["warnings"] or report["status"] != "PASSED":
        return "Monitor"
    return "Healthy"


####################################################################################################
# @fcn        retain
# @brief      Save compact local measurements for future comparisons.
# @details    Replace the same capture atomically and exclude raw logs and user paths.
#
# @param[in]  path    Numbered performance report.
# @param[in]  report  Measured workload.
# @param[in]  cloud   Local synchronization results.
# @param[in]  grade   Review priority.
#
# @return     (None)
####################################################################################################
def retain(path: Path, report: dict, cloud: list, grade: str) -> None:
    if not re.fullmatch(r"out_\d+", path.parent.name):
        return
    folder = path.parent.parent / ".resource-history"
    folder.mkdir(exist_ok=True)
    stamp = path.stat().st_mtime_ns
    target = folder / f"{stamp}-{path.parent.name}.json"
    env = report.get("environment", {})
    compact = dict(capturedNS=stamp, run=path.parent.name, severity=grade,
                   status=report["status"], level=report["level"],
                   environment={k: env.get(k) for k in (*ENVIRONMENT, "build", "commit", "dirty")},
                   native={k: v for k, v in (env.get("native") or {}).items()
                           if k in ("passed", "failed", "skipped") and isinstance(v, int)},
                   resources={"checks": report["resources"]["checks"]}, stack=report["stack"],
                   longestMS=report.get("frames", {}).get("longestMS"),
                   metrics={name: {k: row[k] for k in ("firstMS", "medianMS", "meanCPU", "footprintBytes")
                                   if k in row} for name, row in report["metrics"].items()},
                   cloud=[{k: row[k] for k in ("category", "status", "seconds")} for row in cloud],
                   database={k: v for k, v in ((cloud[-1].get("details") or {}) if cloud else {}).items()
                             if k in ("operations", "sqlite_write_p95_ms", "sqlite_bytes") and isinstance(v, (float, int))})
    raw = json.dumps(compact, allow_nan=False, separators=(",", ":"))
    with tempfile.NamedTemporaryFile(dir=folder, delete=False, mode="w") as stream:
        stream.write(raw)
    Path(stream.name).replace(target)


####################################################################################################
# @fcn        peers
# @brief      Discover previous passing measurements.
# @details    Prefer retained measurements when a numbered report still exists.
#
# @param[in]  folder   Test output root.
# @param[in]  before   Exclusive capture time in nanoseconds.
# @param[in]  skipped  Unreadable file names.
#
# @return     (list)
####################################################################################################
def peers(folder: Path, before: int, skipped: list) -> list:
    matches = {}
    for peer in [*folder.glob("out_*/performance.json"), *folder.glob(".resource-history/*.json")]:
        try:
            item = json.loads(peer.read_text())
            stamp = item.get("capturedNS", peer.stat().st_mtime_ns)
            if stamp >= before or item["status"] != "PASSED":
                continue
            key = (stamp, item.get("run", peer.parent.name))
            if not isinstance(key[1], str) or not isinstance(item.get("environment"), dict):
                raise ValueError("Invalid capture")
            if item.get("severity") == "Critical":
                matches.pop(key, None)
                continue
            for row in item["stack"].values():
                if not math.isfinite(row["used"]):
                    raise ValueError("Invalid stack measurement")
            for row in item["metrics"].values():
                if any(not math.isfinite(row[k]) for k in ("meanCPU", "footprintBytes") if k in row):
                    raise ValueError("Invalid baseline measurement")
            summary(peer, item)
            matches[key] = (peer, item)
        except (OSError, TypeError, KeyError, AttributeError, ValueError, OverflowError):
            skipped.append(peer.name)
    return [matches[key] for key in sorted(matches, reverse=True)]


####################################################################################################
# @fcn        render
# @brief      Package local test evidence into one portable HTML file.
# @details    Include only earlier passing peers on the same workload, runtime, device and toolchain.
#
# @param[in]  out     Directory containing the current performance report.
# @param[in]  report  Current resource measurements.
# @param[in]  replay  Optional clean historical run to retain as a separate comparison.
#
# @return     (Path) Generated dashboard.
####################################################################################################
def render(out: Path, report: dict, replay: Optional[Path] = None) -> Path:
    path = out / "performance.json"
    env = report.get("environment", {})
    history, skipped, memory = [], [], []
    current = summary(path, report)
    if all(env.get(k) for k in ENVIRONMENT):
        for peer, other in reversed(peers(out.parent, path.stat().st_mtime_ns, skipped)):
            if (other.get("level") == report["level"]
                    and all(other.get("environment", {}).get(k) == env[k] for k in ENVIRONMENT)):
                history.append(summary(peer, other))
    replays = []
    archive = out / "replays"
    candidates = list(archive.glob("*.json"))
    if replay:
        candidates.append(replay / "performance.json")
    for candidate in candidates:
        old = json.loads(candidate.read_text())
        source = old.get("environment", {})
        revision = source.get("commit", "")
        if (old.get("level") != report["level"] or old.get("status") != "PASSED"
                or source.get("dirty") is not False or not re.fullmatch("[a-f0-9]{40}", revision)
                or not all(env.get(k) and env[k] == source.get(k) for k in ENVIRONMENT)):
            raise ValueError("Replay requires a clean passing revision and matching workload and environment")
        item = summary(candidate, old)
        destination = archive / (revision + ".json")
        if candidate.parent != archive:
            archive.mkdir(exist_ok=True)
            if destination.exists() and destination.read_bytes() != candidate.read_bytes():
                raise ValueError("This revision already has a different replay in this report")
            if not destination.exists():
                shutil.copy2(candidate, destination)
        item.update(run="Git replay", replay=True)
        if item not in replays:
            replays.append(item)
    log = out / "native-tests.log"
    if log.exists():
        with log.open(errors="replace") as stream:
            for line in stream:
                match = re.search(r"\bPLRESOURCE (todayLayout|weekLayout) 12 after (\d+) ", line)
                if match:
                    memory.append([match[1], round(int(match[2]) / 1048576, 2)])
    cloud = []
    try:
        rows = json.loads((out / "cloud-sync/report.json").read_text())["categories"]
        if ([r["number"] for r in rows] == list(range(1, 9))
                and all(r["status"] in ("PASS", "FAIL") and isinstance(r["category"], str)
                        and isinstance(r.get("details") or {}, dict) for r in rows)):
            cloud = [{key: row.get(key) for key in ("category", "status", "seconds", "details")} for row in rows]
    except (OSError, KeyError, TypeError, ValueError):
        pass
    grade = severity(report, cloud)
    if cloud:
        current = summary(path, dict(report, database=cloud[-1].get("details") or {}))
    retain(path, report, cloud, grade)
    payload = dict(severity=grade, report={k: report.get(k) for k in ("level", "status", "metrics", "stack", "frames",
                   "storageBytes", "errors", "cloudSync", "initializationMS")}, current=current,
                   device=env.get("deviceType"), runtime=env.get("runtime"), native=env.get("native"),
                   baseline=env.get("baselineRun", Path(env.get("baseline", "")).parent.name), history=history, replays=replays, skipped=skipped,
                   memory=memory, cloud=cloud)
    payload["report"]["resources"] = {k: report["resources"][k] for k in ("checks", "warnings")}
    template = Path(__file__).with_name("ResourceHealth.template.html").read_text(encoding="utf-8")
    result = out / "ResourceHealth.html"
    encoded = json.dumps(payload, allow_nan=False).replace("<", "\\u003c")
    result.write_text(template.replace("__DATA__", encoded), encoding="utf-8")
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--replay", type=Path, help="Clean worktree output folder for a Git comparison")
    args = parser.parse_args()
    folder = args.directory.resolve()
    print(render(folder, json.loads((folder / "performance.json").read_text()), args.replay))
