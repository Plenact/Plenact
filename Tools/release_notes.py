#!/usr/bin/env python3
# ==================================================================================================
#  Justin Reina | release_notes.py
#  Purpose : Validate tagged changelog coverage and extract curated GitHub Release notes.
#  License : Proprietary unless otherwise specified in the repository
#  Author  : Justin Reina, Firmware/Embedded & Systems Engineering
#  Created : 2026-10-23
#  Last Rev: 2026-12-24
# ==================================================================================================
"""Validate tagged changelog coverage and extract curated GitHub Release notes."""

from __future__ import annotations

# ==================================================================================================
# Imports & Globals
# ==================================================================================================
from typing import Iterable
import argparse
from datetime import date
from pathlib import Path
import re
import subprocess


# ==================================================================================================
# Constants & Types
# ==================================================================================================

ROOT = Path(__file__).resolve().parents[1]
TAG = re.compile(r"v\d+\.\d+(?:\.\d+)?\Z")
HEADING = re.compile(
    r"^## (Unreleased|v\d+\.\d+(?:\.\d+)?)(?: — (\d{4}-\d{2}-\d{2}))?$", re.MULTILINE
)


# ==================================================================================================
# Core Domain
# ==================================================================================================


####################################################################################################
# @fcn        entries
# @brief      Read distinct, dated release sections without including adjacent versions.
# @details    Associate each release heading with its changelog text.
#
# @param[in]  text  Complete changelog in Markdown.
#
# @return     (dict) Release notes indexed by version.
####################################################################################################
def entries(text: str) -> dict:

    for line in text.splitlines():
        if line.startswith("## ") and not HEADING.fullmatch(line):
            raise ValueError(
                f"Invalid changelog section {line!r}. Use ## vMAJOR.MINOR — YYYY-MM-DD or ## Unreleased."
            )
    headings = list(HEADING.finditer(text))
    result = {}
    for index, heading in enumerate(headings):
        tag, stamp = heading.groups()
        if tag in result:
            raise ValueError(f"Duplicate changelog heading: {tag}")
        if tag != "Unreleased":
            if not stamp:
                raise ValueError(f"Missing version date: {tag}")
            date.fromisoformat(stamp)
        end = headings[index + 1].start() if index + 1 < len(headings) else len(text)
        body = text[heading.end() : end].strip()
        if not body or not re.search(r"^- .+", body, re.MULTILINE):
            raise ValueError(f"Missing release details: {tag}")
        result[tag] = (stamp, body)
    return result


####################################################################################################
# @fcn        validate_coverage
# @brief      Require a one-to-one match between version tags and dated notes.
# @details    Compare published versions with the supplied repository tags.
#
# @param[in]  tags      Git tags available in this checkout.
# @param[in]  sections  Changelog entries indexed by version.
#
# @return     (int) Number of versions checked.
####################################################################################################
def validate_coverage(tags: Iterable[str], sections: dict) -> int:

    versions = {tag for tag in tags if TAG.fullmatch(tag)}
    if not versions:
        raise ValueError("No version tags available. Fetch tags with git fetch --tags.")
    missing = versions - sections.keys()
    extra = sections.keys() - versions - {"Unreleased"}
    problems = []
    if missing:
        problems.append(
            "Add dated CHANGELOG.md sections for "
            + ", ".join(sorted(missing))
            + " using '## vMAJOR.MINOR — YYYY-MM-DD' and at least one bullet."
        )
    if extra:
        problems.append(
            "No local tag for "
            + ", ".join(sorted(extra))
            + ". Fetch tags or return untagged notes to Unreleased."
        )
    if problems:
        raise ValueError(" ".join(problems))
    return len(versions)


# ==================================================================================================
# CLI (argparse)
# ==================================================================================================


####################################################################################################
# @fcn        main
# @brief      Check all local release tags, or extract exactly one existing tagged entry.
# @details    Validate tagged changelog coverage and extract curated GitHub Release notes.
#
# @return     (None)
####################################################################################################
def main() -> None:

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--changelog", type=Path, default=ROOT / "CHANGELOG.md")
    parser.add_argument(
        "--check", action="store_true", help="Require notes for every local version tag"
    )
    parser.add_argument("--tag", help="Existing repository tag whose notes should be extracted")
    parser.add_argument("--output", type=Path, help="Write extracted notes to this file")
    args = parser.parse_args()
    if not args.check and not args.tag:
        parser.error("Specify --check, --tag, or both")
    if args.output and not args.tag:
        parser.error("--output requires --tag")
    try:
        sections = entries(args.changelog.read_text(encoding="utf-8"))
        tags = set(
            subprocess.check_output(["git", "tag", "--list"], cwd=ROOT, text=True).splitlines()
        )
        if args.check:
            count = validate_coverage(tags, sections)
            print(f"Validated {count} tagged versions.")
        if args.tag:
            if not TAG.fullmatch(args.tag) or args.tag not in tags:
                raise ValueError(
                    "--tag must name an existing vMAJOR.MINOR or vMAJOR.MINOR.PATCH tag"
                )
            if args.tag not in sections:
                raise ValueError(f"No curated notes for {args.tag}")
            stamp, body = sections[args.tag]
            notes = f"Version date: {stamp} (tagged commit).\n\n{body}\n"
            if args.output:
                args.output.write_text(notes, encoding="utf-8")
            else:
                print(notes, end="")
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        parser.exit(1, f"Release notes error: {error}\n")


# ==================================================================================================
# Entry Point
# ==================================================================================================

if __name__ == "__main__":
    main()
