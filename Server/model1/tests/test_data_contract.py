# ==================================================================================================
#  Justin Reina | test_data_contract.py
#  Purpose : Check the staging data contract against the published model.
#  License : Proprietary unless otherwise specified in the repository
#  Author  : Justin Reina, Firmware/Embedded & Systems Engineering
#  Created : 2026-11-22
#  Last Rev: 2026-12-24
# ==================================================================================================
"""Check the staging data contract against the published model."""

from __future__ import annotations

# ==================================================================================================
# Imports & Globals
# ==================================================================================================
import sys, json, subprocess, unittest
from pathlib import Path


# ==================================================================================================
# Constants & Types
# ==================================================================================================

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "Tools/UserDataModel"))
from validate_contract import validate_instance, load_json, CONTRACTS


# ==================================================================================================
# Core Domain
# ==================================================================================================


####################################################################################################
# @class      DataContractTests (TestCase)
# @brief      Validate structured errors and server-owned records against their schemas.
# @details    Run each case independently through unittest discovery.
#
# @section    Purpose
#      Check the staging data contract against the published model.
#
# @return     (DataContractTests) Test case for the selected method.
####################################################################################################
class DataContractTests(unittest.TestCase):
    ################################################################################################
    # @fcn        test_structured_errors
    # @brief      Verify structured errors.
    # @details    Exercise the case with api-error.schema.json.
    #
    # @return     (None)
    ################################################################################################
    def test_structured_errors(self) -> None:

        errors = json.loads(
            subprocess.check_output(["php", str(Path(__file__).with_name("error_fixture.php"))])
        )
        for error in errors:
            validate_instance(
                error, load_json(CONTRACTS / "api-error.schema.json"), "api-error.schema.json"
            )


    ################################################################################################
    # @fcn        test_initial_server_owned_records
    # @brief      Verify initial server owned records.
    # @details    Exercise the case with server-record.schema.json.
    #
    # @return     (None)
    ################################################################################################
    def test_initial_server_owned_records(self) -> None:

        records = json.loads(
            subprocess.check_output(["php", str(Path(__file__).with_name("bootstrap_fixture.php"))])
        )
        for record in records:
            validate_instance(
                record,
                load_json(CONTRACTS / "server-record.schema.json"),
                "server-record.schema.json",
            )
        self.assertEqual([r["change_sequence"] for r in records], ["1", "2"])
        self.assertEqual([r["record_type"] for r in records], ["account", "workspace"])


# ==================================================================================================
# Entry Point
# ==================================================================================================

if __name__ == "__main__":
    unittest.main()
