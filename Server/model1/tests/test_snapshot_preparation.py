# ==================================================================================================
#  Justin Reina | test_snapshot_preparation.py
#  Purpose : Verify snapshot migration boundaries and import provenance.
#  License : Proprietary unless otherwise specified in the repository
#  Author  : Justin Reina, Firmware/Embedded & Systems Engineering
#  Created : 2026-11-22
#  Last Rev: 2026-12-24
# ==================================================================================================
"""Verify snapshot migration boundaries and import provenance."""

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
# @class      SnapshotPreparationTests (TestCase)
# @brief      Verify snapshot staging tables and migration provenance.
# @details    Run each case independently through unittest discovery.
#
# @section    Purpose
#      Verify snapshot migration boundaries and import provenance.
#
# @return     (SnapshotPreparationTests) Test case for the selected method.
####################################################################################################
class SnapshotPreparationTests(unittest.TestCase):
    ################################################################################################
    # @fcn        test_staging_boundary
    # @brief      Verify staging boundary.
    # @details    Exercise the case with 003_snapshot_leases.sql.
    #
    # @return     (None)
    ################################################################################################
    def test_staging_boundary(self) -> None:

        source = (BASE / "003_snapshot_leases.sql").read_text()
        code = "\n".join(x for x in source.splitlines() if not x.startswith("--"))
        self.assertEqual(
            re.findall(r"CREATE TABLE `([^`]+)`", code), ["justirl2_plenact_m1_stage"] * 2
        )
        self.assertEqual(code.count("ENGINE=InnoDB"), 2)
        self.assertNotRegex(code, r"(?i)\b(USE|DROP|ALTER|INSERT|DELETE|GRANT|TRUNCATE)\b")
        self.assertEqual(
            re.findall(r"REFERENCES `([^`]+)`", code), ["justirl2_plenact_m1_stage"] * 3
        )
        self.assertIn("UNIQUE KEY m1_snapshot_record_identity", code)


    ################################################################################################
    # @fcn        test_exact_import_provenance
    # @brief      Verify exact import provenance.
    # @details    Exercise the case with 003_snapshot_leases.sql and
    #             003_snapshot_leases_import_qualified.sql.
    #
    # @return     (None)
    ################################################################################################
    def test_exact_import_provenance(self) -> None:

        source = (BASE / "003_snapshot_leases.sql").read_bytes()
        artifact = (BASE / "003_snapshot_leases_import_qualified.sql").read_text()
        self.assertTrue(artifact.startswith(source.decode()))
        self.assertIn(hashlib.sha256(source).hexdigest(), artifact)
        self.assertEqual(artifact.count("INSERT INTO"), 1)


# ==================================================================================================
# Entry Point
# ==================================================================================================

if __name__ == "__main__":
    unittest.main()
