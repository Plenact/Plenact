# ==================================================================================================
#  Justin Reina | test_release_notes.py
#  Purpose : Regression coverage for curated release-note extraction.
#  License : Proprietary unless otherwise specified in the repository
#  Author  : Justin Reina, Firmware/Embedded & Systems Engineering
#  Created : 2026-10-23
#  Last Rev: 2026-12-24
# ==================================================================================================
"""Regression coverage for curated release-note extraction."""

from __future__ import annotations

# ==================================================================================================
# Imports & Globals
# ==================================================================================================
import unittest

from release_notes import entries, validate_coverage


# ==================================================================================================
# Core Domain
# ==================================================================================================


####################################################################################################
# @class      ReleaseNotesTests (TestCase)
# @brief      Check release note extraction and version tag coverage.
# @details    Run each case independently through unittest discovery.
#
# @section    Purpose
#      Regression coverage for curated release-note extraction.
#
# @return     (ReleaseNotesTests) Test case for the selected method.
####################################################################################################
class ReleaseNotesTests(unittest.TestCase):
    ################################################################################################
    # @fcn        test_sections_do_not_leak_into_adjacent_releases
    # @brief      Verify sections do not leak into adjacent releases.
    # @details    Check the behavior of entries against the fixture.
    #
    # @return     (None)
    ################################################################################################
    def test_sections_do_not_leak_into_adjacent_releases(self) -> None:

        sections = entries(
            "# History\n\n## Unreleased\n\n- Future only\n\n"
            "## v1.1 — 2026-10-18\n\n### Added\n\n- New release only\n\n"
            "## v1.0 — 2026-10-16\n\n### Fixed\n\n- Old release only\n"
        )
        self.assertEqual(sections["v1.1"][0], "2026-10-18")
        self.assertIn("New release only", sections["v1.1"][1])
        self.assertNotIn("Future only", sections["v1.1"][1])
        self.assertNotIn("Old release only", sections["v1.1"][1])


    ################################################################################################
    # @fcn        test_only_numeric_release_tags_need_notes
    # @brief      Verify only numeric release tags need notes.
    # @details    Check the behavior of validate_coverage and dict.fromkeys against the fixture.
    #
    # @return     (None)
    ################################################################################################
    def test_only_numeric_release_tags_need_notes(self) -> None:

        tags = {"v1.7", "v1.9", "v2.1.1", "v1.7a", "user-data-model-v1.0"}
        self.assertEqual(
            validate_coverage(tags, dict.fromkeys(["v1.7", "v1.9", "v2.1.1", "Unreleased"])), 3
        )


    ################################################################################################
    # @fcn        test_missing_notes_and_absent_tags_are_both_reported
    # @brief      Verify missing notes and absent tags are both reported.
    # @details    Expect ValueError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_missing_notes_and_absent_tags_are_both_reported(self) -> None:

        with self.assertRaisesRegex(
            ValueError, r"CHANGELOG.md sections for v1.5, v2.1.*No local tag for v1.8"
        ):
            validate_coverage({"v1.5", "v2.1"}, {"v1.8": None})
        with self.assertRaisesRegex(ValueError, "git fetch --tags"):
            validate_coverage(set(), {"Unreleased": None})


    ################################################################################################
    # @fcn        test_malformed_heading_cannot_leak_into_the_previous_release
    # @brief      Verify malformed heading cannot leak into the previous release.
    # @details    Expect ValueError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_malformed_heading_cannot_leak_into_the_previous_release(self) -> None:

        with self.assertRaisesRegex(ValueError, "Invalid changelog section"):
            entries("## v2.1 — 2026-12-19\n- First\n## v2.0 - 2026-12-19\n- Other")


    ################################################################################################
    # @fcn        test_duplicate_versions_are_rejected
    # @brief      Verify duplicate versions are rejected.
    # @details    Expect ValueError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_duplicate_versions_are_rejected(self) -> None:

        with self.assertRaisesRegex(ValueError, "Duplicate"):
            entries("## v1.0 — 2026-10-16\n- One\n## v1.0 — 2026-10-16\n- Two\n")


    ################################################################################################
    # @fcn        test_missing_or_invalid_dates_are_rejected
    # @brief      Verify missing or invalid dates are rejected.
    # @details    Expect ValueError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_missing_or_invalid_dates_are_rejected(self) -> None:

        for heading in ["## v1.0", "## v1.0 — 2026-02-30"]:
            with self.subTest(heading=heading), self.assertRaises(ValueError):
                entries(heading + "\n- A change\n")


    ################################################################################################
    # @fcn        test_empty_version_notes_are_rejected
    # @brief      Verify empty version notes are rejected.
    # @details    Expect ValueError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_empty_version_notes_are_rejected(self) -> None:

        with self.assertRaisesRegex(ValueError, "Missing release details"):
            entries("## v1.0 — 2026-10-16\n\n### Added\n")


# ==================================================================================================
# Entry Point
# ==================================================================================================

if __name__ == "__main__":
    unittest.main()
