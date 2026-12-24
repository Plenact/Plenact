# ==================================================================================================
#  Justin Reina | test_lifecycle_preparation.py
#  Purpose : Verify lifecycle migration boundaries and provenance.
#  License : Proprietary unless otherwise specified in the repository
#  Author  : Justin Reina, Firmware/Embedded & Systems Engineering
#  Created : 2026-11-22
#  Last Rev: 2026-12-24
# ==================================================================================================
"""Verify lifecycle migration boundaries and provenance."""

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
# @class      LifecyclePreparationTests (TestCase)
# @brief      Check staging boundaries for lifecycle jobs.
# @details    Run each case independently through unittest discovery.
#
# @section    Purpose
#      Verify lifecycle migration boundaries and provenance.
#
# @return     (LifecyclePreparationTests) Test case for the selected method.
####################################################################################################
class LifecyclePreparationTests(unittest.TestCase):
    ################################################################################################
    # @fcn        test_staging_only_no_deletion
    # @brief      Verify staging only no deletion.
    # @details    Exercise the case with 005_lifecycle_jobs.sql.
    #
    # @return     (None)
    ################################################################################################
    def test_staging_only_no_deletion(self) -> None:

        source = (BASE / "005_lifecycle_jobs.sql").read_text()
        code = "\n".join(x for x in source.splitlines() if not x.startswith("--"))
        self.assertEqual(
            re.findall(r"CREATE TABLE `([^`]+)`", code), ["justirl2_plenact_m1_stage"] * 3
        )
        self.assertNotRegex(code, r"(?i)\b(USE|DROP|ALTER|INSERT|DELETE|GRANT|TRUNCATE)\b")
        self.assertEqual(code.count("ENGINE=InnoDB"), 3)
        jobs = code.split("CREATE TABLE")[1]
        self.assertNotIn(
            "FOREIGN KEY", jobs
        )  # Minimal receipt survives primary account/workspace removal.
        self.assertIn("requesting_session_sha256 BINARY(32)", jobs)
        self.assertIn("UNIQUE KEY m1_lifecycle_account_operation", jobs)


    ################################################################################################
    # @fcn        test_import_fingerprint
    # @brief      Verify import fingerprint.
    # @details    Exercise the case with 005_lifecycle_jobs.sql and
    #             005_lifecycle_jobs_import_qualified.sql.
    #
    # @return     (None)
    ################################################################################################
    def test_import_fingerprint(self) -> None:

        source = (BASE / "005_lifecycle_jobs.sql").read_bytes()
        artifact = (BASE / "005_lifecycle_jobs_import_qualified.sql").read_text()
        self.assertTrue(artifact.startswith(source.decode()))
        self.assertIn(hashlib.sha256(source).hexdigest(), artifact)
        self.assertEqual(artifact.count("INSERT INTO"), 1)


# ==================================================================================================
# Entry Point
# ==================================================================================================

if __name__ == "__main__":
    unittest.main()
