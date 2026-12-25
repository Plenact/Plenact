# ==================================================================================================
#  Plenact | run.py
#  Purpose : Run local cloud synchronization regressions with synthetic workspaces.
#  License : Proprietary unless otherwise specified in the repository
#  Author  : Plenact
#  Created : 2026-12-24
#  Last Rev: 2026-12-24
# ==================================================================================================
"""Run local cloud synchronization regressions with synthetic workspaces."""

from __future__ import annotations

# ==================================================================================================
# Imports & Globals
# ==================================================================================================
import argparse
from concurrent.futures import ThreadPoolExecutor
from contextlib import closing
from copy import deepcopy
from datetime import date, datetime, timedelta, timezone
from zoneinfo import ZoneInfo
import hashlib
import json
from pathlib import Path
import random
import sqlite3
import subprocess
import sys
import tempfile
import threading
from time import perf_counter
import uuid

APP = Path(__file__).resolve().parents[2]
TOOLS = APP / "Tools/UserDataModel"
SERVER = APP / "Server/model1"
sys.path.insert(0, str(TOOLS))
from workspace_12 import ROOT, validate, load_json

FIXTURES = ROOT / "Fixtures"
SAMPLE = FIXTURES / "complete-workspace.json"


####################################################################################################
# @fcn        check
# @brief      Fail a regression even under optimized Python.
# @details    Include a diagnostic without workspace content.
#
# @param[in]  condition  Invariant to enforce.
# @param[in]  reason     Stable failure code.
#
# @return     (None)
####################################################################################################
def check(condition: bool, reason: str) -> None:
    if not condition:
        raise AssertionError(reason)


####################################################################################################
# @fcn        execute
# @brief      Run one local probe.
# @details    Bound execution and reject PHP warnings as well as failed processes.
#
# @param[in]  command  Command.
# @param[in]  cwd      Cwd.
#
# @return     (None)
####################################################################################################
def execute(command: list, cwd: Path = APP) -> None:
    result = subprocess.run(command, cwd=cwd, capture_output=True, text=True, timeout=180)
    output = result.stdout + result.stderr
    if result.returncode or (command[0] == "php" and ("Deprecated:" in output or "Warning:" in output
                                                       or "PASS" not in output and "passed" not in output)):
        raise RuntimeError(output[-1500:] or "No successful probe result")


####################################################################################################
# @fcn        php
# @brief      Run the server test directly.
# @details    Pass the current Python environment to the graph validator.
#
# @param[in]  name  Resource name.
#
# @return     (None)
####################################################################################################
def php(name: str) -> None:
    execute(["php", "-d", "error_reporting=-1", str(SERVER / "tests" / (name + "_test.php")), sys.executable])


####################################################################################################
# @fcn        encode
# @brief      Serialize a synthetic snapshot deterministically.
# @details    Preserve Unicode and reject nonfinite numbers.
#
# @param[in]  value  Complete composite workspace.
#
# @return     (str)
####################################################################################################
def encode(value: dict) -> str:
    return json.dumps(value, sort_keys=True, allow_nan=False, ensure_ascii=False, separators=(",", ":"))


####################################################################################################
# @fcn        fidelity
# @brief      Check the version pin and documents.
# @details    Compare a reopened SQLite snapshot with every fixture field.
#
# @param[in]  folder   Folder.
# @param[in]  options  Options.
#
# @return     (dict)
####################################################################################################
def fidelity(folder: Path, options: argparse.Namespace) -> dict:
    execute([sys.executable, "-B", str(SERVER / "verify_contract.py")])
    execute([sys.executable, "-B", "-m", "unittest", "test_workspace_12"], TOOLS)
    php("data_reads")
    php("auth_primitives")
    sample = load_json(SAMPLE)
    validate(sample)
    path = folder / "snapshot.db"
    with closing(sqlite3.connect(path)) as db:
        db.execute("CREATE TABLE snapshots(id TEXT PRIMARY KEY, body TEXT NOT NULL)")
        db.execute("INSERT INTO snapshots VALUES (?,?)", (sample["workspace_id"], encode(sample)))
        db.commit()
    with closing(sqlite3.connect(path)) as db:
        restored = json.loads(db.execute("SELECT body FROM snapshots WHERE id=?", (sample["workspace_id"],)).fetchone()[0])
    validate(restored)
    check(encode(restored) == encode(sample), "Reopened snapshot differs")
    return {"groups": len(restored["extensions"]), "storage": "1.2 JSON snapshot, 1.0 PHP reads"}


