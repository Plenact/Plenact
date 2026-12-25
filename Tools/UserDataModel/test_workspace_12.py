# ==================================================================================================
#  Plenact | test_workspace_12.py
#  Purpose : Check the shared Plenact 1.2 workspace contract.
#  License : Proprietary unless otherwise specified in the repository
#  Author  : Plenact
#  Created : 2026-12-24
#  Last Rev: 2026-12-24
# ==================================================================================================
"""Check the shared Plenact 1.2 workspace contract."""

from __future__ import annotations

# ==================================================================================================
# Imports & Globals
# ==================================================================================================
import unittest
from copy import deepcopy

from jsonschema import Draft202012Validator

from audit_12 import IOS, MODEL, WINDOWS, windows_fields
from workspace_12 import ROOT, ContractError, load_json, require_capability, validate


####################################################################################################
# @class      WorkspaceTests
# @brief      Exercise working model 1.2.
# @details    Use synthetic client data only.
#
# @section    Purpose Check the shared Plenact 1.2 workspace contract.
#
# @return     (WorkspaceTests)
####################################################################################################
class WorkspaceTests(unittest.TestCase):
    ################################################################################################
    # @fcn        setUp
    # @brief      Read a fresh workspace.
    # @details    Keep test mutations independent.
    #
    # @return     (None)
    ################################################################################################
    def setUp(self) -> None:
        self.value = load_json(ROOT / "Fixtures/complete-workspace.json")
        self.groups = self.value["extensions"]
        self.card = self.groups["cards"][0]


    ################################################################################################
    # @fcn        test_shared_files
    # @brief      Check the shared definition.
    # @details    Fail on different fixture or schema bytes in a combined checkout.
    #
    # @return     (None)
    ################################################################################################
    def test_shared_files(self) -> None:
        shared = IOS.parent / MODEL.relative_to(IOS) / "Contracts/1.2"
        if not shared.parent.exists():
            self.skipTest("Standalone iOS checkout")
        for path in ROOT.rglob("*.json"):
            self.assertEqual(path.read_bytes(), (shared / path.relative_to(ROOT)).read_bytes())


    ################################################################################################
    # @fcn        test_desktop_inventory
    # @brief      Check the desktop inventory.
    # @details    Flag native field drift independently of JSON parsing.
    #
    # @return     (None)
    ################################################################################################
    def test_desktop_inventory(self) -> None:
        if not WINDOWS.exists():
            self.skipTest("Standalone iOS checkout")
        self.assertEqual(windows_fields(), load_json(ROOT / "source-index.json")["windows"])


    ################################################################################################
    # @fcn        test_registry
    # @brief      Validate the composite.
    # @details    Account for all extension groups and preserve explicit false.
    #
    # @return     (None)
    ################################################################################################
    def test_registry(self) -> None:
        validate(self.value)
        self.assertEqual(set(self.groups), set(load_json(ROOT / "registry.json")["groups"]))
        self.assertIs(self.groups["settings"]["week_list_counts"], False)
        self.assertEqual(self.groups["reminder_history"][0]["responses"][0]["action"], "opened")
        self.assertEqual(self.card["outcome"], "missed")


    ################################################################################################
    # @fcn        test_capabilities
    # @brief      Check version negotiation.
    # @details    Refuse legacy writes and unknown readers.
    #
    # @return     (None)
    ################################################################################################
    def test_capabilities(self) -> None:
        require_capability(["1.2"])
        require_capability(["1.2"], ["1.2"])
        for versions in [(["1.0"], None), (["1.2"], []), (["1.2"], ["1.1"])]:
            with self.assertRaises(ContractError):
                require_capability(*versions)


    ################################################################################################
    # @fcn        test_expected_window
    # @brief      Exercise delivery windows.
    # @details    Require two ordered timestamps after relocation.
    #
    # @return     (None)
    ################################################################################################
    def test_expected_window(self) -> None:
        self.card["expected_window"] = True
        with self.assertRaises(ContractError):
            validate(self.value)
        payload = self.value["base_workspace"]["base_workspace"]["planning"]["content"]["cards"][0]["payload"]
        payload["due_kind"] = "date_and_time"
        payload["due"] = dict(payload["start"], local_date_time="2026-10-24T08:00:00.000",
                              utc_instant="2026-10-24T13:00:00.000Z")
        validate(self.value)
        payload["due"] = payload["start"]
        with self.assertRaises(ContractError):
            validate(self.value)


    ################################################################################################
    # @fcn        test_corruptions
    # @brief      Reject lossy handoffs.
    # @details    Mutate one valid value at a time and restore it after each check.
    #
    # @return     (None)
    ################################################################################################
    def test_corruptions(self) -> None:
        foreign = "ffffffff-ffff-4fff-bfff-ffffffffffff"
        recurrence = self.card["reminder"]["recurrence"]
        entry = self.groups["reminder_history"][0]
        label = self.groups["labels"][0]
        view = self.groups["windows"]["boards"][0]["views"][0]
        for item, field, invalid in [
            (self.value, "workspace_id", foreign),
            (self.value, "user_data_model_version", "1.1"),
            (self.groups, "cards", [self.card, deepcopy(self.card)]),
            (self.card, "outcome", "completed"),
            (self.card, "card_id", foreign),
            (label, "parent_id", label["label_id"]),
            (recurrence, "times", [1440]),
            (recurrence, "times", []),
            (recurrence, "times", [420, 420]),
            (recurrence, "response_id", None),
            (entry, "responses", entry["responses"] * 2),
            (self.groups, "reminder_history", [entry, entry]),
            (view, "list_ids", [foreign]),
            (self.groups["inspirations"]["items"][0], "media_asset_id", foreign),
        ]:
            with self.subTest(field=field):
                saved = item[field]
                item[field] = invalid
                with self.assertRaises(ContractError):
                    validate(self.value)
                item[field] = saved


    ################################################################################################
    # @fcn        test_closed_settings
    # @brief      Exclude local alarms.
    # @details    Also reject partial documents missing an entire group.
    #
    # @return     (None)
    ################################################################################################
    def test_closed_settings(self) -> None:
        self.groups["settings"]["alarm_signatures"] = []
        with self.assertRaises(ContractError):
            validate(self.value)
        del self.groups["settings"]
        with self.assertRaises(ContractError):
            validate(self.value)


    ################################################################################################
    # @fcn        test_private_settings
    # @brief      Exercise platform preferences.
    # @details    Keep private choices outside the shared envelope.
    #
    # @return     (None)
    ################################################################################################
    def test_private_settings(self) -> None:
        schema = load_json(ROOT / "device-settings.schema.json")
        Draft202012Validator.check_schema(schema)
        check = Draft202012Validator(schema)
        ios = dict(platform="ios", comfort_mode=True, reading_size=13, creation_precision="Off")
        desktop = dict(platform="windows", my_day_height_ratio=0.85, selected_board_id=None)
        for local in [ios, desktop]:
            check.validate(local)
            self.groups["settings"].update(local)
            with self.assertRaises(ContractError):
                validate(self.value)
            for key in local:
                del self.groups["settings"][key]
        self.assertFalse(check.is_valid(dict(ios, reading_size=14)))
        self.assertFalse(check.is_valid(dict(desktop, my_day_height_ratio=1)))


    ################################################################################################
    # @fcn        test_strike_link
    # @brief      Resolve a linked objective.
    # @details    Reject an unknown Card without an unavailable reference.
    #
    # @return     (None)
    ################################################################################################
    def test_strike_link(self) -> None:
        link = dict(card_id=self.card["card_id"], collection_id=self.groups["windows"]["boards"][0]["collection_id"],
                    title="Walk", location="Park", source_created_at_utc=None)
        self.groups["strike_plans"][0]["objectives"][0]["link"] = link
        validate(self.value)
        link["card_id"] = "ffffffff-ffff-4fff-bfff-ffffffffffff"
        with self.assertRaises(ContractError):
            validate(self.value)


    ################################################################################################
    # @fcn        test_field_routes
    # @brief      Check field destinations against the schema.
    # @details    Require an explicit route for every addition to a baseline type.
    #
    # @return     (None)
    ################################################################################################
    def test_field_routes(self) -> None:
        inventory = load_json(ROOT / "source-index.json")
        definitions = load_json(ROOT / "workspace-export.schema.json")["$defs"]
        groups = load_json(ROOT / "registry.json")["groups"]
        for name, record in inventory["ios"].items():
            routes = record.get("routes", {})
            self.assertEqual(set(record.get("added", [])), set(routes), name)
            for route in routes.values():
                if route in {"base_label_color", "recovery_local"}:
                    continue
                group, *fields = route.split(".")
                schema = definitions[groups[group].split("/")[-1]]
                for field in fields:
                    if "$ref" in schema:
                        schema = definitions[schema["$ref"].split("/")[-1]]
                    self.assertIn(field, schema["properties"], route)
                    schema = schema["properties"][field]
                    if "items" in schema:
                        schema = schema["items"]
