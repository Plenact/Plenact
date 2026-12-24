# ==================================================================================================
#  Justin Reina | test_swift_headers.py
#  Purpose : Regression fixtures for the Swift source documentation check.
#  License : Proprietary unless otherwise specified in the repository
#  Author  : Justin Reina, Firmware/Embedded & Systems Engineering
#  Created : 2026-12-24
#  Last Rev: 2026-12-24
# ==================================================================================================
"""Regression fixtures for the Swift source documentation check."""

from __future__ import annotations

# ==================================================================================================
# Imports & Globals
# ==================================================================================================
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

import swift_headers as headers


# ==================================================================================================
# Constants & Types
# ==================================================================================================

FILE = """// --------
// @file Example.swift
// @brief Verify header detection
// @details Test syntax without loading the app
//
// --------
"""
EXAMPLE = (
    FILE
    + """
///
/// Tracks an example value
///
/// @section Purpose
///     Exercise the header checker
///
struct Example {
    let data = { 42 }()
    ///
    /// @fcn Example.apply(_:edit:)
    /// @brief Apply the edit
    /// @details Forward the value to a throwing callback
    ///
    /// @param[in,out] value  Number to change
    /// @param[in] edit  Callback that edits its argument
    ///
    /// @return (Int) Final value
    ///
    /// @throws Error reported by the callback
    ///
    @discardableResult
    func apply(_ value: inout Int, edit: (inout Int) throws -> Void) throws -> Int {
        try edit(&value)
        return value
    }
}
"""
)


# ==================================================================================================
# Core Domain
# ==================================================================================================


####################################################################################################
# @class      SwiftHeaderTests (TestCase)
# @brief      Check Swift documentation against parsed declarations.
# @details    Run each case independently through unittest discovery.
#
# @section    Purpose
#      Regression fixtures for the Swift source documentation check.
#
# @return     (SwiftHeaderTests) Test case for the selected method.
####################################################################################################
class SwiftHeaderTests(unittest.TestCase):
    ################################################################################################
    # @fcn        test_file_identity_and_reserved_metadata
    # @brief      Verify file identity and reserved metadata.
    # @details    Exercise the case with Example.swift and Renamed.swift.
    #
    # @return     (None)
    ################################################################################################
    def test_file_identity_and_reserved_metadata(self) -> None:

        self.assertIsNone(headers.validate_file("Example.swift", FILE))
        self.assertTrue(headers.validate_file("Renamed.swift", FILE))
        self.assertTrue(headers.validate_file("Example.swift", FILE + "// @author Someone"))
        self.assertTrue(headers.validate_file("Src/App.swift", FILE.replace("Example", "App")))


    ################################################################################################
    # @fcn        test_inventory_includes_new_files_and_skips_ignored_output
    # @brief      Verify inventory includes new files and skips ignored output.
    # @details    Exercise the case with Tracked.swift and out_1/Generated.swift.
    #
    # @return     (None)
    ################################################################################################
    def test_inventory_includes_new_files_and_skips_ignored_output(self) -> None:

        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            subprocess.run(["git", "init", "-q"], cwd=root, check=True)
            (root / ".gitignore").write_text("out_*/\n")
            (root / "out_1").mkdir()
            (root / "out_1/Generated.swift").touch()
            (root / "Tracked.swift").touch()
            subprocess.run(["git", "add", "Tracked.swift"], cwd=root, check=True)
            (root / "New Item.swift").touch()
            self.assertEqual(headers.swift_files(root), ["New Item.swift", "Tracked.swift"])


    ################################################################################################
    # @fcn        test_swift_syntax_and_failure_diagnostics
    # @brief      Verify Swift syntax and failure diagnostics.
    # @details    Exercise the case with Example.swift and Nested.swift.
    #
    # @return     (None)
    ################################################################################################
    @unittest.skipUnless(sys.platform == "darwin", "Requires the Xcode Swift parser")
    def test_swift_syntax_and_failure_diagnostics(self) -> None:

        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            path = root / "Example.swift"
            path.write_text(EXAMPLE)
            other = root / "Nested.swift"
            other.write_text(
                FILE.replace("Example", "Nested")
                + """
extension Example {
    var observed = 0 { didSet {} }
    var result: Int { 1 }
    func outer() { func inner() {} }
    #if NEVER
    class Nested { init() {} }
    #endif
}
enum Choice {}
protocol Service {}
"""
            )
            spacing = root / "Spacing.swift"
            sample = EXAMPLE.replace("Example", "Spacing").replace("struct Spacing", "class Spacing")
            sample = sample.replace("    }\n}", "    }\n\n\n    let next = 0\n}") + "\n\nlet last = 1\n"
            spacing.write_text(sample)
            inventory = headers.parse(root, [path.name, other.name, spacing.name])
            spacing_rows = {spacing.name: inventory.pop(spacing.name)}
            self.assertEqual(headers.audit(root, spacing_rows)["errors"], [])
            for position in ("    let next", "let last"):
                for gap in ("\n", "\n\n", "\n\n\n\n", "\n \n\n"):
                    with self.subTest(position=position, gap=gap):
                        spacing.write_text(sample.replace("\n\n\n" + position, gap + position))
                        errors = headers.audit(root, spacing_rows)["errors"]
                        self.assertIn("two blank lines", errors[0])
            kind, member = inventory[path.name]
            self.assertIsNone(headers.validate(kind))
            self.assertIsNone(headers.validate(member))
            rows = inventory[other.name]
            self.assertEqual(
                [r["kind"] for r in rows],
                ["property", "property", "func", "func", "class", "init", "enum", "protocol"],
            )
            self.assertEqual(rows[3]["name"], "Example.outer.inner")
            failures = headers.audit(root, inventory)["errors"]
            self.assertEqual(len(failures), 8)
            self.assertIn("Nested.swift:9:", failures[0])
            for original, replacement in [
                ("Example.apply", "Wrong.apply"),
                ("_:edit:", "_:old:"),
                ("@param[in] edit", "@param[in,out] edit"),
                ("value  Number", "old  Number"),
                ("@throws", "@note"),
                ("@brief", "@details"),
                ("(Int)", "(String)"),
                ("/// @return", "///\n    /// @return"),
                ("/// @brief Apply the edit", "/// @brief"),
            ]:
                with self.subTest(original=original):
                    changed = member["leading"].replace(original, replacement)
                    self.assertTrue(headers.validate(dict(member, leading=changed)))
            stale = kind["leading"].replace("@section Purpose", "@section Notes")
            self.assertTrue(headers.validate(dict(kind, leading=stale)))
