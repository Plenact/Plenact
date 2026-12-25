# ==================================================================================================
#  Plenact | workspace_12.py
#  Purpose : Validate the working Model 1.2 private workspace interchange without writing user data.
#  License : Proprietary unless otherwise specified in the repository
#  Author  : Plenact
#  Created : 2026-12-24
#  Last Rev: 2026-12-24
# ==================================================================================================
"""Validate the working Model 1.2 private workspace interchange without writing user data."""

from __future__ import annotations

# ==================================================================================================
# Imports & Globals
# ==================================================================================================
import argparse
import json
import sys
from calendar import monthrange
from datetime import date
from pathlib import Path
from urllib.parse import urlsplit
from typing import Any, Iterable, Optional

from jsonschema import Draft202012Validator, FormatChecker
from appearance_contract import CONTRACTS_11, registry, validate_workspace
from validate_contract import (
    MAX_JSON_BYTES, ContractError, finite_float, load_json, reject_constant, unique_object, validate_date,
)

ROOT = CONTRACTS_11.parent / "1.2"
SCHEMA = load_json(ROOT / "workspace-export.schema.json")
CHECK = Draft202012Validator(SCHEMA, registry=registry(), format_checker=FormatChecker())


####################################################################################################
# @fcn        require
# @brief      Reject inconsistent records.
# @details    Keep private field values out of diagnostics.
#
# @param[in]  condition  Invariant to enforce.
# @param[in]  reason     Stable failure code.
#
# @return     (None)
####################################################################################################
def require(condition: Any, reason: str) -> None:
    if not condition:
        raise ContractError(reason)


####################################################################################################
# @fcn        index
# @brief      Index scoped records.
# @details    Reject duplicates before constructing lookup tables.
#
# @param[in]  rows  Ordered entries.
# @param[in]  key   Identity field.
#
# @return     (dict)
####################################################################################################
def index(rows: list, key: str = "id") -> dict:
    result = {row[key]: row for row in rows}
    require(len(result) == len(rows), "duplicate_" + key)
    return result


####################################################################################################
# @fcn        check_schedule
# @brief      Check both schedule endpoints.
# @details    Resolve relative windows against their saved anchors.
#
# @param[in]  item    Current item extension.
# @param[in]  start   Exact start endpoint.
# @param[in]  finish  Exact finish endpoint.
#
# @return     (None)
####################################################################################################
def check_schedule(item: dict, start: Any, finish: Any) -> None:
    if item["expected_window"]:
        require(start and finish and start["kind"] == finish["kind"] == "date_and_time"
                and start["utc_instant"] < finish["utc_instant"], "invalid_expected_window")
    for key, exact in (("start_intent", start), ("finish_intent", finish)):
        intent = item[key]
        if exact:
            validate_date(exact)
        if not intent:
            continue
        require(not (intent["period"] and exact and exact["kind"] != "date"), "period_with_time")
        when = intent["when"]
        if not when:
            continue
        require(exact is None, "two_timings_on_one_endpoint")
        if when["kind"] == "open":
            continue
        day = date.fromisoformat(when["anchor"])
        offsets = ((date.fromisoformat(when["start"]) - day).days,
                   (date.fromisoformat(when["end"]) - day).days)
        sunday = 6 - day.weekday()
        ranges = {"later_today": [(0, 0)], "tomorrow": [(1, 1)],
                  "this_week": [(0, i) for i in range(7)],
                  "next_week": [(i, i + 6) for i in range(1, 8)],
                  "this_weekend": [(max(0, sunday - 1), sunday)],
                  "this_month": [(0, monthrange(day.year, day.month)[1] - day.day)]}
        require(offsets in ranges[when["expression"]], "invalid_window_bounds")


####################################################################################################
# @fcn        check_card
# @brief      Check a Card or Note against its retained base.
# @details    Preserve independent completion and inactivity.
#
# @param[in]  item  Current item extension.
# @param[in]  card  Retained base Card payload.
#
# @return     (None)
####################################################################################################
def check_card(item: dict, card: dict) -> None:
    require((item["outcome"] == "completed") == card["completed"], "completion_mismatch")
    index(item["completion_events"])
    if item["metadata"]:
        index(item["metadata"]["fields"])
    for group, key, source in (("checklists", "checklist_id", "checklists"),
                               ("history_contexts", "edit_id", "edit_history")):
        require(index(item[group], key).keys() <= index(card[source] or []).keys(), "foreign_" + key)
    check_schedule(item, card["start"], card["due"])
    origin = item["routine_origin"]
    if origin:
        check_schedule(origin, origin["start"], origin["finish"])
    r = (item["reminder"] or {}).get("recurrence")
    if r:
        for occurrence in r["completed"]:
            date.fromisoformat(occurrence.split(" ")[0])
        require((r["end"] or r["start"]) >= r["start"] and r["first"] <= r["last"]
                and (r["frequency"] != "times" or r["times"])
                and (not r["records_responses"] or r["response_id"]), "invalid_recurrence")


