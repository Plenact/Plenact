#!/usr/bin/env python3
# ==================================================================================================
#  Justin Reina | swift_headers.py
#  Purpose : Check Plenact Swift headers using the selected Xcode toolchain. No simulator required.
#  License : Proprietary unless otherwise specified in the repository
#  Author  : Justin Reina, Firmware/Embedded & Systems Engineering
#  Created : 2026-12-24
#  Last Rev: 2026-12-24
# ==================================================================================================
"""Check Plenact Swift headers using the selected Xcode toolchain. No simulator required."""

from __future__ import annotations

# ==================================================================================================
# Imports & Globals
# ==================================================================================================
from typing import Iterable, Optional
import argparse
from collections import Counter
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile


# ==================================================================================================
# Constants & Types
# ==================================================================================================

ROOT = Path(__file__).resolve().parents[2]
TYPES = {"class", "struct", "enum", "protocol"}
METADATA = ["@author", "@created", "@last"]


# ==================================================================================================
# Core Domain
# ==================================================================================================


####################################################################################################
# @fcn        swift_files
# @brief      List Swift sources visible to Git in the working tree.
# @details    Include untracked work and exclude ignored products and missing files.
#
# @param[in]  root  Base directory for resolving relative files.
#
# @return     (list[str]) Relative paths in sorted order.
####################################################################################################
def swift_files(root: Path) -> list[str]:

    paths = (
        subprocess.check_output(
            [
                "git",
                "ls-files",
                "-z",
                "--cached",
                "--others",
                "--exclude-standard",
                "--",
                "*.swift",
            ],
            cwd=root,
        )
        .decode()
        .split("\0")
    )
    return sorted({p for p in paths if p and (root / p).is_file()})


####################################################################################################
# @fcn        parse
# @brief      Obtain a declaration inventory from the Swift parser.
# @details    Reject empty output or a mismatch between requested paths and parsed results.
#
# @param[in]  root   Base directory for resolving relative files.
# @param[in]  paths  Relative source file names.
#
# @return     (dict) Declaration inventory by source path.
####################################################################################################
def parse(root: Path, paths: Iterable[str]) -> dict:

    compiler = Path(subprocess.check_output(["xcrun", "-f", "swiftc"], text=True).strip())
    host = compiler.parents[1] / "lib/swift/host"
    with tempfile.TemporaryDirectory() as tmp:
        scanner = Path(tmp) / "headers"
        subprocess.run(
            [
                compiler,
                "-I",
                host,
                "-L",
                host,
                "-Xlinker",
                "-rpath",
                "-Xlinker",
                host,
                ROOT / "Tools/SwiftHeaders.swift",
                "-o",
                scanner,
            ],
            check=True,
        )
        data = subprocess.check_output([scanner], input=json.dumps(paths).encode(), cwd=root)
    inventory = json.loads(data)
    if set(inventory) != set(paths) or not paths:
        raise ValueError("Empty or incomplete Swift inventory")
    return inventory


####################################################################################################
# @fcn        groups
# @brief      Keep empty comment lines as group boundaries and join wrapped descriptions.
# @details    A blank comment separates fields while a continuation extends the previous entry.
#
# @param[in]  lines  Individual comment lines.
#
# @return     (list[list[str]])
####################################################################################################
def groups(lines: list[str]) -> list[list[str]]:

    result = [[]]
    for line in lines:
        if not line:
            result.append([])
        elif line.startswith("@") or not result[-1]:
            result[-1].append(" ".join(line.split()))
        else:
            result[-1][-1] += " " + " ".join(line.split())
    return result


####################################################################################################
# @fcn        tags
# @brief      Extract the leading field names from one header group.
# @details    Keep declaration order when extracting the first word from each field.
#
# @param[in]  group  Fields from a single comment section.
#
# @return     (list[str])
####################################################################################################
def tags(group: list[str]) -> list[str]:

    return [entry.split()[0] for entry in group]


####################################################################################################
# @fcn        validate_file
# @brief      Check the Swift file banner and App.swift attribution rules.
# @details    Check the file name, comment spacing and reserved App.swift fields.
#
# @param[in]  path    File or directory being checked.
# @param[in]  source  Complete source text to inspect.
#
# @return     (Optional[str]) First banner error, if any.
####################################################################################################
def validate_file(path: str, source: str) -> Optional[str]:

    lines = source.splitlines()
    if path != "Src/App.swift" and re.search(
        r"^\s*//+\s*@(author|created|last\s+rev)\b", source, re.M
    ):
        return "reserve @author, @created and @last rev for Src/App.swift"
    if not lines or not re.fullmatch(r"// -+", lines[0]):
        return "missing file header"
    body = []
    for line in lines[1:]:
        if re.fullmatch(r"// -+", line):
            break
        if not line.startswith("//") or line.startswith("///"):
            return "missing closing file separator"
        body.append(line[2:].strip())
    else:
        return "missing closing file separator"
    sections = groups(body)
    if tags(sections[0]) != ["@file", "@brief", "@details"]:
        return "expected @file, @brief and @details together"
    if sections[0][0] != "@file " + Path(path).name:
        return "expected @file " + Path(path).name
    if sections[-1] or any(not section for section in sections[:-1]):
        return "use one empty comment line between sections and before the closing separator"
    if any(len(entry.split()) < 2 for section in sections for entry in section):
        return "empty file header field"
    extras = sections[1:-1]
    if path == "Src/App.swift":
        if not extras or tags(extras[0]) != METADATA or not extras[0][-1].startswith("@last rev "):
            return "expected @author, @created and @last rev in App.swift"
        extras = extras[1:]
    for section in extras:
        if tags(section) not in (["@notes"], ["@section"]):
            return "unexpected file section or misplaced App.swift metadata"