####################################################################################################
# @fcn        transactions
# @brief      Exercise the private service transaction implementation.
# @details    Abort at four write phases and retry.
#
# @param[in]  folder   Folder.
# @param[in]  options  Options.
#
# @return     (dict)
####################################################################################################
def transactions(folder: Path, options: argparse.Namespace) -> dict:
    php("validation_process")
    php("workspace_transactions")
    php("workspace12")
    php("preview12")
    php("limiter_retry")
    return {"injected_failures": 5, "engine": "PHP 1.0 records and private 1.2 snapshots with SQLite translation"}


####################################################################################################
# @fcn        concurrent
# @brief      Race two independent connections.
# @details    Preserve the winner and require explicit revision-based reconciliation.
#
# @param[in]  folder   Folder.
# @param[in]  options  Options.
#
# @return     (dict)
####################################################################################################
def concurrent(folder: Path, options: argparse.Namespace) -> dict:
    path = folder / "race.db"
    barrier = threading.Barrier(2, timeout=10)
    with closing(sqlite3.connect(path)) as db:
        db.execute("CREATE TABLE card(rev INTEGER, title TEXT, note TEXT)")
        db.execute("INSERT INTO card VALUES (1, 'Walk','')")
        db.commit()

        ############################################################################################
        # @fcn        edit
        # @brief      Read before either writer starts.
        # @details    Use a conditional write for the observed revision.
        #
        # @param[in]  device  Device.
        #
        # @return     (tuple)
        ############################################################################################
        def edit(device: str) -> tuple:
            with closing(sqlite3.connect(path, timeout=10)) as writer:
                base = writer.execute("SELECT rev FROM card").fetchone()[0]
                barrier.wait()
                changed = writer.execute("UPDATE card SET title=?,rev=rev+1 WHERE rev=?", (device, base)).rowcount
                writer.commit()
                return device, changed


        with ThreadPoolExecutor(max_workers=2) as pool:
            outcomes = dict(pool.map(edit, ["phone", "desktop"]))
        check(sorted(outcomes.values()) == [0, 1], "Expected exactly one concurrent winner")
        winner = next(device for device, changed in outcomes.items() if changed)
        check(db.execute("SELECT rev,title FROM card").fetchone() == (2, winner), "Lost winning edit")
        db.execute("UPDATE card SET note='reviewed',rev=rev+1 WHERE rev=2")
        db.commit()
        check(db.execute("SELECT * FROM card").fetchone() == (3, winner, "reviewed"), "Reconciliation lost data")
    return {"writers": 2, "conflicts": 1, "engine": "SQLite simulation"}


####################################################################################################
# @fcn        deliver
# @brief      Apply a queued test operation atomically.
# @details    Replay identical bytes and preserve conflicts for review.
#
# @param[in]  db         Db.
# @param[in]  operation  Operation.
#
# @return     (str)
####################################################################################################
def deliver(db: sqlite3.Connection, operation: tuple) -> str:
    key, epoch, base, title = operation
    with db:
        current = db.execute("SELECT epoch,revision,deleted FROM state").fetchone()
        if epoch != current[0]:
            return "resnapshot"
        prior = db.execute("SELECT base,title FROM receipts WHERE id=?", (key,)).fetchone()
        if prior:
            return "replay" if prior == (base, title) else "mismatch"
        if current[1] != base or current[2]:
            return "conflict"
        db.execute("UPDATE state SET title=?,deleted=?,revision=revision+1", (title, title is None))
        db.execute("INSERT INTO receipts VALUES (?,?,?)", (key, base, title))
    return "committed"


