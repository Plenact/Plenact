# ==================================================================================================
#  Justin Reina | test_bind_synthetic_preview.py
#  Purpose : Offline binding regression tests. Supported User Data Model versions: 1.0, working 1.1.
#  License : Proprietary unless otherwise specified in the repository
#  Author  : Justin Reina, Firmware/Embedded & Systems Engineering
#  Created : 2026-10-25
#  Last Rev: 2026-12-24
# ==================================================================================================
"""Offline binding regression tests. Supported User Data Model versions: 1.0, working 1.1."""

from __future__ import annotations

# ==================================================================================================
# Imports & Globals
# ==================================================================================================
import copy
import unittest
from appearance_contract import CONTRACTS_11
from bind_synthetic_preview import bind_preview, SYNTHETIC_ACCOUNT
from validate_contract import ContractError, load_json


# ==================================================================================================
# Core Domain
# ==================================================================================================


####################################################################################################
# @class      SyntheticBindingTests (TestCase)
# @brief      Check how native preview drafts bind to a synthetic workspace.
# @details    Run each case independently through unittest discovery.
#
# @section    Purpose
#      Offline binding regression tests. Supported User Data Model versions: 1.0, working 1.1.
#
# @return     (SyntheticBindingTests) Test case for the selected method.
####################################################################################################
class SyntheticBindingTests(unittest.TestCase):
    ################################################################################################
    # @fcn        setUp
    # @brief      Use synthetic label records and effective preference fields from the contract
    #             fixture.
    # @details    Prepare fresh inputs so changes in one test cannot affect a later case.
    #
    # @return     (None)
    ################################################################################################
    def setUp(self) -> None:

        base = load_json(CONTRACTS_11 / "Fixtures/complete-workspace.json")["base_workspace"]
        self.records = base["label_categories"] + base["labels"]
        draft = copy.deepcopy(base["user_preferences"])
        draft["payload"].pop("account_id")
        draft["payload"]["preferences"]["default_list_id"] = None
        self.settings = {
            "format": "plenact.ios-settings-preview",
            "format_version": 1,
            "target_user_data_model_version": "1.0",
            "account_binding_pending": True,
            "profile": None,
            "preferences": {"id": draft["id"], "payload": draft["payload"]},
            "preferences_origin": "saved_planning_preferences",
            "defaulted_preference_fields": [],
            "defaulted_profile_fields": [],
            "profile_preferences_shadowed": False,
            "unresolved_default_list_id": None,
            "source_precision": [],
            "issues": [],
            "ready_for_binding": True,
        }
        self.selections = {
            "format": "plenact.ios-selection-preview",
            "format_version": 1,
            "target_user_data_model_version": "1.0",
            "account_binding_pending": True,
            "entries": [],
            "issues": [],
        }


    ################################################################################################
    # @fcn        test_settings_exact_payload_retry_and_input_independence
    # @brief      Verify settings exact payload retry and input independence.
    # @details    Check the behavior of bind_preview against the fixture.
    #
    # @return     (None)
    ################################################################################################
    def test_settings_exact_payload_retry_and_input_independence(self) -> None:

        original = copy.deepcopy(self.settings)
        result = bind_preview(
            self.records, originals={}, settings=self.settings, selections=self.selections
        )
        self.assertFalse(result["ownership_verified"])
        self.assertFalse(result["cloud_upload_allowed"])
        base = result["workspace_export"]["base_workspace"]
        self.assertEqual(
            base["user_preferences"]["payload"],
            dict(self.settings["preferences"]["payload"], account_id=SYNTHETIC_ACCOUNT),
        )
        self.assertEqual(
            result,
            bind_preview(
                self.records, originals={}, settings=self.settings, selections=self.selections
            ),
        )
        result["evidence"]["settings"]["issues"].append("Changed result")
        self.assertEqual(self.settings, original)


    ################################################################################################
    # @fcn        test_settings_pending_review_blocks
    # @brief      Verify settings pending review blocks.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_settings_pending_review_blocks(self) -> None:

        self.settings.update(
            issues=["default_list_owner_requires_review"],
            ready_for_binding=False,
            unresolved_default_list_id=99,
        )
        with self.assertRaises(ContractError):
            bind_preview(self.records, originals={}, settings=self.settings)


    ################################################################################################
    # @fcn        test_unresolved_selection_never_becomes_false_or_zero
    # @brief      Verify unresolved selection never becomes false or zero.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_unresolved_selection_never_becomes_false_or_zero(self) -> None:

        self.selections["entries"] = [
            {
                "source_collection_id": "old-owner",
                "source_owner_scope": None,
                "source_card_id": 1,
                "card_id": None,
                "bookmarked": None,
                "importance": 3,
            }
        ]
        with self.assertRaises(ContractError):
            bind_preview(self.records, originals={}, selections=self.selections)


    ################################################################################################
    # @fcn        test_uninventoried_original_blocks
    # @brief      Verify uninventoried original blocks.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_uninventoried_original_blocks(self) -> None:

        with self.assertRaises(ContractError):
            bind_preview(
                self.records, originals={"Documents/CardAttachments/file.bin": b"original"}
            )


    ################################################################################################
    # @fcn        test_draft_cannot_override_account
    # @brief      Verify draft cannot override account.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_draft_cannot_override_account(self) -> None:

        self.settings["preferences"]["payload"]["account_id"] = (
            "30000000-0000-4000-8000-000000000001"
        )
        with self.assertRaises(ContractError):
            bind_preview(self.records, originals={}, settings=self.settings)


# ==================================================================================================
# Entry Point
# ==================================================================================================

if __name__ == "__main__":
    unittest.main()
