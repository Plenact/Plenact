# ==================================================================================================
#  Justin Reina | test_invite_auth_preparation.py
#  Purpose : Verify staging invitation and authentication migrations.
#  License : Proprietary unless otherwise specified in the repository
#  Author  : Justin Reina, Firmware/Embedded & Systems Engineering
#  Created : 2026-11-22
#  Last Rev: 2026-12-24
# ==================================================================================================
"""Verify staging invitation and authentication migrations."""

from __future__ import annotations

# ==================================================================================================
# Imports & Globals
# ==================================================================================================
import hashlib
from pathlib import Path
import re
import unittest


# ==================================================================================================
# Constants & Types
# ==================================================================================================

BASE = Path(__file__).resolve().parents[1] / "migrations"


# ==================================================================================================
# Core Domain
# ==================================================================================================


####################################################################################################
# @class      InviteAuthPreparationTests (TestCase)
# @brief      Check staging migrations for invitations and authentication.
# @details    Run each case independently through unittest discovery.
#
# @section    Purpose
#      Verify staging invitation and authentication migrations.
#
# @return     (InviteAuthPreparationTests) Test case for the selected method.
####################################################################################################
class InviteAuthPreparationTests(unittest.TestCase):
    ################################################################################################
    # @fcn        test_schema_boundary_and_credentials
    # @brief      Verify schema boundary and credentials.
    # @details    Exercise the case with 002_invite_auth.sql.
    #
    # @return     (None)
    ################################################################################################
    def test_schema_boundary_and_credentials(self) -> None:

        source = (BASE / "002_invite_auth.sql").read_text()
        code = "\n".join(x for x in source.splitlines() if not x.startswith("--"))
        self.assertEqual(
            re.findall(r"CREATE TABLE `([^`]+)`", code), ["justirl2_plenact_m1_stage"] * 3
        )
        self.assertNotRegex(code, r"(?i)\b(USE|DROP|ALTER|INSERT|DELETE|GRANT|TRUNCATE)\b")
        self.assertEqual(code.count("ENGINE=InnoDB"), 3)
        self.assertEqual(
            code.count("REFERENCES `justirl2_plenact_m1_stage`.`m1_accounts`(account_id)"), 2
        )
        self.assertIn("UNIQUE KEY m1_password_email (email_normalized)", code)
        self.assertIn("token_sha256 BINARY(32)", code)
        self.assertIn("revoked_at_utc DATETIME(6) NULL", code)
        self.assertEqual(code.count("credential_version BIGINT"), 2)


    ################################################################################################
    # @fcn        test_import_provenance
    # @brief      Verify import provenance.
    # @details    Exercise the case with 002_invite_auth.sql and
    #             002_invite_auth_import_qualified.sql.
    #
    # @return     (None)
    ################################################################################################
    def test_import_provenance(self) -> None:

        source = (BASE / "002_invite_auth.sql").read_bytes()
        artifact = (BASE / "002_invite_auth_import_qualified.sql").read_text()
        self.assertTrue(artifact.startswith(source.decode()))
        self.assertIn(hashlib.sha256(source).hexdigest(), artifact)
        self.assertEqual(artifact.count("INSERT INTO"), 1)
        self.assertIn("VALUES ('002_invite_auth',", artifact)


    ################################################################################################
    # @fcn        test_preflight_is_read_only
    # @brief      Verify preflight is read only.
    # @details    Exercise the case with 002_preflight.sql.
    #
    # @return     (None)
    ################################################################################################
    def test_preflight_is_read_only(self) -> None:

        code = "\n".join(
            x
            for x in (BASE / "002_preflight.sql").read_text().splitlines()
            if not x.startswith("--")
        )
        self.assertEqual(code.count("SELECT "), 3)
        self.assertNotRegex(code, r"(?i)\b(USE|CREATE|UPDATE|INSERT|DELETE|ALTER|DROP)\b")


# ==================================================================================================
# Entry Point
# ==================================================================================================

if __name__ == "__main__":
    unittest.main()
