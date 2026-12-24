# ==================================================================================================
#  Justin Reina | test_asset_preparation.py
#  Purpose : Check staging asset tables and import provenance.
#  License : Proprietary unless otherwise specified in the repository
#  Author  : Justin Reina, Firmware/Embedded & Systems Engineering
#  Created : 2026-11-22
#  Last Rev: 2026-12-24
# ==================================================================================================
"""Check staging asset tables and import provenance."""

from __future__ import annotations

# ==================================================================================================
# Imports & Globals
# ==================================================================================================
import hashlib, re, unittest
from pathlib import Path


# ==================================================================================================
# Constants & Types
# ==================================================================================================

BASE = Path(__file__).resolve().parents[1] / "migrations"


# ==================================================================================================
# Core Domain
# ==================================================================================================


####################################################################################################
# @class      AssetPreparationTests (TestCase)
# @brief      Check asset transfer tables and import fingerprints.
# @details    Run each case independently through unittest discovery.
#
# @section    Purpose
#      Check staging asset tables and import provenance.
#
# @return     (AssetPreparationTests) Test case for the selected method.
####################################################################################################
class AssetPreparationTests(unittest.TestCase):
    ################################################################################################
    # @fcn        test_staging_schema_only
    # @brief      Verify staging schema only.
    # @details    Exercise the case with 004_asset_transfer.sql.
    #
    # @return     (None)
    ################################################################################################
    def test_staging_schema_only(self) -> None:

        source = (BASE / "004_asset_transfer.sql").read_text()
        code = "\n".join(x for x in source.splitlines() if not x.startswith("--"))
        self.assertEqual(
            re.findall(r"CREATE TABLE `([^`]+)`", code), ["justirl2_plenact_m1_stage"] * 4
        )
        self.assertEqual(code.count("ENGINE=InnoDB"), 4)
        self.assertNotRegex(code, r"(?i)\b(USE|DROP|ALTER|INSERT|DELETE|GRANT|TRUNCATE)\b")
        self.assertEqual(
            set(re.findall(r"REFERENCES `([^`]+)`", code)), {"justirl2_plenact_m1_stage"}
        )
        self.assertIn("chunk_bytes MEDIUMBLOB NOT NULL", code)
        self.assertIn("PRIMARY KEY (upload_id, chunk_index)", code)
        self.assertIn("PRIMARY KEY (workspace_id, operation_id)", code)


    ################################################################################################
    # @fcn        test_import_fingerprint
    # @brief      Verify import fingerprint.
    # @details    Exercise the case with 004_asset_transfer.sql and
    #             004_asset_transfer_import_qualified.sql.
    #
    # @return     (None)
    ################################################################################################
    def test_import_fingerprint(self) -> None:

        source = (BASE / "004_asset_transfer.sql").read_bytes()
        artifact = (BASE / "004_asset_transfer_import_qualified.sql").read_text()
        self.assertTrue(artifact.startswith(source.decode()))
        self.assertIn(hashlib.sha256(source).hexdigest(), artifact)
        self.assertEqual(artifact.count("INSERT INTO"), 1)


# ==================================================================================================
# Entry Point
# ==================================================================================================

if __name__ == "__main__":
    unittest.main()
