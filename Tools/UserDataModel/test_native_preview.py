# ==================================================================================================
#  Justin Reina | test_native_preview.py
#  Purpose : Model 1.0 native-preview independent checker regression coverage; synthetic files only.
#  License : Proprietary unless otherwise specified in the repository
#  Author  : Justin Reina, Firmware/Embedded & Systems Engineering
#  Created : 2026-10-24
#  Last Rev: 2026-12-24
# ==================================================================================================
"""Model 1.0 native-preview independent checker regression coverage; synthetic files only."""

from __future__ import annotations

# ==================================================================================================
# Imports & Globals
# ==================================================================================================
import copy
import unittest
import uuid
from datetime import datetime, timezone
from zoneinfo import ZoneInfo, reset_tzpath
import tzdata
from validate_contract import ROOT, CONTRACTS, ContractError, load_json
from validate_native_preview import validate_records


# ==================================================================================================
# Core Domain
# ==================================================================================================


####################################################################################################
# @class      NativePreviewValidatorTests (TestCase)
# @brief      Check native preview records against the portable model.
# @details    Run each case independently through unittest discovery.
#
# @section    Purpose
#      Model 1.0 native-preview independent checker regression coverage; synthetic files only.
#
# @return     (NativePreviewValidatorTests) Test case for the selected method.
####################################################################################################
class NativePreviewValidatorTests(unittest.TestCase):
    ################################################################################################
    # @fcn        records
    # @brief      Use frozen published category/label/display fixtures without app data.
    # @details    Use label-category-definition.json and label-definition.json.
    #
    # @return     (list[dict])
    ################################################################################################
    def records(self) -> list[dict]:

        return [
            load_json(CONTRACTS / "Fixtures" / name)
            for name in (
                "label-category-definition.json",
                "label-definition.json",
                "display-preferences-definition.json",
            )
        ]


    ################################################################################################
    # @fcn        test_shared_contract_values_validate
    # @brief      Verify shared contract values validate.
    # @details    Check the behavior of validate_records and self.records against the fixture.
    #
    # @return     (None)
    ################################################################################################
    def test_shared_contract_values_validate(self) -> None:

        self.assertEqual(validate_records(self.records()), 3)
        self.assertEqual(validate_records([]), 0)


    ################################################################################################
    # @fcn        test_duplicate_identity_and_missing_category_rejected
    # @brief      Verify duplicate identity and missing category rejected.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_duplicate_identity_and_missing_category_rejected(self) -> None:

        records = self.records()
        with self.assertRaises(ContractError):
            validate_records(records + records[:1])
        with self.assertRaises(ContractError):
            validate_records(records[1:])


    ################################################################################################
    # @fcn        test_false_is_not_numeric_zero
    # @brief      Verify false is not numeric zero.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_false_is_not_numeric_zero(self) -> None:

        records = self.records()
        records[2]["payload"]["card_covers_enabled"] = 0
        with self.assertRaises(ContractError):
            validate_records(records)


    ################################################################################################
    # @fcn        test_unsupported_slice_and_workspace_mismatch_rejected
    # @brief      Verify unsupported slice and workspace mismatch rejected.
    # @details    Exercise the case with Fixtures/account-definition.json.
    #
    # @return     (None)
    ################################################################################################
    def test_unsupported_slice_and_workspace_mismatch_rejected(self) -> None:

        records = self.records()
        with self.assertRaises(ContractError):
            validate_records([load_json(CONTRACTS / "Fixtures/account-definition.json")])
        records[2]["workspace_id"] = "90000000-0000-4000-8000-000000000009"
        with self.assertRaises(ContractError):
            validate_records(records)


    ################################################################################################
    # @fcn        content_records
    # @brief      Build a valid synthetic content slice with explicit evidence for every external
    #             target.
    # @details    Use Fixtures/complete-content-graph.json.
    #
    # @return     (list[dict])
    ################################################################################################
    def content_records(self) -> list[dict]:

        graph = load_json(CONTRACTS / "Fixtures/complete-content-graph.json")
        records = graph["collections"] + graph["lists"] + graph["cards"]
        for reference in graph["external_references"]:
            records.append(
                {
                    "user_data_model_version": "1.0",
                    "payload_schema_version": 1,
                    "record_type": "unavailable_reference",
                    "workspace_id": graph["workspace_id"],
                    "id": str(
                        uuid.uuid5(uuid.NAMESPACE_URL, reference["record_type"] + reference["id"])
                    ),
                    "payload": {
                        "target_type": reference["record_type"],
                        "target_id": reference["id"],
                        "reason": "legacy_unresolved",
                        "display_text": None,
                    },
                }
            )
        return records


    ################################################################################################
    # @fcn        test_content_membership_and_external_evidence
    # @brief      Verify content membership and external evidence.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_content_membership_and_external_evidence(self) -> None:

        records = self.content_records()
        self.assertEqual(validate_records(records), len(records))
        without_parent = [r for r in records if r["record_type"] != "collection"]
        with self.assertRaises(ContractError):
            validate_records(without_parent)
        card = next(r for r in records if r["record_type"] == "card")
        card["payload"]["archived"] = not card["payload"]["archived"]
        with self.assertRaises(ContractError):
            validate_records(records)


    ################################################################################################
    # @fcn        test_unavailable_target_cannot_impersonate_a_real_record
    # @brief      Verify unavailable target cannot impersonate a real record.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_unavailable_target_cannot_impersonate_a_real_record(self) -> None:

        records = self.content_records()
        declaration = next(r for r in records if r["record_type"] == "unavailable_reference")
        declaration["payload"]["target_id"] = records[0]["id"]
        with self.assertRaises(ContractError):
            validate_records(records)


    ################################################################################################
    # @fcn        test_pinned_transition_projection_matches_reference_rules
    # @brief      Verify pinned transition projection matches reference rules.
    # @details    Exercise the case with Src/Persistence/MigrationTimeZoneRules.json.
    #
    # @return     (None)
    ################################################################################################
    def test_pinned_transition_projection_matches_reference_rules(self) -> None:

        reset_tzpath([])
        rules = load_json(ROOT / "Src/Persistence/MigrationTimeZoneRules.json")
        self.assertEqual(rules["tzdb_version"], tzdata.IANA_VERSION)
        for name, transitions in rules["zones"].items():
            zone = ZoneInfo(name)
            self.assertEqual(transitions[0][0], rules["start_epoch"])
            self.assertEqual(sorted({r[0] for r in transitions}), [r[0] for r in transitions])
            for index, (instant, offset) in enumerate(transitions):
                end = (
                    transitions[index + 1][0]
                    if index + 1 < len(transitions)
                    else rules["end_epoch"]
                )
                for sample in (instant, (instant + end) // 2, end - 1):
                    actual = (
                        datetime.fromtimestamp(sample, timezone.utc)
                        .astimezone(zone)
                        .utcoffset()
                        .total_seconds()
                    )
                    self.assertEqual(actual, offset, (name, sample))


####################################################################################################
# @class      SelectionPreviewTests (TestCase)
# @brief      Local selection evidence must never masquerade as a bound account selection.
# @details    Run each case independently through unittest discovery.
#
# @section    Purpose
#      Model 1.0 native-preview independent checker regression coverage; synthetic files only.
#
# @return     (SelectionPreviewTests) Test case for the selected method.
####################################################################################################
class SelectionPreviewTests(unittest.TestCase):
    ################################################################################################
    # @fcn        test_unbound_entries_and_invalid_target
    # @brief      Verify unbound entries and invalid target.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_unbound_entries_and_invalid_target(self) -> None:

        from validate_native_preview import validate_selection_preview

        records = NativePreviewValidatorTests().content_records()
        card = next(r for r in records if r["record_type"] == "card")
        entry = {
            "source_collection_id": "legacy-owner",
            "source_owner_scope": "owner:1",
            "source_card_id": 1,
            "card_id": card["id"],
            "bookmarked": True,
            "importance": 5,
        }
        preview = {
            "format": "plenact.ios-selection-preview",
            "format_version": 1,
            "target_user_data_model_version": "1.0",
            "account_binding_pending": True,
            "entries": [entry],
            "issues": [],
        }
        self.assertEqual(validate_selection_preview(preview, records), 1)
        for key, value in [
            ("importance", 6),
            ("importance", True),
            ("bookmarked", 1),
            ("card_id", "missing"),
        ]:
            changed = copy.deepcopy(preview)
            changed["entries"][0][key] = value
            with self.assertRaises(ContractError):
                validate_selection_preview(changed, records)
        changed = copy.deepcopy(preview)
        changed["entries"].append(copy.deepcopy(entry))
        with self.assertRaises(ContractError):
            validate_selection_preview(changed, records)
        preview["account_binding_pending"] = False
        with self.assertRaises(ContractError):
            validate_selection_preview(preview, records)


####################################################################################################
# @class      CalendarTemplatePreviewTests (TestCase)
# @brief      Verify account-unbound metadata against real content membership and planning
#             invariants.
# @details    Run each case independently through unittest discovery.
#
# @section    Purpose
#      Model 1.0 native-preview independent checker regression coverage; synthetic files only.
#
# @return     (CalendarTemplatePreviewTests) Test case for the selected method.
####################################################################################################
class CalendarTemplatePreviewTests(unittest.TestCase):
    ################################################################################################
    # @fcn        records
    # @brief      Use the frozen planning graph as an independently authored positive slice.
    # @details    Use Fixtures/complete-planning-graph.json.
    #
    # @return     (list[dict])
    ################################################################################################
    def records(self) -> list[dict]:

        graph = load_json(CONTRACTS / "Fixtures/complete-planning-graph.json")
        content = graph["content"]
        records = content["collections"] + content["lists"] + content["cards"]
        for reference in content["external_references"]:
            records.append(
                {
                    "user_data_model_version": "1.0",
                    "payload_schema_version": 1,
                    "record_type": "unavailable_reference",
                    "workspace_id": graph["workspace_id"],
                    "id": str(
                        uuid.uuid5(uuid.NAMESPACE_URL, reference["record_type"] + reference["id"])
                    ),
                    "payload": {
                        "target_type": reference["record_type"],
                        "target_id": reference["id"],
                        "reason": "legacy_unresolved",
                        "display_text": None,
                    },
                }
            )
        for key in ("calendar_indexes", "weeks", "templates", "template_libraries"):
            records += graph[key]
        return records


    ################################################################################################
    # @fcn        test_metadata_slice_validates_without_an_invented_account
    # @brief      Verify metadata slice validates without an invented account.
    # @details    Check the behavior of self.records and validate_records against the fixture.
    #
    # @return     (None)
    ################################################################################################
    def test_metadata_slice_validates_without_an_invented_account(self) -> None:

        records = self.records()
        self.assertEqual(validate_records(records), len(records))
        self.assertFalse(any("account_id" in r["payload"] for r in records))


    ################################################################################################
    # @fcn        test_metadata_rejects_wrong_owner_and_missing_current_week
    # @brief      Verify metadata rejects wrong owner and missing current week.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_metadata_rejects_wrong_owner_and_missing_current_week(self) -> None:

        records = self.records()
        index = next(r for r in records if r["record_type"] == "calendar_index")
        index["payload"]["current_week_start_date"] = "2026-11-02"
        with self.assertRaisesRegex(ContractError, "native_preview_current_week_missing"):
            validate_records(records)
        records = self.records()
        week = next(r for r in records if r["record_type"] == "calendar_week")
        week["payload"]["collection_id"] = "90000000-0000-4000-8000-000000000009"
        with self.assertRaises(ContractError):
            validate_records(records)


    ################################################################################################
    # @fcn        test_metadata_rejects_dangling_default_focus_and_checklist_links
    # @brief      Verify metadata rejects dangling default focus and checklist links.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_metadata_rejects_dangling_default_focus_and_checklist_links(self) -> None:

        for kind, field, value in (
            ("template_library", "default_week_id", "90000000-0000-4000-8000-000000000009"),
            (
                "planning_template",
                "example_focus",
                {
                    "important": ["90000000-0000-4000-8000-000000000009"],
                    "bookmarked": [],
                    "all_day": [],
                },
            ),
            (
                "calendar_index",
                "checklist_link_weeks",
                [
                    {
                        "checklist_item_id": "90000000-0000-4000-8000-000000000009",
                        "week_id": "30000000-0000-4000-8000-000000000002",
                    }
                ],
            ),
        ):
            records = self.records()
            next(r for r in records if r["record_type"] == kind)["payload"][field] = value
            with self.assertRaises(ContractError):
                validate_records(records)


####################################################################################################
# @class      AssetPreviewTests (TestCase)
# @brief      Check original bytes, strict local evidence and actual content field linkage.
# @details    Run each case independently through unittest discovery.
#
# @section    Purpose
#      Model 1.0 native-preview independent checker regression coverage; synthetic files only.
#
# @return     (AssetPreviewTests) Test case for the selected method.
####################################################################################################
class AssetPreviewTests(unittest.TestCase):
    ################################################################################################
    # @fcn        fixture
    # @brief      Prepare synthetic inputs for asset preview.
    # @details    Build fresh test data so callers can vary individual fields independently.
    #
    # @return     (tuple[dict, list[dict], dict])
    ################################################################################################
    def fixture(self) -> tuple[dict, list[dict], dict]:

        import hashlib

        asset = "90000000-0000-4000-8000-000000000001"
        card = "90000000-0000-4000-8000-000000000002"
        path = "Documents/CardAttachments/original.bin"
        data = b"\x00\xff"
        entry = {
            "asset_id": asset,
            "source_path": path,
            "kind": "binary",
            "mime_type": "application/octet-stream",
            "original_name": "original.bin",
            "content_state": "described",
            "byte_length": "2",
            "sha256": hashlib.sha256(data).hexdigest(),
            "source_format": None,
            "derived_from_asset_id": None,
            "source_created_at_utc": None,
            "attribution": None,
            "type_evidence": "unknown",
            "references": [
                {
                    "record_id": card,
                    "field_path": "/payload/attachments/0/asset_id",
                    "role": "attachment_original",
                }
            ],
        }
        preview = {
            "format": "plenact.ios-asset-preview",
            "format_version": 1,
            "target_user_data_model_version": "1.0",
            "account_binding_pending": True,
            "entries": [entry],
            "issues": [],
        }
        records = [
            {"record_type": "card", "id": card, "payload": {"attachments": [{"asset_id": asset}]}}
        ]
        return preview, records, {path: data}


    ################################################################################################
    # @fcn        test_bytes_and_content_reference_must_match
    # @brief      Verify bytes and content reference must match.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_bytes_and_content_reference_must_match(self) -> None:

        from validate_native_preview import validate_asset_preview

        preview, records, files = self.fixture()
        self.assertEqual(validate_asset_preview(preview, records, files), 1)
        for mutation in ("bytes", "path", "reference", "owner", "duplicate"):
            candidate, content, originals = copy.deepcopy((preview, records, files))
            if mutation == "bytes":
                originals[next(iter(originals))] = b"changed"
            elif mutation == "path":
                candidate["entries"][0]["source_path"] = "../outside.bin"
            elif mutation == "reference":
                candidate["entries"][0]["references"] = []
            elif mutation == "owner":
                candidate["account_binding_pending"] = False
            else:
                candidate["entries"].append(copy.deepcopy(candidate["entries"][0]))
            with self.assertRaises(ContractError):
                validate_asset_preview(candidate, content, originals)


    ################################################################################################
    # @fcn        test_missing_original_has_no_fabricated_hash
    # @brief      Verify missing original has no fabricated hash.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_missing_original_has_no_fabricated_hash(self) -> None:

        from validate_native_preview import validate_asset_preview

        preview, records, files = self.fixture()
        entry = preview["entries"][0]
        entry.update(content_state="unavailable", byte_length=None, sha256=None)
        preview["issues"] = ["asset_original_unavailable:" + entry["asset_id"]]
        self.assertEqual(validate_asset_preview(preview, records, {}), 1)
        with self.assertRaises(ContractError):
            validate_asset_preview(preview, records, files)
        entry["sha256"] = "0" * 64
        with self.assertRaises(ContractError):
            validate_asset_preview(preview, records, {})


    ################################################################################################
    # @fcn        test_preserved_unreferenced_file_cannot_disappear
    # @brief      Verify preserved unreferenced file cannot disappear.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_preserved_unreferenced_file_cannot_disappear(self) -> None:

        from validate_native_preview import validate_asset_preview

        preview, records, files = self.fixture()
        files["Documents/ProfileAvatars/avatar.png"] = b"preserved"
        with self.assertRaisesRegex(ContractError, "asset_inventory_mismatch"):
            validate_asset_preview(preview, records, files)


####################################################################################################
# @class      SettingsPreviewTests (TestCase)
# @brief      Check draft payload constraints and Today shortcut membership independently of
#             Swift.
# @details    Run each case independently through unittest discovery.
#
# @section    Purpose
#      Model 1.0 native-preview independent checker regression coverage; synthetic files only.
#
# @return     (SettingsPreviewTests) Test case for the selected method.
####################################################################################################
class SettingsPreviewTests(unittest.TestCase):
    ################################################################################################
    # @fcn        fixture
    # @brief      Prepare synthetic inputs for settings preview.
    # @details    Build fresh test data so callers can vary individual fields independently.
    #
    # @return     (dict)
    ################################################################################################
    def fixture(self) -> dict:

        import copy

        schema = load_json(CONTRACTS / "user-preferences.schema.json")
        fields = schema["properties"]["payload"]["properties"]["preferences"]["properties"]
        preferences = {}
        for name, rule in fields.items():
            preferences[name] = rule["enum"][0] if "enum" in rule else False
        preferences["default_list_id"] = None
        preferences["today_focus_item_count"] = 0
        return {
            "format": "plenact.ios-settings-preview",
            "format_version": 1,
            "target_user_data_model_version": "1.0",
            "account_binding_pending": True,
            "profile": None,
            "preferences": {
                "id": "90000000-0000-4000-8000-000000000001",
                "payload": {"preferences": preferences},
            },
            "preferences_origin": "application_defaults",
            "defaulted_preference_fields": [],
            "defaulted_profile_fields": [],
            "profile_preferences_shadowed": False,
            "unresolved_default_list_id": None,
            "source_precision": [],
            "issues": [],
            "ready_for_binding": True,
        }


    ################################################################################################
    # @fcn        test_settings_constraints_and_account_boundary
    # @brief      Verify settings constraints and account boundary.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_settings_constraints_and_account_boundary(self) -> None:

        from validate_native_preview import validate_settings_preview

        preview = self.fixture()
        self.assertEqual(validate_settings_preview(preview, []), 1)
        for key, value in [
            ("today_focus_item_count", 13),
            ("shows_navigation_labels", 0),
            ("importance_star_style", "numeric"),
            ("preferred_maps_app", "unknown"),
        ]:
            changed = copy.deepcopy(preview)
            changed["preferences"]["payload"]["preferences"][key] = value
            with self.assertRaises(ContractError):
                validate_settings_preview(changed, [])
        preview["preferences"]["payload"]["account_id"] = "90000000-0000-4000-8000-000000000002"
        with self.assertRaises(ContractError):
            validate_settings_preview(preview, [])


    ################################################################################################
    # @fcn        test_unresolved_default_must_remain_explicit_review
    # @brief      Verify unresolved default must remain explicit review.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_unresolved_default_must_remain_explicit_review(self) -> None:

        from validate_native_preview import validate_settings_preview

        preview = self.fixture()
        preview.update(
            unresolved_default_list_id=999,
            issues=["default_list_owner_requires_review"],
            ready_for_binding=False,
        )
        self.assertEqual(validate_settings_preview(preview, []), 1)
        preview["issues"] = []
        preview["ready_for_binding"] = True
        with self.assertRaises(ContractError):
            validate_settings_preview(preview, [])


    ################################################################################################
    # @fcn        test_shortcuts_require_the_actual_list_owner
    # @brief      Verify shortcuts require the actual list owner.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_shortcuts_require_the_actual_list_owner(self) -> None:

        records = NativePreviewValidatorTests().content_records()
        collection = next(r for r in records if r["record_type"] == "collection")
        target = next(
            r
            for r in records
            if r["record_type"] == "list" and r["payload"]["collection_id"] == collection["id"]
        )
        shortcut = {
            "user_data_model_version": "1.0",
            "payload_schema_version": 1,
            "record_type": "today_shortcuts",
            "workspace_id": collection["workspace_id"],
            "id": "90000000-0000-4000-8000-000000000001",
            "payload": {"items": [{"collection_id": collection["id"], "list_id": target["id"]}]},
        }
        records.append(shortcut)
        self.assertEqual(validate_records(records), len(records))
        shortcut["payload"]["items"][0]["collection_id"] = "90000000-0000-4000-8000-000000000002"
        with self.assertRaises(ContractError):
            validate_records(records)


####################################################################################################
# @class      StudioPreviewTests (TestCase)
# @brief      Protect explicit global appearance gaps and canonical artwork references.
# @details    Run each case independently through unittest discovery.
#
# @section    Purpose
#      Model 1.0 native-preview independent checker regression coverage; synthetic files only.
#
# @return     (StudioPreviewTests) Test case for the selected method.
####################################################################################################
class StudioPreviewTests(unittest.TestCase):
    ################################################################################################
    # @fcn        fixture
    # @brief      Prepare synthetic inputs for studio preview.
    # @details    Build fresh test data so callers can vary individual fields independently.
    #
    # @return     (tuple[dict, list[dict]])
    ################################################################################################
    def fixture(self) -> tuple[dict, list[dict]]:

        artwork = load_json(CONTRACTS / "Fixtures/studio-artwork-definition.json")
        preview = {
            "format": "plenact.ios-studio-preview",
            "format_version": 1,
            "target_user_data_model_version": "1.0",
            "account_binding_pending": True,
            "studio_settings": None,
            "global_week_appearance": None,
            "artwork_ids": [artwork["id"]],
            "artwork_store_present": True,
            "issues": [],
            "canonical_mapping_complete": True,
        }
        return preview, [artwork]


    ################################################################################################
    # @fcn        test_artwork_membership_and_explicit_empty_source
    # @brief      Verify artwork membership and explicit empty source.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_artwork_membership_and_explicit_empty_source(self) -> None:

        from validate_native_preview import validate_studio_preview

        preview, records = self.fixture()
        self.assertEqual(validate_studio_preview(preview, records), [])
        preview["artwork_ids"] = []
        with self.assertRaises(ContractError):
            validate_studio_preview(preview, records)
        preview["artwork_store_present"] = False
        self.assertEqual(validate_studio_preview(preview, []), [])


    ################################################################################################
    # @fcn        test_studio_payload_and_account_boundary
    # @brief      Verify studio payload and account boundary.
    # @details    Exercise the case with Fixtures/studio-settings-definition.json.
    #
    # @return     (None)
    ################################################################################################
    def test_studio_payload_and_account_boundary(self) -> None:

        from validate_native_preview import validate_studio_preview

        preview, records = self.fixture()
        payload = copy.deepcopy(
            load_json(CONTRACTS / "Fixtures/studio-settings-definition.json")["payload"]
        )
        payload.pop("account_id")
        preview["studio_settings"] = {
            "id": "90000000-0000-4000-8000-000000000001",
            "payload": payload,
        }
        self.assertEqual(len(validate_studio_preview(preview, records)), 1)
        payload["palette"] = ["abcdef"]
        with self.assertRaises(ContractError):
            validate_studio_preview(preview, records)


    ################################################################################################
    # @fcn        test_global_theme_mapping_gap_cannot_be_hidden
    # @brief      Verify global theme mapping gap cannot be hidden.
    # @details    Exercise the case with Fixtures/complete-content-graph.json and
    #             content-types.schema.json.
    #
    # @return     (None)
    ################################################################################################
    def test_global_theme_mapping_gap_cannot_be_hidden(self) -> None:

        from validate_native_preview import validate_studio_preview

        preview, records = self.fixture()
        appearance = load_json(CONTRACTS / "Fixtures/complete-content-graph.json")["collections"][
            0
        ]["payload"]["board_appearance"]
        if appearance is None:
            appearance = {
                k: None
                for k in load_json(CONTRACTS / "content-types.schema.json")["$defs"][
                    "board_appearance"
                ]["required"]
            }
        preview["global_week_appearance"] = {
            "id": "90000000-0000-4000-8000-000000000001",
            "appearance": appearance,
        }
        with self.assertRaisesRegex(ContractError, "global_week_mapping_not_reported"):
            validate_studio_preview(preview, records)
        preview["issues"] = ["global_week_appearance_canonical_mapping_pending"]
        preview["canonical_mapping_complete"] = False
        self.assertEqual(len(validate_studio_preview(preview, records)), 1)


####################################################################################################
# @class      PlanningHistoryPreviewTests (TestCase)
# @brief      Check immutable reflection snapshots and explicit missing-reference boundaries.
# @details    Run each case independently through unittest discovery.
#
# @section    Purpose
#      Model 1.0 native-preview independent checker regression coverage; synthetic files only.
#
# @return     (PlanningHistoryPreviewTests) Test case for the selected method.
####################################################################################################
class PlanningHistoryPreviewTests(unittest.TestCase):
    ################################################################################################
    # @fcn        fixture
    # @brief      Prepare synthetic inputs for planning history preview.
    # @details    Build fresh test data so callers can vary individual fields independently.
    #
    # @return     (list[dict])
    ################################################################################################
    def fixture(self) -> list[dict]:

        records = CalendarTemplatePreviewTests().records()
        graph = load_json(CONTRACTS / "Fixtures/complete-planning-graph.json")
        for key in ("daily_plans", "weekly_reviews", "periodic_reviews", "review_rhythms"):
            records += graph[key]
        return records


    ################################################################################################
    # @fcn        test_planning_history_schema_and_relationships
    # @brief      Verify planning history schema and relationships.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_planning_history_schema_and_relationships(self) -> None:

        records = self.fixture()
        self.assertEqual(validate_records(records), len(records))
        daily = next(r for r in records if r["record_type"] == "daily_plan")
        daily["payload"]["priorities"][0]["card_id"] = "90000000-0000-4000-8000-000000000009"
        with self.assertRaises(ContractError):
            validate_records(records)


    ################################################################################################
    # @fcn        test_progress_and_historical_counts_are_not_normalized
    # @brief      Verify progress and historical counts are not normalized.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_progress_and_historical_counts_are_not_normalized(self) -> None:

        records = self.fixture()
        review = next(r for r in records if r["record_type"] == "periodic_review")
        review["payload"]["step"] = 3
        with self.assertRaises(ContractError):
            validate_records(records)
        records = self.fixture()
        review = next(r for r in records if r["record_type"] == "weekly_review")
        review["payload"]["start_date"] = "2026-02-30"
        with self.assertRaises(ContractError):
            validate_records(records)


    ################################################################################################
    # @fcn        test_empty_coverage_does_not_claim_actions_or_scheduling
    # @brief      Verify empty coverage does not claim actions or scheduling.
    # @details    Expect ContractError for the rejected input.
    #
    # @return     (None)
    ################################################################################################
    def test_empty_coverage_does_not_claim_actions_or_scheduling(self) -> None:

        from validate_native_preview import validate_planning_preview

        preview = {
            "format": "plenact.ios-planning-preview",
            "format_version": 1,
            "target_user_data_model_version": "1.0",
            "converted_source_stores": ["Plenact.DailyPlans.v1"],
            "source_store_versions": {"Plenact.DailyPlans.v1": 1},
            "planning_record_count": 0,
            "unavailable_reference_count": 0,
            "source_precision": [],
            "review_actions_executed": False,
            "notifications_scheduled": False,
        }
        self.assertEqual(validate_planning_preview(preview, []), 0)
        preview["review_actions_executed"] = True
        with self.assertRaises(ContractError):
            validate_planning_preview(preview, [])