####################################################################################################
# @fcn        seed
# @brief      Initialize a disposable synchronization simulation.
# @details    Give each snapshot a recovery epoch.
#
# @param[in]  db  Db.
#
# @return     (None)
####################################################################################################
def seed(db: sqlite3.Connection) -> None:
    db.executescript("""
        CREATE TABLE state(epoch INTEGER,revision INTEGER,title TEXT,deleted INTEGER);
        INSERT INTO state VALUES (1,1,'Walk',0);
        CREATE TABLE receipts(id TEXT PRIMARY KEY,base INTEGER,title TEXT);
    """)


####################################################################################################
# @fcn        offline
# @brief      Exercise disconnected edits and lost acknowledgements.
# @details    Restart the queue and keep stale edits recoverable.
#
# @param[in]  folder   Folder.
# @param[in]  options  Options.
#
# @return     (dict)
####################################################################################################
def offline(folder: Path, options: argparse.Namespace) -> dict:
    php("sync_reads")
    queue = folder / "outbox.db"
    with closing(sqlite3.connect(queue)) as client:
        client.execute("CREATE TABLE pending(id TEXT PRIMARY KEY,epoch INTEGER,base INTEGER,title TEXT)")
        client.executemany("INSERT INTO pending VALUES (?,?,?,?)", [
            ("a", 1, 1, "Morning walk"), ("b", 1, 2, "Evening walk"), ("c", 1, 3, "Walk after work")])
        client.commit()
    with closing(sqlite3.connect(folder / "remote.db")) as db:
        seed(db)
        with closing(sqlite3.connect(queue)) as client:
            first, second, third = client.execute("SELECT * FROM pending ORDER BY id")
            check(deliver(db, second) == "conflict", "Out of order write")
            check(deliver(db, first) == "committed", "Initial upload failed")
        with closing(sqlite3.connect(queue)) as client:
            for operation, expected in zip(client.execute("SELECT * FROM pending ORDER BY id").fetchall(),
                                           ["replay", "committed"]):
                check(deliver(db, operation) == expected, "Incorrect retry result")
                client.execute("DELETE FROM pending WHERE id=?", (operation[0],))
            client.commit()
            check(deliver(db, ("a", 1, 1, "changed")) == "mismatch", "Changed retry accepted")
            check(deliver(db, ("d", 1, 3, None)) == "committed", "Delete failed")
            check(deliver(db, third) == "conflict", "Deleted item resurrected")
            check(client.execute("SELECT * FROM pending").fetchall() == [third], "Pending conflict lost")
            check(db.execute("SELECT revision,deleted FROM state").fetchone() == (4, 1), "Unexpected remote state")
    return {"preserved_conflicts": 1, "engine": "SQLite outbox simulation and PHP 1.0 snapshot reads"}


####################################################################################################
# @fcn        swift
# @brief      Run the existing portable Swift codec.
# @details    Require lossless decoding after re-encoding.
#
# @param[in]  folder  Folder.
# @param[in]  sample  Synthetic test workspace.
#
# @return     (dict)
####################################################################################################
def swift(folder: Path, sample: dict) -> dict:
    folder.mkdir()
    output = folder / "result"
    output.mkdir()
    (folder / SAMPLE.name).write_text(encode(sample), encoding="utf-8")
    (folder / "manifest.json").write_bytes((FIXTURES / "manifest.json").read_bytes())
    execute(["swift", str(TOOLS / "Swift/ContractCodecProbe.swift"), str(folder), str(output)])
    result = load_json(output / SAMPLE.name)
    validate(result)
    check(result == sample, "Swift codec changed the workspace")
    return result


