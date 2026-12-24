# ==================================================================================================
#  Justin Reina | test_assemble_workspace.py
#  Purpose : Synthetic complete-export assembly tests. Supported User Data Model versions: 1.0, 1.1.
#  License : Proprietary unless otherwise specified in the repository
#  Author  : Justin Reina, Firmware/Embedded & Systems Engineering
#  Created : 2026-10-25
#  Last Rev: 2026-12-24
# ==================================================================================================
"""Synthetic complete-export assembly tests. Supported User Data Model versions: 1.0, 1.1."""

from __future__ import annotations

# ==================================================================================================
# Imports & Globals
# ==================================================================================================
import copy
import unittest
from appearance_contract import CONTRACTS_11
from assemble_workspace import assemble, CONTENT, PLANNING, MANY, ONE
from validate_contract import ContractError, load_json


# ==================================================================================================
# Core Domain
# ==================================================================================================


####################################################################################################
# @class      AssemblyTests (TestCase)
# @brief      Verify that canonical records assemble into a complete workspace.
# @details    Run each case independently through unittest discovery.
#
# @section    Purpose
#      Synthetic complete-export assembly tests. Supported User Data Model versions: 1.0, 1.1.
#
# @return     (AssemblyTests) Test case for the selected method.
####################################################################################################
class AssemblyTests(unittest.TestCase):
    ################################################################################################
    # @fcn        setUp
    # @brief      Flatten a published-shape synthetic fixture without inventing personal
    #             identities.
    # @details    Prepare fresh inputs so changes in one test cannot affect a later case.
    #
    # @return     (None)
    ################################################################################################
    def setUp(self) -> None:

        self.expected = load_json(CONTRACTS_11 / "Fixtures/complete-workspace.json")
        base = self.expected["base_workspace"]
        self.records = [base[key] for key in ONE.values() if base[key] is not None]
        self.records += [r for key in MANY.values() for r in base[key]]
        self.records += [r for key in CONTENT.values() for r in base["planning"]["content"][key]]
        self.records += [r for key in PLANNING.values() for r in base["planning"][key]]
        self.records += [
            self.expected[key]
            for key in ("workspace_appearance", "artwork_library")
            if self.expected[key] is not None
        ]
        self.external = base["planning"]["content"]["external_references"]
        self.tombstones = base["tombstones"]


    ################################################################################################
    # @fcn        test_exact_roundtrip_and_no_input_mutation
    # @brief      Verify exact roundtrip and no input mutation.
    # @details    Check the behavior of assemble against the fixture.
    #
    # @return     (None)
    ################################################################################################
    def test_exact_roundtrip_and_no_input_mutation(self) -> None:

        original = copy.deepcopy(self.records)
        result = assemble(self.records, self.external, self.tombstones)
        self.assertEqual(result, self.expected)
        self.assertEqual(self.records, original)
        result["base_workspace"]["account"]["payload"]["display_name"] = "Changed output"
        self.assertEqual(self.records, original)


    ################################################################################################
    # @fcn        test_rejects_unknown_drafts_and_duplicate_ids
    # @brief      Verify rejects unknown drafts and duplicate ids.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_rejects_unknown_drafts_and_duplicate_ids(self) -> None:

        for extra in (
            self.records[0],
            dict(
                self.records[0],
                id="92000000-0000-4000-8000-000000000001",
                record_type="profile_draft",
            ),
        ):
            with self.assertRaises(ContractError):
                assemble(self.records + [extra], self.external, self.tombstones)


    ################################################################################################
    # @fcn        test_missing_owner_and_mixed_workspace
    # @brief      Verify missing owner and mixed workspace.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_missing_owner_and_mixed_workspace(self) -> None:

        with self.assertRaises(ContractError):
            assemble([r for r in self.records if r["record_type"] != "account"], self.external)
        self.records[0]["workspace_id"] = "92000000-0000-4000-8000-000000000001"
        with self.assertRaises(ContractError):
            assemble(self.records, self.external, self.tombstones)


    ################################################################################################
    # @fcn        test_rejects_unresolved_artwork_membership
    # @brief      Verify rejects unresolved artwork membership.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_rejects_unresolved_artwork_membership(self) -> None:

        for record in self.records:
            if record["record_type"] == "artwork_library":
                record["payload"]["artwork_ids"] = []
        with self.assertRaises(ContractError):
            assemble(self.records, self.external, self.tombstones)


    ################################################################################################
    # @fcn        test_rejects_second_owner_even_with_distinct_identity
    # @brief      Verify rejects second owner even with distinct identity.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_rejects_second_owner_even_with_distinct_identity(self) -> None:

        account = next(r for r in self.records if r["record_type"] == "account")
        extra = dict(account, id="92000000-0000-4000-8000-000000000001")
        with self.assertRaises(ContractError):
            assemble(self.records + [extra], self.external, self.tombstones)


# ==================================================================================================
# Entry Point
# ==================================================================================================

if __name__ == "__main__":
    unittest.main()