####################################################################################################
# @fcn        check_desktop
# @brief      Verify Windows board views.
# @details    A view can select only lists belonging to its own Board.
#
# @param[in]  desktop      Windows workspace settings.
# @param[in]  collections  Base collection index.
# @param[in]  lists        Base list index.
#
# @return     (None)
####################################################################################################
def check_desktop(desktop: dict, collections: dict, lists: dict) -> None:
    for owner, board in index(desktop["boards"], "collection_id").items():
        require(owner in collections, "unknown_desktop_board")
        allowed = set(collections[owner]["payload"]["list_ids"])
        for view in index(board["views"]).values():
            require(set(view["list_ids"]) <= allowed, "foreign_view_list")
    require(set(desktop["list_template_ids"]) <= lists.keys(), "unknown_list_template")
    index(desktop["activity"])
    require(len(index(desktop["daily_appearance"]["moods"], "start_minute")) == 4, "invalid_moods")


####################################################################################################
# @fcn        validate
# @brief      Validate a complete private workspace offline.
# @details    Run inherited gates before testing additional relationships.
#
# @param[in]  value  Complete composite workspace.
#
# @return     (None)
####################################################################################################
def validate(value: dict) -> None:
    error = next(CHECK.iter_errors(value), None)
    if error:
        raise ContractError("model_1_2_schema_error:" + "/".join(map(str, error.absolute_path)))
    composite = value["base_workspace"]
    validate_workspace(composite)
    base = composite["base_workspace"]
    require(value["workspace_id"] == base["workspace"]["id"], "workspace_mismatch")
    planning = base["planning"]
    content = planning["content"]
    cards = index(content["cards"])
    lists = index(content["lists"])
    collections = index(content["collections"])
    assets = index(planning["assets"])
    labels = index(base["labels"])
    ext = value["extensions"]
    series = set()
    for identifier, item in index(ext["cards"], "card_id").items():
        require(identifier in cards, "unknown_card")
        check_card(item, cards[identifier]["payload"])
        recurrence = (item["reminder"] or {}).get("recurrence")
        if recurrence and recurrence["response_id"]:
            require(recurrence["response_id"] not in series, "duplicate_response_series")
            series.add(recurrence["response_id"])
    attachments = {a["id"]: c["id"] for c in cards.values() for a in c["payload"]["attachments"] or []}
    require(index(ext["media"], "attachment_id").keys() <= attachments.keys(), "unknown_attachment")
    icons = index(ext["custom_icons"])
    for icon in icons.values():
        require(icon["asset_id"] in assets, "unknown_icon_asset")
    for owner, look in index(ext["appearances"], "owner_id").items():
        require(owner in cards or owner in lists or owner in collections or owner == value["workspace_id"],
                "unknown_appearance_owner")
        require(look["custom_icon_id"] is None or look["custom_icon_id"] in icons, "unknown_icon")
        if look["section_header"]:
            require(owner in cards and cards[owner]["payload"]["is_divider"], "header_without_divider")
        if look["header_photo"]:
            require(attachments.get(look["header_photo"]["attachment_id"]) == owner, "foreign_header_photo")
    parents = index(ext["labels"], "label_id")
    for identifier, label in parents.items():
        parent = label["parent_id"]
        require(identifier in labels and (parent is None or
                parent in labels and parent != identifier and not parents.get(parent, {}).get("parent_id")
                and labels[parent]["payload"]["category_id"] == labels[identifier]["payload"]["category_id"]),
                "invalid_sublabel")
    for saved in index(ext["saved_filters"]).values():
        require(set(saved["label_ids"]) <= labels.keys(), "unknown_filter_label")
    for identifier, profile in index(ext["profiles"], "profile_id").items():
        require(identifier in index(base["profiles"]), "unknown_profile")
        index(profile["saved_places"])
    missing_cards = {ref["payload"]["target_id"] for ref in base["unavailable_references"]
                     if ref["payload"]["target_type"] == "card"}
    for day in index(ext["strike_plans"], "day").values():
        for objective in index(day["objectives"]).values():
            link = objective["link"]
            if link:
                require(link["card_id"] in cards or link["card_id"] in missing_cards, "unknown_strike_card")
            if link and link["card_id"] in cards:
                card = cards[link["card_id"]]["payload"]
                require(lists[card["list_id"]]["payload"]["collection_id"] == link["collection_id"],
                        "strike_link_owner_mismatch")
    library = ext["inspirations"]
    if library:
        items = index(library["items"])
        for moment in index(library["moments"]).values():
            require(moment["item_id"] in items, "unknown_inspiration")
        for item in items.values():
            if item["link"]:
                url = urlsplit(item["link"])
                require(url.scheme in ("http", "https") and url.hostname, "invalid_inspiration_link")
            require(item["media_asset_id"] is None or item["media_asset_id"] in assets, "unknown_inspiration_asset")
    if ext["reflections"]:
        index(ext["reflections"]["entries"])
    history = ext["reminder_history"]
    require(len({(r["series_id"], r["anchor_utc"]) for r in history}) == len(history), "duplicate_occurrence")
    for row in history:
        require(len({(r["time_utc"], r["action"], r["follow_up"]) for r in row["responses"]})
                == len(row["responses"]), "duplicate_response")
    templates = index(planning["templates"])
    for revision in index(ext["template_revisions"]).values():
        require(revision["snapshot_template_id"] in templates, "missing_revision_snapshot")
    require(index(ext["routine_responses"], "review_id").keys() <= index(planning["weekly_reviews"]).keys(),
            "unknown_weekly_review")
    decisions = {d["id"] for plan in planning["daily_plans"]
                 for d in (plan["payload"]["evening_review"] or {}).get("decisions", [])}
    decisions.update(d["id"] for review in planning["weekly_reviews"] for d in review["payload"]["decisions"])
    for decision in index(ext["review_decisions"], "decision_id").values():
        require(decision["decision_id"] in decisions, "unknown_review_decision")
        require((decision["action"] == "date") == bool(decision["date"]), "invalid_review_date")
    rich = ext["rich_content"]
    require(len({(e["owner_id"], e["field"]) for e in rich}) == len(rich), "duplicate_rich_content")
    for body in rich:
        require(body["owner_id"] in cards or body["owner_id"] in lists or body["owner_id"] in collections,
                "unknown_text_owner")
        for run in body["runs"]:
            require(run["image_asset_id"] is None or run["image_asset_id"] in assets, "unknown_inline_asset")
    if ext["windows"]:
        check_desktop(ext["windows"], collections, lists)