####################################################################################################
# @fcn        validate
# @brief      Compare the documented fields with the parsed Swift declaration.
# @details    Compare the parsed fields with the expected structure for this declaration.
#
# @param[in]  row  Parsed Swift declaration and header.
#
# @return     (Optional[str]) First declaration error, if any.
####################################################################################################
def validate(row: dict) -> Optional[str]:

    lines = []
    for line in reversed(row["leading"].rstrip().splitlines()):
        if not line.strip().startswith("///"):
            break
        lines.append(line.strip()[3:].strip())
    if not lines:
        return "missing /// header"
    sections = groups(reversed(lines))
    if len(sections) < 3 or sections[0] or sections[-1] or [] in sections[1:-1]:
        return "expected one empty /// line at each boundary"
    sections = sections[1:-1]
    if row["kind"] in TYPES:
        if (
            len(sections) < 2
            or any(s.startswith("@") for s in sections[0])
            or tags(sections[1]) != ["@section"]
            or not sections[1][0].startswith("@section Purpose ")
        ):
            return "expected a summary and separate @section Purpose with a description"
        sections = sections[2:]
    else:
        first = sections.pop(0)
        if tags(first) != ["@fcn", "@brief", "@details"] or any(" " not in s for s in first):
            return "expected populated @fcn, @brief and @details together"
        if first[0] != "@fcn " + row["name"]:
            return "expected @fcn " + row["name"]
        params = row["parameters"]
        if params:
            if (
                not sections
                or len(sections[0]) != len(params)
                or any(
                    not entry.startswith(expected + " ")
                    for entry, expected in zip(sections[0], params)
                )
            ):
                return "expected one parameter group with descriptions in order: " + ", ".join(
                    params
                )
            sections.pop(0)
        result = "@return (" + " ".join(row["result"].split()) + ")"
        if not sections or len(sections[0]) != 1 or not sections.pop(0)[0].startswith(result + " "):
            return "expected separate " + result + " and a description"
        if row["throwing"]:
            if not sections or not all(s.startswith("@throws ") for s in sections.pop(0)):
                return "expected separate @throws with a description"
        if sections and tags(sections[0]) in (["@pre"], ["@post"], ["@pre", "@post"]):
            if any(" " not in s for s in sections.pop(0)):
                return "empty precondition or postcondition"
    if any(not entry.startswith("@note ") for section in sections for entry in section):
        return "unexpected or misplaced header field, check spacing and obsolete tags"


####################################################################################################
# @fcn        audit
# @brief      Accumulate coverage and diagnostics across files and declarations.
# @details    Report file paths and source locations so each failure can be fixed in place.
#
# @param[in]  root       Base directory for resolving relative files.
# @param[in]  inventory  Declarations indexed by file name.
#
# @return     (dict) Coverage totals and diagnostics.
####################################################################################################
def audit(root: Path, inventory: dict) -> dict:

    totals = Counter()
    errors = []
    for path, rows in sorted(inventory.items()):
        totals["file"] += 1
        source = (root / path).read_text(encoding="utf-8")
        lines = source.splitlines()
        error = validate_file(path, source)
        if error:
            errors.append(f"{path}:1: error: {error}")
        for row in rows:
            totals[row["kind"]] += 1
            error = validate(row)
            if not error and (end := row.get("bodyEnd")) is not None:
                following = end
                while following < len(lines) and not lines[following].strip():
                    following += 1
                if (
                    following < len(lines)
                    and not lines[following].lstrip().startswith(("}", "#endif", "#else"))
                    and lines[end:following] != ["", ""]
                ):
                    error = "expected two blank lines after the definition"
            if error:
                errors.append(f"{path}:{row['line']}: error: {row['name']} — {error}")
    return {"counts": dict(totals), "checked": sum(totals.values()), "errors": errors}


# ==================================================================================================
# CLI (argparse)
# ==================================================================================================


####################################################################################################
# @fcn        main
# @brief      Report Swift documentation coverage and errors.
# @details    Check Plenact Swift headers using the selected Xcode toolchain. No simulator
#             required.
#
# @return     (int) Process exit status.
####################################################################################################
def main() -> int:

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--report", type=Path, help="Write counts and diagnostics as JSON")
    args = parser.parse_args()
    try:
        paths = swift_files(ROOT)
        if "Src/App.swift" not in paths:
            raise ValueError("Missing Src/App.swift")
        report = audit(ROOT, parse(ROOT, paths))
        if args.report:
            args.report.write_text(json.dumps(report, indent=2) + "\n")
    except (OSError, ValueError, subprocess.CalledProcessError) as exc:
        print(f"Swift documentation check could not run: {exc}", file=sys.stderr)
        return 2
    print("Swift headers:", report["counts"])
    for error in report["errors"]:
        print(error)
    print(f"{report['checked']} checked, {len(report['errors'])} issues")
    return int(bool(report["errors"]))


# ==================================================================================================
# Entry Point
# ==================================================================================================

if __name__ == "__main__":
    sys.exit(main())
