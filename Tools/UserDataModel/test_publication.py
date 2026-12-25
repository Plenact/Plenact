# ==================================================================================================
#  Justin Reina | test_publication.py
#  Purpose : Model 1.0 publication regression tests; no network or personal data access.
#  License : Proprietary unless otherwise specified in the repository
#  Author  : Justin Reina, Firmware/Embedded & Systems Engineering
#  Created : 2026-10-24
#  Last Rev: 2026-12-24
# ==================================================================================================
"""Model 1.0 publication regression tests; no network or personal data access."""

from __future__ import annotations

# ==================================================================================================
# Imports & Globals
# ==================================================================================================
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import zipfile

from publication_gate import package, verify_package, verify_source_snapshot, validate_links
from validate_contract import ContractError


# ==================================================================================================
# Core Domain
# ==================================================================================================


####################################################################################################
# @class      PublicationTests (TestCase)
# @brief      Verify the published model inventory and archive integrity.
# @details    Run each case independently through unittest discovery.
#
# @section    Purpose
#      Model 1.0 publication regression tests; no network or personal data access.
#
# @return     (PublicationTests) Test case for the selected method.
####################################################################################################
class PublicationTests(unittest.TestCase):
    ################################################################################################
    # @fcn        test_source_mapping_targets_and_frozen_baseline
    # @brief      Every captured field has a lifecycle and schema-target spelling remains valid.
    # @details    Check the behavior of verify_source_snapshot against the fixture.
    #
    # @return     (None)
    ################################################################################################
    def test_source_mapping_targets_and_frozen_baseline(self) -> None:

        self.assertEqual(verify_source_snapshot(check_hashes=False), (96, 379))


    ################################################################################################
    # @fcn        test_document_links
    # @brief      Published local document references resolve before being pinned to the tag.
    # @details    Check the behavior of validate_links against the fixture.
    #
    # @return     (None)
    ################################################################################################
    def test_document_links(self) -> None:

        validate_links()


    ################################################################################################
    # @fcn        test_reproducible_package_excludes_dependencies
    # @brief      Identical sources produce identical ZIP bytes with no runtime caches.
    # @details    Exercise the case with one.zip and two.zip.
    #
    # @return     (None)
    ################################################################################################
    def test_reproducible_package_excludes_dependencies(self) -> None:

        with tempfile.TemporaryDirectory() as directory, patch("publication_gate.check"):
            first = Path(directory) / "one.zip"
            second = Path(directory) / "two.zip"
            self.assertEqual(package(first), package(second))
            self.assertEqual(first.read_bytes(), second.read_bytes())
            self.assertGreater(verify_package(first), 200)
            with zipfile.ZipFile(first) as archive:
                self.assertFalse(
                    any("node_modules" in n or "__pycache__" in n for n in archive.namelist())
                )
                self.assertFalse(any("1.2" in n or "1.1" in n for n in archive.namelist()))
                text = archive.read(
                    "Doc/User-Data-Model/Source-Field-Catalogue.md"
                ).decode()
                self.assertIn("blob/user-data-model-v1.0/Src/", text)
            with self.assertRaises(ContractError):
                package(first)


    ################################################################################################
    # @fcn        test_modified_package_rejected
    # @brief      A changed payload is rejected even when the ZIP itself is well formed.
    # @details    Exercise the case with original.zip and damaged.zip.
    #
    # @return     (None)
    ################################################################################################
    def test_modified_package_rejected(self) -> None:

        with tempfile.TemporaryDirectory() as directory, patch("publication_gate.check"):
            original = Path(directory) / "original.zip"
            damaged = Path(directory) / "damaged.zip"
            package(original)
            with zipfile.ZipFile(original) as source, zipfile.ZipFile(damaged, "w") as output:
                for name in source.namelist():
                    content = source.read(name)
                    if name == "Doc/User-Data-Model/README.md":
                        content += b"changed"
                    output.writestr(name, content)
            with self.assertRaises(ContractError):
                verify_package(damaged)
            with zipfile.ZipFile(original) as source, zipfile.ZipFile(damaged, "w") as output:
                for name in source.namelist():
                    extra = b" " if name == "MODEL-MANIFEST.json" else b""
                    output.writestr(name, source.read(name) + extra)
            with self.assertRaises(ContractError):
                verify_package(damaged)


# ==================================================================================================
# Entry Point
# ==================================================================================================

if __name__ == "__main__":
    unittest.main()
