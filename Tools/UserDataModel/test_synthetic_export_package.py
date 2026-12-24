# ==================================================================================================
#  Justin Reina | test_synthetic_export_package.py
#  Purpose : Package/reopen and corruption tests. Supported User Data Model versions: 1.0, working 1.1.
#  License : Proprietary unless otherwise specified in the repository
#  Author  : Justin Reina, Firmware/Embedded & Systems Engineering
#  Created : 2026-10-25
#  Last Rev: 2026-12-24
# ==================================================================================================
"""Package/reopen and corruption tests. Supported User Data Model versions: 1.0, working 1.1."""

from __future__ import annotations

# ==================================================================================================
# Imports & Globals
# ==================================================================================================
from typing import Any, Callable
import copy
import io
import tempfile
from pathlib import Path
import unittest
import zipfile
from bind_synthetic_preview import bind_preview
from synthetic_export_package import (
    package_bytes,
    read_package,
    write_package,
    encode,
    decode,
    digest,
)
import test_bind_synthetic_preview as binding_tests
from validate_contract import ContractError


# ==================================================================================================
# Core Domain
# ==================================================================================================


####################################################################################################
# @class      ExportPackageTests (TestCase)
# @brief      Check package round trips and rejection of damaged archives.
# @details    Run each case independently through unittest discovery.
#
# @section    Purpose
#      Package/reopen and corruption tests. Supported User Data Model versions: 1.0, working 1.1.
#
# @return     (ExportPackageTests) Test case for the selected method.
####################################################################################################
class ExportPackageTests(unittest.TestCase):
    ################################################################################################
    # @fcn        setUp
    # @brief      Build synthetic preferences plus two source paths sharing exact original bytes.
    # @details    Prepare fresh inputs so changes in one test cannot affect a later case.
    #
    # @return     (None)
    ################################################################################################
    def setUp(self) -> None:

        source = binding_tests.SyntheticBindingTests()
        source.setUp()
        self.originals = {
            "Documents/CardAttachments/one.bin": b"original\x00\xff",
            "Documents/CardAttachments/two.bin": b"original\x00\xff",
        }
        entries = []
        for index, (path, data) in enumerate(self.originals.items(), 1):
            entries.append(
                {
                    "asset_id": f"90000000-0000-4000-8000-{index:012d}",
                    "source_path": path,
                    "kind": "binary",
                    "mime_type": "application/octet-stream",
                    "original_name": path.split("/")[-1],
                    "content_state": "described",
                    "byte_length": str(len(data)),
                    "sha256": digest(data),
                    "source_format": None,
                    "derived_from_asset_id": None,
                    "source_created_at_utc": None,
                    "attribution": None,
                    "type_evidence": "unknown",
                    "references": [],
                }
            )
        assets = {
            "format": "plenact.ios-asset-preview",
            "format_version": 1,
            "target_user_data_model_version": "1.0",
            "account_binding_pending": True,
            "entries": entries,
            "issues": [],
        }
        self.binding = bind_preview(
            source.records, originals=self.originals, settings=source.settings, assets=assets
        )


    ################################################################################################
    # @fcn        rewrite
    # @brief      Rewrite archive members with valid ZIP checksums to exercise package-level
    #             validation.
    # @details    Read the archive into memory and rebuild it after the supplied change.
    #
    # @param[in]  data    Binary input for this operation.
    # @param[in]  change  Mutation to apply before repackaging.
    #
    # @return     (bytes)
    ################################################################################################
    def rewrite(self, data: bytes, change: Callable[..., Any]) -> bytes:

        with zipfile.ZipFile(io.BytesIO(data)) as archive:
            members = {name: archive.read(name) for name in archive.namelist()}
        change(members)
        output = io.BytesIO()
        with zipfile.ZipFile(output, "w") as archive:
            for name, value in members.items():
                archive.writestr(name, value)
        return output.getvalue()


    ################################################################################################
    # @fcn        test_exact_reopen_deterministic_and_deduplicated
    # @brief      Verify exact reopen deterministic and deduplicated.
    # @details    Check the behavior of package_bytes and read_package against the fixture.
    #
    # @return     (None)
    ################################################################################################
    def test_exact_reopen_deterministic_and_deduplicated(self) -> None:

        before = copy.deepcopy((self.binding, self.originals))
        data = package_bytes(self.binding, self.originals)
        self.assertEqual(read_package(data), before)
        self.assertEqual(data, package_bytes(self.binding, self.originals))
        with zipfile.ZipFile(io.BytesIO(data)) as archive:
            self.assertEqual(len([n for n in archive.namelist() if n.startswith("Originals/")]), 1)
        self.assertEqual((self.binding, self.originals), before)


    ################################################################################################
    # @fcn        test_corruption_of_original_or_assembly_rejected
    # @brief      Verify corruption of original or assembly rejected.
    # @details    Exercise the case with Assembly.json.
    #
    # @return     (None)
    ################################################################################################
    def test_corruption_of_original_or_assembly_rejected(self) -> None:

        data = package_bytes(self.binding, self.originals)
        for name in (
            "Assembly.json",
            "Originals/" + digest(next(iter(self.originals.values()))) + ".bin",
        ):
            changed = self.rewrite(
                data, lambda files: files.update({name: files[name] + b"changed"})
            )
            with self.assertRaises(ContractError):
                read_package(changed)


    ################################################################################################
    # @fcn        test_undeclared_unsafe_and_missing_members_rejected
    # @brief      Verify undeclared unsafe and missing members rejected.
    # @details    Exercise the case with Assembly.json.
    #
    # @return     (None)
    ################################################################################################
    def test_undeclared_unsafe_and_missing_members_rejected(self) -> None:

        data = package_bytes(self.binding, self.originals)
        for change in (
            lambda files: files.update({"../escape": b"bad"}),
            lambda files: files.pop("Assembly.json"),
            lambda files: files.update({"Originals/" + "0" * 64 + ".bin": b"extra"}),
        ):
            with self.assertRaises(ContractError):
                read_package(self.rewrite(data, change))


    ################################################################################################
    # @fcn        test_unknown_version_and_false_numeric_length_rejected
    # @brief      Verify unknown version and false numeric length rejected.
    # @details    Exercise the case with Manifest.json.
    #
    # @return     (None)
    ################################################################################################
    def test_unknown_version_and_false_numeric_length_rejected(self) -> None:

        data = package_bytes(self.binding, self.originals)
        for mode in ("version", "length"):
            ########################################################################################
            # @fcn        change
            # @brief      Modify the package contents for a corruption test.
            # @details    Alter Manifest.json before rebuilding the synthetic package.
            #
            # @param[in]  files  Archive members indexed by name.
            #
            # @return     (None)
            ########################################################################################
            def change(files: dict) -> None:

                manifest = decode(files["Manifest.json"])
                if mode == "version":
                    manifest["format_version"] = 2
                else:
                    manifest["files"][0]["byte_length"] = True
                files["Manifest.json"] = encode(manifest)


            with self.assertRaises(ContractError):
                read_package(self.rewrite(data, change))


    ################################################################################################
    # @fcn        test_mappings_cannot_drop_originals_or_change_owner
    # @brief      Verify mappings cannot drop originals or change owner.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_mappings_cannot_drop_originals_or_change_owner(self) -> None:

        with self.assertRaises(ContractError):
            package_bytes(self.binding, {})
        self.binding["ownership_verified"] = True
        with self.assertRaises(ContractError):
            package_bytes(self.binding, self.originals)


    ################################################################################################
    # @fcn        test_atomic_write_refuses_overwrite_and_retains_source
    # @brief      Verify atomic write refuses overwrite and retains source.
    # @details    Exercise the case with workspace.zip.
    #
    # @return     (None)
    ################################################################################################
    def test_atomic_write_refuses_overwrite_and_retains_source(self) -> None:

        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "workspace.zip"
            write_package(path, self.binding, self.originals)
            before = path.read_bytes()
            with self.assertRaises(FileExistsError):
                write_package(path, self.binding, self.originals)
            self.assertEqual(path.read_bytes(), before)
            self.assertEqual(list(Path(directory).iterdir()), [path])
            self.assertEqual(read_package(before), (self.binding, self.originals))


    ################################################################################################
    # @fcn        test_duplicate_member_rejected
    # @brief      Verify duplicate member rejected.
    # @details    Exercise the case with Assembly.json.
    #
    # @return     (None)
    ################################################################################################
    def test_duplicate_member_rejected(self) -> None:

        data = package_bytes(self.binding, self.originals)
        output = io.BytesIO(data)
        import warnings

        with warnings.catch_warnings():
            warnings.simplefilter("ignore", UserWarning)
            with zipfile.ZipFile(output, "a") as archive:
                archive.writestr("Assembly.json", b"{}")
        with self.assertRaises(ContractError):
            read_package(output.getvalue())


# ==================================================================================================
# Entry Point
# ==================================================================================================

if __name__ == "__main__":
    unittest.main()
