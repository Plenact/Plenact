# ==================================================================================================
#  Justin Reina | test_write_validation.py
#  Purpose : Exercise transaction and workspace validation with synthetic inputs.
#  License : Proprietary unless otherwise specified in the repository
#  Author  : Justin Reina, Firmware/Embedded & Systems Engineering
#  Created : 2026-11-22
#  Last Rev: 2026-12-24
# ==================================================================================================
"""Exercise transaction and workspace validation with synthetic inputs."""

from __future__ import annotations

# ==================================================================================================
# Imports & Globals
# ==================================================================================================
import copy, importlib.util, json, subprocess, sys, unittest
from pathlib import Path


# ==================================================================================================
# Constants & Types
# ==================================================================================================

ROOT = Path(__file__).resolve().parents[3]
spec = importlib.util.spec_from_file_location(
    "write_validator", ROOT / "Server/model1/validation/validator.py"
)
v = importlib.util.module_from_spec(spec)
spec.loader.exec_module(v)


# ==================================================================================================
# Core Domain
# ==================================================================================================


####################################################################################################
# @class      WriteValidationTests (TestCase)
# @brief      Validate transaction requests and candidate workspace graphs.
# @details    Run each case independently through unittest discovery.
#
# @section    Purpose
#      Exercise transaction and workspace validation with synthetic inputs.
#
# @return     (WriteValidationTests) Test case for the selected method.
####################################################################################################
class WriteValidationTests(unittest.TestCase):
    ################################################################################################
    # @fcn        test_request_fixture_and_duplicate_keys
    # @brief      Verify request fixture and duplicate keys.
    # @details    Exercise the case with Fixtures/transaction-create.json.
    #
    # @return     (None)
    ################################################################################################
    def test_request_fixture_and_duplicate_keys(self) -> None:

        raw = (v.CONTRACTS / "Fixtures/transaction-create.json").read_bytes()
        v.validate_request(raw)
        with self.assertRaises(v.ContractError):
            v.validate_request(raw.rstrip()[:-1] + b',"protocol_version":"1.0"}')
        for raw in [b'{"a":NaN}', b'{"a":1e9999}', b'{"a":"\\ud800"}']:
            with self.assertRaises((v.ContractError, ValueError)):
                v.validate_request(raw)


    ################################################################################################
    # @fcn        fixture
    # @brief      Prepare synthetic inputs for write validation.
    # @details    Build fresh test data so callers can vary individual fields independently.
    #
    # @return     (dict)
    ################################################################################################
    def fixture(self) -> dict:

        base = v.load_json(v.CONTRACTS / "Fixtures/complete-workspace-candidate.json")
        records = [base[k] for k in v.ONE.values() if base[k] is not None]
        records += [r for k in v.MANY.values() for r in base[k]]
        records += [r for k in v.CONTENT.values() for r in base["planning"]["content"][k]]
        records += [r for k in v.PLANNING.values() for r in base["planning"][k]]
        heads = {
            r["id"]: {
                "record_type": r["record_type"],
                "record_id": r["id"],
                "workspace_id": r["workspace_id"],
                "deleted": False,
                "document": json.dumps(r),
            }
            for r in records
        }
        for t in base["tombstones"]:
            heads[t["record_id"]] = {**t, "document": None}
        return {
            "account_id": base["account"]["id"],
            "workspace_id": base["workspace"]["id"],
            "heads": heads,
        }


    ################################################################################################
    # @fcn        test_complete_graph
    # @brief      Verify complete graph.
    # @details    Expect v.ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_complete_graph(self) -> None:

        value = self.fixture()
        v.validate_candidate(value)
        bad = copy.deepcopy(value)
        bad["account_id"] = "11111111-1111-4111-8111-111111111111"
        with self.assertRaises(v.ContractError):
            v.validate_candidate(bad)
        card = next(
            h for h in value["heads"].values() if h["record_type"] == "card" and not h["deleted"]
        )
        doc = json.loads(card["document"])
        doc["payload"]["list_id"] = "11111111-1111-4111-8111-111111111111"
        card["document"] = json.dumps(doc)
        with self.assertRaises(v.ContractError):
            v.validate_candidate(value)


    ################################################################################################
    # @fcn        test_empty_invited_workspace
    # @brief      Verify empty invited workspace.
    # @details    Check the behavior of json.loads and v.validate_candidate against the fixture.
    #
    # @return     (None)
    ################################################################################################
    def test_empty_invited_workspace(self) -> None:

        envelopes = json.loads(
            subprocess.check_output(["php", str(Path(__file__).with_name("bootstrap_fixture.php"))])
        )
        heads = {e["record_id"]: {**e, "document": json.dumps(e["document"])} for e in envelopes}
        v.validate_candidate(
            {
                "account_id": envelopes[0]["record_id"],
                "workspace_id": envelopes[0]["workspace_id"],
                "heads": heads,
            }
        )


# ==================================================================================================
# Entry Point
# ==================================================================================================

if __name__ == "__main__":
    unittest.main()
