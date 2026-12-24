# ==================================================================================================
#  Justin Reina | test_python_headers.py
#  Purpose : Exercise the Python documentation rules with valid and damaged declarations.
#  License : Proprietary unless otherwise specified in the repository
#  Author  : Justin Reina, Firmware/Embedded & Systems Engineering
#  Created : 2026-12-24
#  Last Rev: 2026-12-24
# ==================================================================================================
"""Exercise the Python documentation rules with valid and damaged declarations."""

from __future__ import annotations

# ==================================================================================================
# Imports & Globals
# ==================================================================================================
import ast
import unittest
from pathlib import Path

import python_headers as headers


# ==================================================================================================
# Core Domain
# ==================================================================================================


####################################################################################################
# @class      PythonHeaderTests (TestCase)
# @brief      Verify Python header placement, spacing and signature checks.
# @details    Run each case independently through unittest discovery.
#
# @section    Purpose
#      Exercise the Python documentation rules with valid and damaged declarations.
#
# @return     (PythonHeaderTests) Test case for the selected method.
####################################################################################################
class PythonHeaderTests(unittest.TestCase):
    ################################################################################################
    # @fcn        test_callback_signature_and_spacing
    # @brief      Detect stale names, malformed sections and misplaced blank lines.
    # @details    Mutate a valid function header one field at a time and require a diagnostic.
    #
    # @return     (None)
    ################################################################################################
    def test_callback_signature_and_spacing(self) -> None:

        source = self.source()
        tree = ast.parse(source)
        node = next(
            n for n in tree.body if isinstance(n, ast.FunctionDef) and n.name == "check_file"
        )
        lines = source.splitlines()
        self.assertIsNone(headers.declaration_error(node, lines))
        end = node.lineno - 1
        start = lines.index("# @fcn        check_file") - 1
        original = "\n".join(lines[start:end])
        for key, broken in (
            ("check_file", "other"),
            ("@brief", "@details"),
            ("@param[in]", "@unused"),
            ("@param[in]  path", "@param[in]   path"),
            ("@param[in]  source", "@param[in]  other"),
            ("tuple[int, list[str]]", "int"),
            ("#" * 100, "#" * 99),
            ("# @return", "#\n# @return"),
            ("@return", "@note"),
        ):
            with self.subTest(key=key):
                damaged = source.replace(original, original.replace(key, broken, 1), 1)
                self.assertTrue(headers.check_file(Path(headers.__file__), damaged)[1])

        node.args.args[0].annotation = None
        self.assertEqual(headers.declaration_error(node, lines), "missing parameter annotation")


    ################################################################################################
    # @fcn        source
    # @brief      Read the checker as a real project fixture.
    # @details    Use the installed module path so discovery works from any directory.
    #
    # @return     (str) Checker source as UTF-8 text.
    ################################################################################################
    def source(self) -> str:

        return Path(headers.__file__).read_text(encoding="utf-8")


    ################################################################################################
    # @fcn        test_file_and_nested_declarations
    # @brief      Verify file and nested declarations.
    # @details    Check a renamed file and an undocumented class containing an async method.
    #
    # @return     (None)
    ################################################################################################
    def test_file_and_nested_declarations(self) -> None:

        source = self.source()
        path = Path(headers.__file__)
        count, errors = headers.check_file(path, source)
        self.assertGreater(count, 0)
        self.assertEqual(errors, [])
        for gap in ("\n", "\n\n", "\n\n\n\n", "\n \n\n"):
            with self.subTest(gap=gap):
                damaged = source.replace("\n\n\n# ===", gap + "# ===")
                _, issues = headers.check_file(path, damaged)
                self.assertTrue(any("two blank lines" in error for error in issues))
        heading = "# Core Domain"
        for index in (-1, 1):
            lines = source.splitlines()
            lines[lines.index(heading) + index] = "# " + "=" * 76
            _, issues = headers.check_file(path, "\n".join(lines))
            self.assertTrue(any("100-column section divider" in issue for issue in issues))
        self.assertTrue(headers.check_file(Path("renamed.py"), source)[1])
        border = "    " + "#" * 96
        valid = f"""
if True:
{border}
    # @fcn        inner
    # @brief      Exercise decorator placement.
    # @details    Preserve the original line numbers.
    #
    # @return     (None)
{border}
    @decorator
    async def inner() -> None:
        pass
"""
        self.assertEqual(
            headers.check_file(path, "#!/usr/bin/env python3\n" + source + valid)[1], []
        )
        suffix = "\nclass Missing:\n    async def inner(self):\n        pass\n"
        self.assertEqual(len(headers.check_file(path, source + suffix)[1]), 2)


    ################################################################################################
    # @fcn        test_class_header
    # @brief      Check class tags, purpose and placement above decorators.
    # @details    Mutate the header of this test class and check each diagnostic.
    #
    # @return     (None)
    ################################################################################################
    def test_class_header(self) -> None:

        path = Path(__file__)
        source = path.read_text(encoding="utf-8")
        for gap in ("\n", "\n\n", "\n\n\n\n"):
            _, issues = headers.check_file(path, source.rstrip() + gap + "sentinel = 0\n")
            self.assertTrue(any("PythonHeaderTests: expected two blank lines" in e for e in issues))
        name = type(self).__name__
        source = source.replace(f"class {name}(", f"@decorator\nclass {name}(", 1)
        self.assertEqual(headers.check_file(path, source)[1], [])
        for original, broken in (
            ("@class      ", "@fcn        "),
            (f"@class      {name}", "@class      Other"),
            ("@section    Purpose", "@section    Other"),
            ("@decorator", "# misplaced\n@decorator"),
        ):
            with self.subTest(original=original):
                _, issues = headers.check_file(path, source.replace(original, broken, 1))
                self.assertTrue(any(f": {name}:" in issue for issue in issues))