####################################################################################################
# @fcn        require_capability
# @brief      Require explicit composite support.
# @details    Reject an older writer even when it can read the base.
#
# @param[in]  read   Readable versions.
# @param[in]  write  Writable versions, if editing.
#
# @return     (None)
####################################################################################################
def require_capability(read: Iterable[str], write: Optional[Iterable[str]] = None) -> None:
    require("1.2" in read and (write is None or "1.2" in write), "model_1_2_capability_required")


if __name__ == "__main__":
    # Private validator subprocess mode. Never echo workspace contents or validation paths.
    if sys.argv[1:] == ["workspace-12"]:
        try:
            raw = sys.stdin.buffer.read(MAX_JSON_BYTES + 1)
            require(len(raw) <= MAX_JSON_BYTES, "input_too_large")
            validate(json.loads(raw.decode("utf-8"), object_pairs_hook=unique_object,
                                parse_constant=reject_constant, parse_float=finite_float))
        except (ValueError, KeyError, TypeError, RecursionError):
            print('{"valid":false,"category":"validation_failed"}')
            sys.exit(2)
        print('{"valid":true}')
        sys.exit(0)

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("workspace", type=Path, nargs="?", default=ROOT / "Fixtures/complete-workspace.json")
    try:
        Draft202012Validator.check_schema(SCHEMA)
        validate(load_json(parser.parse_args().workspace))
    except (ValueError, OSError, KeyError) as error:
        parser.exit(1, "Workspace rejected (" + type(error).__name__ + ").\n")
    print("Valid Plenact 1.2 working workspace. No data written.")