####################################################################################################
# @fcn        exchange
# @brief      Exercise a two-way JSON handoff.
# @details    Accept a real WinRT response only when explicitly supplied.
#
# @param[in]  folder   Folder.
# @param[in]  options  Options.
#
# @return     (dict)
####################################################################################################
def exchange(folder: Path, options: argparse.Namespace) -> dict:
    sample = load_json(SAMPLE)
    sample["extensions"]["cards"][0]["today_focus_title"] = "Walk • café"
    outbound = swift(folder / "outbound", sample)
    (options.output / "to-windows.json").write_text(encode(outbound), encoding="utf-8")
    expected = deepcopy(sample)
    expected["extensions"]["cards"][0]["outcome_note"] = "Reviewed on Windows"
    if options.windows_result:
        response = load_json(options.windows_result)
        mode = "supplied Windows response"
    else:
        response = json.loads(encode(outbound))
        response["extensions"]["cards"][0]["outcome_note"] = "Reviewed on Windows"
        mode = "simulated desktop edit"
    validate(response)
    with closing(sqlite3.connect(folder / "handoff.db")) as db:
        db.execute("CREATE TABLE snapshots(revision INTEGER PRIMARY KEY,body TEXT)")
        db.executemany("INSERT INTO snapshots VALUES (?,?)", [(1, encode(outbound)), (2, encode(response))])
        db.commit()
    with closing(sqlite3.connect(folder / "handoff.db")) as db:
        response = json.loads(db.execute("SELECT body FROM snapshots ORDER BY revision DESC LIMIT 1").fetchone()[0])
    check(swift(folder / "inbound", response) == expected, "Unexpected change during desktop edit")
    return {"codec": "Swift JSON", "desktop": mode, "native_app_sync": "untested"}


####################################################################################################
# @fcn        media
# @brief      Check binary upload and retrieval.
# @details    Exercise chunk retries, ranges, corruption and exact bytes.
#
# @param[in]  folder   Folder.
# @param[in]  options  Options.
#
# @return     (dict)
####################################################################################################
def media(folder: Path, options: argparse.Namespace) -> dict:
    php("asset_chunks")
    php("blob_files")
    originals = (ROOT.parent / "1.0/Fixtures/AssetBytes")
    with closing(sqlite3.connect(folder / "assets.db")) as db:
        db.execute("CREATE TABLE assets(name TEXT PRIMARY KEY, data BLOB)")
        files = [originals / "sample.png", originals / "opaque-original.bin"]
        for path in files:
            db.execute("INSERT INTO assets VALUES (?,?)", (path.name, path.read_bytes()))
        db.commit()
    with closing(sqlite3.connect(folder / "assets.db")) as db:
        for path in files:
            data = db.execute("SELECT data FROM assets WHERE name=?", (path.name,)).fetchone()[0]
            check(data == path.read_bytes(), "Changed media bytes")
    return {"files": len(files), "engine": "PHP chunks and private files, SQLite binary fixtures"}


####################################################################################################
# @fcn        restore_verified
# @brief      Verify backup bytes before restoring.
# @details    Keep a corrupted snapshot out of the destination.
#
# @param[in]  path    Source file.
# @param[in]  digest  Digest.
# @param[in]  target  Target.
#
# @return     (None)
####################################################################################################
def restore_verified(path: Path, digest: bytes, target: sqlite3.Connection) -> None:
    if hashlib.sha256(path.read_bytes()).digest() != digest:
        raise ValueError("Backup changed")
    with closing(sqlite3.connect(path)) as source:
        source.backup(target)


####################################################################################################
# @fcn        recovery
# @brief      Restore an older snapshot under a new epoch.
# @details    Refuse stale requests and reconcile retained offline work.
#
# @param[in]  folder   Folder.
# @param[in]  options  Options.
#
# @return     (dict)
####################################################################################################
def recovery(folder: Path, options: argparse.Namespace) -> dict:
    php("deletion_journal")
    php("lifecycle_policy")
    backup = folder / "backup.db"
    pending = ("edit", 1, 2, "Reconciled walk")
    with closing(sqlite3.connect(folder / "original.db")) as db:
        seed(db)
        check(deliver(db, ("save", 1, 1, "Saved")) == "committed", "Backup setup failed")
        with closing(sqlite3.connect(backup)) as target:
            db.backup(target)
        check(deliver(db, pending) == "committed", "Post-backup write failed")
    reference = hashlib.sha256(backup.read_bytes()).digest()
    damaged = folder / "truncated.db"
    damaged.write_bytes(backup.read_bytes()[:-1])
    with closing(sqlite3.connect(folder / "restored.db")) as restored:
        try:
            restore_verified(damaged, reference, restored)
        except ValueError:
            check(restored.execute("SELECT count(*) FROM sqlite_master").fetchone() == (0,), "Partial restore")
        else:
            raise AssertionError("Accepted truncated backup")
        restore_verified(backup, reference, restored)
        check(restored.execute("PRAGMA integrity_check").fetchone() == ("ok",), "Bad restored database")
        check(restored.execute("SELECT title FROM state").fetchone() == ("Saved",), "Wrong restore point")
        restored.execute("UPDATE state SET epoch=2")
        restored.commit()
        check(deliver(restored, pending) == "resnapshot", "Accepted stale epoch")
        check(deliver(restored, ("new", 2, 2, pending[3])) == "committed", "Recovery edit lost")
        check(restored.execute("SELECT * FROM state").fetchone() == (2, 3, pending[3], 0), "Incorrect recovery")
    return {"engine": "SQLite backup, simulated epoch change, PHP lifecycle and local deletion journal"}


