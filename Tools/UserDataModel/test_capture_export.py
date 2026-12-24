# ==================================================================================================
#  Justin Reina | test_capture_export.py
#  Purpose : Read-only export preflight tests; Model 1.0 target, capture format 1, final specification.
#  License : Proprietary unless otherwise specified in the repository
#  Author  : Justin Reina, Firmware/Embedded & Systems Engineering
#  Created : 2026-10-24
#  Last Rev: 2026-12-24
# ==================================================================================================
"""Read-only export preflight tests; Model 1.0 target, capture format 1, final specification.

Supported User Data Model versions: 1.0 definitions only; captures retain legacy bytes.
All source workspaces are synthetic temporary directories. No live app data is read.
"""

from __future__ import annotations

# ==================================================================================================
# Imports & Globals
# ==================================================================================================
import hashlib
import json
from pathlib import Path
import plistlib
import tempfile
import unittest
from unittest.mock import patch

import capture_export
from capture_export import capture, validate_capture
from validate_contract import CONTRACTS, ContractError, load_json, validate_instance


# ==================================================================================================
# Core Domain
# ==================================================================================================


####################################################################################################
# @class      ReadOnlyCaptureTests (TestCase)
# @brief      Prove byte preservation, explicit diagnostics, private output and failure
#             isolation.
# @details    Run each case independently through unittest discovery.
#
# @section    Purpose
#      Read-only export preflight tests; Model 1.0 target, capture format 1, final specification.
#
# @return     (ReadOnlyCaptureTests) Test case for the selected method.
####################################################################################################
class ReadOnlyCaptureTests(unittest.TestCase):
    ################################################################################################
    # @fcn        setUp
    # @brief      Create an isolated frozen source with one synthetic Card and media file.
    # @details    Prepare fresh inputs so changes in one test cannot affect a later case.
    #
    # @return     (None)
    ################################################################################################
    def setUp(self) -> None:

        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)
        self.source = self.root / "snapshot"
        self.source.mkdir()
        media = self.source / "Documents/CardAttachments"
        media.mkdir(parents=True)
        (media / "example.bin").write_bytes(b"synthetic exact bytes\x00\xff")
        self.data = [
            {"id": 1, "title": "Example List", "cards": [{"id": 1, "fileName": "example.bin"}]}
        ]
        self.preferences = {
            "Plenact.Board.v1": json.dumps(self.data).encode(),
            "Plenact.SavedCardIDs.v1": [1],
            "Plenact.CardCovers.enabled": False,
            "Plenact.LastViewedList.v1": 1,
        }
        self.write_preferences()


    ################################################################################################
    # @fcn        write_preferences
    # @brief      Write synthetic fixture input before running the read-only subject.
    # @details    Use Preferences.plist.
    #
    # @return     (None)
    ################################################################################################
    def write_preferences(self) -> None:

        (self.source / "Preferences.plist").write_bytes(
            plistlib.dumps(self.preferences, fmt=plistlib.FMT_BINARY)
        )


    ################################################################################################
    # @fcn        fingerprint
    # @brief      Hash all source files to detect accidental mutation or deletion.
    # @details    Capture the source files for comparison after the export attempt.
    #
    # @return     (dict)
    ################################################################################################
    def fingerprint(self) -> dict:

        return {
            p.relative_to(self.source).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
            for p in self.source.rglob("*")
            if p.is_file()
        }


    ################################################################################################
    # @fcn        test_portable_runtime_cannot_be_dropped_by_legacy_capture
    # @brief      Native format-two portable evidence must remain in its complete source backup.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_portable_runtime_cannot_be_dropped_by_legacy_capture(self) -> None:

        folder = self.source / "PortableRuntime"
        folder.mkdir()
        evidence = folder / "CanonicalPackage.bin"
        evidence.write_bytes(b"retained synthetic canonical baseline")
        output = self.root / "capture"
        with self.assertRaises(ContractError) as error:
            capture(self.source, output)
        self.assertEqual(str(error.exception), "capture_v1_cannot_preserve_native_migration_state")
        self.assertFalse(output.exists())
        self.assertEqual(evidence.read_bytes(), b"retained synthetic canonical baseline")


    ################################################################################################
    # @fcn        test_native_migration_state_is_not_silently_dropped
    # @brief      Keep newer native journal/preview evidence in its original folder until capture
    #             format advances.
    # @details    Exercise the case with IdentityJournal.json.
    #
    # @return     (None)
    ################################################################################################
    def test_native_migration_state_is_not_silently_dropped(self) -> None:

        folder = self.source / "Migration"
        folder.mkdir()
        evidence = folder / "IdentityJournal.json"
        evidence.write_bytes(b"synthetic retained identity evidence")
        output = self.root / "capture"
        with self.assertRaises(ContractError) as error:
            capture(self.source, output)
        self.assertEqual(str(error.exception), "capture_v1_cannot_preserve_native_migration_state")
        self.assertFalse(output.exists())
        self.assertEqual(evidence.read_bytes(), b"synthetic retained identity evidence")


    ################################################################################################
    # @fcn        test_capture_preserves_bytes_and_never_claims_conversion
    # @brief      A verified legacy capture must not masquerade as portable Model 1.0 data.
    # @details    Exercise the case with manifest.json.
    #
    # @return     (None)
    ################################################################################################
    def test_capture_preserves_bytes_and_never_claims_conversion(self) -> None:

        before = self.fingerprint()
        output = self.root / "capture"
        manifest = capture(self.source, output)
        self.assertEqual(self.fingerprint(), before)
        self.assertEqual(manifest["status"], "captured")
        self.assertFalse(manifest["portable_conversion_complete"])
        self.assertEqual(validate_capture(output), manifest)
        entries = {e["key"]: e for e in manifest["stores"]}
        for key, original in self.preferences.items():
            restored = plistlib.loads((output / entries[key]["value_file"]).read_bytes())["value"]
            self.assertIs(type(restored), type(original))
            self.assertEqual(restored, original)
        self.assertEqual(output.stat().st_mode & 0o777, 0o700)
        self.assertEqual((output / "manifest.json").stat().st_mode & 0o777, 0o600)


    ################################################################################################
    # @fcn        test_wrong_saved_boolean_type_is_not_coerced
    # @brief      A saved integer flag remains an integer and requires review rather than
    #             guessing.
    # @details    Check the behavior of self.write_preferences and capture against the fixture.
    #
    # @return     (None)
    ################################################################################################
    def test_wrong_saved_boolean_type_is_not_coerced(self) -> None:

        self.preferences["Plenact.CardCovers.enabled"] = 1
        self.write_preferences()
        output = self.root / "capture"
        manifest = capture(self.source, output)
        self.assertIn("unexpected_native_store_type", [d["code"] for d in manifest["diagnostics"]])
        entry = next(e for e in manifest["stores"] if e["key"] == "Plenact.CardCovers.enabled")
        self.assertIs(
            type(plistlib.loads((output / entry["value_file"]).read_bytes())["value"]), int
        )


    ################################################################################################
    # @fcn        test_corrupt_json_is_retained_without_examples_or_defaults
    # @brief      Unreadable saved bytes are preserved and marked for review, never replaced.
    # @details    Check the behavior of self.write_preferences and capture against the fixture.
    #
    # @return     (None)
    ################################################################################################
    def test_corrupt_json_is_retained_without_examples_or_defaults(self) -> None:

        self.preferences["Plenact.Board.v1"] = b"not valid json"
        self.write_preferences()
        output = self.root / "capture"
        manifest = capture(self.source, output)
        self.assertEqual(manifest["status"], "needs_review")
        self.assertIn("unreadable_json_store", [e["code"] for e in manifest["diagnostics"]])
        entry = next(e for e in manifest["stores"] if e["key"] == "Plenact.Board.v1")
        self.assertEqual(
            plistlib.loads((output / entry["value_file"]).read_bytes())["value"], b"not valid json"
        )


    ################################################################################################
    # @fcn        test_unknown_preferences_are_reported_without_copying_values
    # @brief      Unclassified keys block completeness and potential credentials stay out.
    # @details    Check the behavior of self.write_preferences and capture against the fixture.
    #
    # @return     (None)
    ################################################################################################
    def test_unknown_preferences_are_reported_without_copying_values(self) -> None:

        self.preferences["Plenact.FutureSecret"] = "synthetic-secret-never-copy"
        self.write_preferences()
        output = self.root / "capture"
        manifest = capture(self.source, output)
        self.assertIn("Plenact.FutureSecret", manifest["excluded_keys"])
        self.assertEqual(manifest["status"], "needs_review")
        self.assertNotIn(
            b"synthetic-secret-never-copy",
            b"".join(p.read_bytes() for p in output.rglob("*") if p.is_file()),
        )


    ################################################################################################
    # @fcn        test_pending_recovery_is_captured_but_not_executed
    # @brief      Recovery state needs app-level handling; exporting must not run it.
    # @details    Check the behavior of plistlib.dumps and self.write_preferences against the
    #             fixture.
    #
    # @return     (None)
    ################################################################################################
    def test_pending_recovery_is_captured_but_not_executed(self) -> None:

        journal = plistlib.dumps({"version": 1, "previous": {}})
        self.preferences["Plenact.DailyReviewTransaction.v1"] = journal
        self.write_preferences()
        before = self.fingerprint()
        manifest = capture(self.source, self.root / "capture")
        self.assertEqual(self.fingerprint(), before)
        self.assertIn("pending_recovery_transaction", [e["code"] for e in manifest["diagnostics"]])


    ################################################################################################
    # @fcn        test_missing_media_is_reported_without_deleting_metadata
    # @brief      An unavailable original remains a reference, not an invented empty file.
    # @details    Check the behavior of capture against the fixture.
    #
    # @return     (None)
    ################################################################################################
    def test_missing_media_is_reported_without_deleting_metadata(self) -> None:

        (self.source / "Documents/CardAttachments/example.bin").unlink()
        manifest = capture(self.source, self.root / "capture")
        self.assertEqual(manifest["files"], [])
        self.assertIn("missing_media_file", [e["code"] for e in manifest["diagnostics"]])


    ################################################################################################
    # @fcn        test_missing_store_does_not_create_starter_data
    # @brief      An absent calendar/profile remains absent in the capture inventory.
    # @details    Check the behavior of capture against the fixture.
    #
    # @return     (None)
    ################################################################################################
    def test_missing_store_does_not_create_starter_data(self) -> None:

        manifest = capture(self.source, self.root / "capture")
        keys = {e["key"] for e in manifest["stores"]}
        self.assertNotIn("Plenact.CalendarWeeks.v1", keys)
        self.assertNotIn("Plenact.LocalProfile.v1", keys)


    ################################################################################################
    # @fcn        test_existing_output_and_input_overlap_are_rejected
    # @brief      Avoid overwriting prior captures or writing anything inside source data.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_existing_output_and_input_overlap_are_rejected(self) -> None:

        output = self.root / "capture"
        output.mkdir()
        with self.assertRaisesRegex(ContractError, "output_already_exists"):
            capture(self.source, output)
        with self.assertRaisesRegex(ContractError, "input_output_overlap"):
            capture(self.source, self.source / "capture")


    ################################################################################################
    # @fcn        test_symlink_source_media_is_rejected
    # @brief      Never follow a media link into credentials or unrelated folders.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_symlink_source_media_is_rejected(self) -> None:

        outside = self.root / "outside.txt"
        outside.write_text("not user media")
        (self.source / "Documents/CardAttachments/link").symlink_to(outside)
        with self.assertRaisesRegex(ContractError, "symlink_not_allowed"):
            capture(self.source, self.root / "capture")
        self.assertFalse((self.root / "capture").exists())


    ################################################################################################
    # @fcn        test_injected_copy_failure_removes_only_new_output
    # @brief      A failed export leaves the frozen source byte-for-byte unchanged.
    # @details    Expect OSError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_injected_copy_failure_removes_only_new_output(self) -> None:

        before = self.fingerprint()
        with patch.object(capture_export, "copy_media", side_effect=OSError("synthetic failure")):
            with self.assertRaises(OSError):
                capture(self.source, self.root / "capture")
        self.assertEqual(self.fingerprint(), before)
        self.assertFalse((self.root / "capture").exists())


    ################################################################################################
    # @fcn        test_truncated_export_fails_integrity_verification
    # @brief      Detect corruption after capture rather than trusting manifest status.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_truncated_export_fails_integrity_verification(self) -> None:

        output = self.root / "capture"
        manifest = capture(self.source, output)
        (output / manifest["files"][0]["blob_file"]).write_bytes(b"truncated")
        with self.assertRaisesRegex(ContractError, "capture_integrity_mismatch"):
            validate_capture(output)


    ################################################################################################
    # @fcn        test_manifest_cannot_read_outside_capture
    # @brief      Reject manifest traversal even if other schema fields look valid.
    # @details    Exercise the case with ../snapshot/Preferences.plist and manifest.json.
    #
    # @return     (None)
    ################################################################################################
    def test_manifest_cannot_read_outside_capture(self) -> None:

        output = self.root / "capture"
        manifest = capture(self.source, output)
        manifest["stores"][0]["value_file"] = "../snapshot/Preferences.plist"
        (output / "manifest.json").write_text(json.dumps(manifest))
        with self.assertRaisesRegex(ContractError, "unsafe_capture_path"):
            validate_capture(output)


    ################################################################################################
    # @fcn        test_manifest_symlink_and_unsafe_source_paths_are_rejected
    # @brief      Treat even the top-level manifest as untrusted filesystem input.
    # @details    Exercise the case with outside-manifest.json and manifest.json.
    #
    # @return     (None)
    ################################################################################################
    def test_manifest_symlink_and_unsafe_source_paths_are_rejected(self) -> None:

        output = self.root / "capture"
        manifest = capture(self.source, output)
        manifest["files"][0]["source_relative_path"] = "../private.bin"
        (output / "manifest.json").write_text(json.dumps(manifest))
        with self.assertRaisesRegex(ContractError, "unsafe_capture_path"):
            validate_capture(output)
        target = self.root / "outside-manifest.json"
        (output / "manifest.json").rename(target)
        (output / "manifest.json").symlink_to(target)
        with self.assertRaisesRegex(ContractError, "symlink_not_allowed"):
            validate_capture(output)


    ################################################################################################
    # @fcn        test_future_store_version_is_preserved_and_reported
    # @brief      Do not decode unsupported documents through fallback defaults.
    # @details    Check the behavior of self.write_preferences and capture against the fixture.
    #
    # @return     (None)
    ################################################################################################
    def test_future_store_version_is_preserved_and_reported(self) -> None:

        self.preferences["Plenact.DailyPlans.v1"] = b'{"version":99,"plans":{}}'
        self.write_preferences()
        manifest = capture(self.source, self.root / "capture")
        self.assertIn("unsupported_store_version", [e["code"] for e in manifest["diagnostics"]])


    ################################################################################################
    # @fcn        test_external_source_change_aborts_without_publishing_capture
    # @brief      Do not publish success when a caller supplied a changing, non-frozen input.
    # @details    Exercise the case with Preferences.plist.
    #
    # @return     (None)
    ################################################################################################
    def test_external_source_change_aborts_without_publishing_capture(self) -> None:

        original = capture_export.copy_media

        ############################################################################################
        # @fcn        changed_source
        # @brief      Simulate a source mutation while copying a media blob.
        # @details    Rewrite preferences immediately after the original media copy returns.
        #
        # @param[in]  path   File or directory being checked.
        # @param[in]  blobs  Destination for copied media.
        #
        # @return     (tuple[str, str, int])
        ############################################################################################
        def changed_source(path: Path, blobs: Path) -> tuple[str, str, int]:

            result = original(path, blobs)
            self.preferences["Plenact.SavedCardIDs.v1"] = []
            self.write_preferences()
            return result


        with patch.object(capture_export, "copy_media", side_effect=changed_source):
            with self.assertRaisesRegex(ContractError, "source_changed_during_capture"):
                capture(self.source, self.root / "capture")
        self.assertFalse((self.root / "capture").exists())
        self.assertEqual(
            plistlib.loads((self.source / "Preferences.plist").read_bytes())[
                "Plenact.SavedCardIDs.v1"
            ],
            [],
        )


    ################################################################################################
    # @fcn        test_all_media_areas_preserve_duplicate_bytes_and_distinct_paths
    # @brief      Capture all four owned media areas without conflating their source paths.
    # @details    Check the behavior of capture and directory.mkdir against the fixture.
    #
    # @return     (None)
    ################################################################################################
    def test_all_media_areas_preserve_duplicate_bytes_and_distinct_paths(self) -> None:

        for relative in capture_export.MEDIA_ROOTS[1:]:
            directory = self.source / relative
            directory.mkdir(parents=True)
            (directory / "shared.bin").write_bytes(b"same bytes")
        manifest = capture(self.source, self.root / "capture")
        self.assertEqual(len(manifest["files"]), 4)
        paths = {entry["source_relative_path"] for entry in manifest["files"]}
        self.assertEqual(len(paths), 4)
        shared = [
            entry["blob_file"]
            for entry in manifest["files"]
            if entry["source_relative_path"].endswith("shared.bin")
        ]
        self.assertEqual(len(set(shared)), 1)


    ################################################################################################
    # @fcn        test_new_workspace_definitions_are_closed_and_valid
    # @brief      Validate full proposed workspace fixtures without implying an export adapter
    #             exists.
    # @details    Exercise the case with workspace-export.schema.json and
    #             Fixtures/complete-workspace-candidate.json.
    #
    # @return     (None)
    ################################################################################################
    def test_new_workspace_definitions_are_closed_and_valid(self) -> None:

        value = load_json(CONTRACTS / "Fixtures/complete-workspace-candidate.json")
        schema = load_json(CONTRACTS / "workspace-export.schema.json")
        validate_instance(value, schema, "workspace-export.schema.json")


# ==================================================================================================
# Entry Point
# ==================================================================================================

if __name__ == "__main__":
    unittest.main()