####################################################################################################
# @fcn        populate_year
# @brief      Distribute objectives across a synthetic year.
# @details    Keep local notification times through both daylight changes.
#
# @param[in]  sample      Synthetic test workspace.
# @param[in]  objectives  Objectives.
# @param[in]  rng         Rng.
#
# @return     (None)
####################################################################################################
def populate_year(sample: dict, objectives: list, rng: random.Random) -> None:
    groups = sample["extensions"]
    start = date.fromisoformat(groups["strike_plans"][0]["day"])
    zone = ZoneInfo("America/Chicago")
    moment = groups["inspirations"]["moments"][0]
    series = groups["cards"][0]["reminder"]["recurrence"]
    groups["strike_plans"] = []
    groups["reminder_history"] = []
    for offset in range(365):
        day = start + timedelta(days=offset)
        items = objectives[offset::365]
        if items:
            groups["strike_plans"].append(dict(day=day.isoformat(), objectives=items))
        if offset and rng.randrange(4) == 0:
            groups["inspirations"]["moments"].append(dict(
                moment, id=str(uuid.UUID(int=rng.getrandbits(128), version=4)), day=day.isoformat(),
                reflection="Reflection " + str(offset)))
        for minutes in series["times"]:
            local = datetime(day.year, day.month, day.day, minutes // 60, minutes % 60, tzinfo=zone)
            anchor = local.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.000Z")
            action = rng.choice(["opened", "acknowledged", "dismissed", "checked"])
            groups["reminder_history"].append(dict(series_id=series["response_id"], anchor_utc=anchor,
                                                    responses=[dict(time_utc=anchor, action=action, follow_up=False)]))


####################################################################################################
# @fcn        stress
# @brief      Exercise seeded edits against an independent dictionary.
# @details    Check every stored revision and measure local latency.
#
# @param[in]  folder   Folder.
# @param[in]  options  Options.
#
# @return     (dict)
####################################################################################################
def stress(folder: Path, options: argparse.Namespace) -> dict:
    rng = random.Random(options.seed)
    times = []
    expected = {}
    keys = []
    path = folder / "stress.db"
    sample = load_json(SAMPLE)
    prototype = sample["extensions"]["strike_plans"][0]["objectives"][0]
    with closing(sqlite3.connect(path)) as db:
        db.execute("CREATE TABLE objectives(id TEXT PRIMARY KEY, revision INTEGER, body TEXT)")
        for i in range(options.operations):
            if not expected or rng.randrange(3) == 0:
                key = str(uuid.UUID(int=rng.getrandbits(128), version=4))
                revision, item = 0, dict(prototype, id=key, title="Walk " + str(i))
            else:
                key = rng.choice(keys)
                revision, item = expected[key]
            item = dict(item, importance=rng.randint(1, 3), note="Revision " + str(revision + 1),
                        outcome=rng.choice(["open", "completed", "missed", "skipped", "canceled"]))
            started = perf_counter()
            with db:
                if revision:
                    changed = db.execute("UPDATE objectives SET revision=revision+1,body=? WHERE id=? AND revision=?",
                                         (encode(item), key, revision)).rowcount
                    check(changed == 1, "Lost randomized update")
                else:
                    db.execute("INSERT INTO objectives VALUES (?,1,?)", (key, encode(item)))
                    keys.append(key)
            times.append((perf_counter() - started) * 1000)
            expected[key] = (revision + 1, item)
    with closing(sqlite3.connect(path)) as db:
        stored = {k: (rev, json.loads(body)) for k, rev, body in db.execute("SELECT * FROM objectives")}
    check(stored == expected, "Randomized workload diverged")
    populate_year(sample, [stored[k][1] for k in keys], rng)
    validate(sample)
    with closing(sqlite3.connect(path)) as db:
        db.execute("CREATE TABLE annual_snapshot(body TEXT NOT NULL)")
        db.execute("INSERT INTO annual_snapshot VALUES (?)", (encode(sample),))
        db.commit()
    with closing(sqlite3.connect(path)) as db:
        actual = json.loads(db.execute("SELECT body FROM annual_snapshot").fetchone()[0])
    check(actual == sample, "Annual workspace data lost")
    history = actual["extensions"]["reminder_history"]
    check(len(history) == 730, "Missing daily reminders")
    for i, entry in enumerate(history):
        local = datetime.fromisoformat(entry["anchor_utc"].replace("Z", "+00:00")).astimezone(ZoneInfo("America/Chicago"))
        check(local.hour == (7, 18)[i % 2] and local.minute == 0, "Local hour shifted")
    p95 = sorted(times)[(95 * len(times) - 1) // 100]
    if options.max_p95_ms is not None:
        check(p95 <= options.max_p95_ms, "Local p95 budget exceeded at %.3f ms" % p95)
    return {"days": 365, "reminders": len(history), "operations": len(times), "objectives": len(expected), "seed": options.seed,
            "sqlite_write_p95_ms": round(p95, 4), "sqlite_bytes": path.stat().st_size}


####################################################################################################
# @fcn        main
# @brief      Run all eight categories locally.
# @details    Keep independent results and return failure when any check fails.
#
# @return     (int)
####################################################################################################
def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--operations", type=int, default=1000)
    parser.add_argument("--seed", type=int, default=2401)
    parser.add_argument("--max-p95-ms", type=float)
    parser.add_argument("--windows-result", type=Path)
    parser.add_argument("--output", type=Path)
    options = parser.parse_args()
    if not 1 <= options.operations <= 100000:
        parser.error("Use 1 to 100000 operations")
    if options.max_p95_ms is not None and not 0 < options.max_p95_ms < float("inf"):
        parser.error("Provide a positive finite latency budget")
    if options.output:
        options.output.mkdir(parents=True, exist_ok=False)
    else:
        options.output = Path(tempfile.mkdtemp(prefix="out_cloud_", dir=APP / "Test"))
    rows = []
    print("Local regression only. Cloud and native application sync unverified.", flush=True)
    print(options.output, flush=True)
    for number, (name, scenario) in enumerate([
        ("Data fidelity", fidelity), ("Transaction integrity", transactions),
        ("Concurrent editing", concurrent), ("Offline recovery", offline),
        ("Cross-platform compatibility", exchange), ("Media integrity", media),
        ("Backup and disaster recovery", recovery), ("Performance and stress", stress),
    ], 1):
        started = perf_counter()
        row = dict(category=name, number=number)
        try:
            with tempfile.TemporaryDirectory() as folder:
                row.update(details=scenario(Path(folder), options), status="PASS")
        except Exception as error:
            row.update(status="FAIL", error=type(error).__name__ + " " + str(error)[:1600])
        row["seconds"] = round(perf_counter() - started, 3)
        rows.append(row)
        print(number, name, row["status"], row.get("error", ""), flush=True)
    report = dict(timestamp=datetime.now(timezone.utc).isoformat(), scope="local synthetic tests",
                  cloud="not run", native_sync="not run", categories=rows)
    (options.output / "report.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    lines = ["# Cloud synchronization regression", "", report["timestamp"], "",
             "Local synthetic checks only. Cloud and native app synchronization remain unverified.", "",
             "| Category | Result | Seconds | Evidence |", "| --- | --- | ---: | --- |"]
    for row in rows:
        evidence = ", ".join(f"{k.replace('_', ' ')} = {v}" for k, v in row.get("details", {}).items())
        lines.append(f"| {row['number']}. {row['category']} | {row['status']} | {row['seconds']} | "
                     f"{evidence or 'See report.json'} |")
    (options.output / "report.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
    return int(any(row["status"] != "PASS" for row in rows))


if __name__ == "__main__":
    sys.exit(main())
