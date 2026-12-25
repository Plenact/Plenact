# ==================================================================================================
#  Plenact | audit_12.py
#  Purpose : Compare Swift and Windows source inventories with the working Model 1.2 contract.
#  License : Proprietary unless otherwise specified in the repository
#  Author  : Plenact
#  Created : 2026-12-24
#  Last Rev: 2026-12-24
# ==================================================================================================
"""Compare Swift and Windows source inventories with the working Model 1.2 contract."""

from __future__ import annotations

# ==================================================================================================
# Imports & Globals
# ==================================================================================================
import argparse
import json
import re
from pathlib import Path

IOS = Path(__file__).resolve().parents[2]
MODEL = IOS / "Doc/Strategy/Architecture/User-Data-Model"
CONTRACT = MODEL / "Contracts/1.2"
WINDOWS = IOS.parent / "PlenactWin/App"
TARGETS = {
    "cards": "KanbanCard CardMetadata CardOutcome ItemCompletionEvent CompletionHistoryPayload CardHistoryAuthor CardHistoryOrigin CardHistoryContext CardEditRecord KanbanChecklist CardSectionLayout PlenactSchedule PlanRecurrence PlanItemReminder RoutineOrigin",
    "labels": "KanbanLabel KanbanLabelColor",
    "appearances": "ItemAppearance CardHeaderPhoto ItemBannerStyle InactiveCardStyle CollectionBackgroundPreset PersonalCollectionIcon",
    "custom_icons": "CustomItemIcon",
    "rich_content": "PlanRichText",
    "profiles": "LocalProfile ProfilePersonalDirection SavedPlace",
    "media": "KanbanAttachmentKind ExampleCoverImage",
    "reminder_history": "ReminderJournal",
    "settings": "LocalProfilePreferences StrikeSettings PlanReminderPreferences",
    "inspirations": "Inspiration InspirationRhythm InspirationLibrary",
    "reflections": "PersonalReflectionEntry PersonalReflectionDocument",
    "strike_plans": "StrikeBook StrikeObjective",
    "saved_filters": "LibrarySavedFilter LibrarySavedFilterDocument",
    "template_revisions": "PlanningTemplateRevision PlanningRoutineLibrary",
    "routine_responses": "WeeklyReviewRecord RoutineResponse",
    "review_decisions": "DailyReviewAction",
    "device_local": "FirstRunSetup GuidedRoutineDraft RoutineShape DayListHistoryStore InspirationEntry PlanReminderEvent PlanReminderTarget",
    "development_only": "DevelopmentSavedPlaces",
    "migration_local": "MigrationContentDates MigrationSourceIdentity MigrationIdentityEntry MigrationIdentityJournal",
}
# Explicit routes for additions to existing 1.0 records. Paths are relative to extensions.
ADDITIONS = {
    "CardEditRecord": {"context": "cards.history_contexts"},
    "CardSectionLayout": {"hidesCover": "cards.hides_cover"},
    "ItemAppearance": {
        "bannerStyle": "appearances.banner_style", "customIcon": "appearances.custom_icon_id",
        "headerPhoto": "appearances.header_photo", "inactiveStyle": "appearances.inactive_style",
        "sectionColor": "appearances.section_color", "sectionHeader": "appearances.section_header",
        "showsChecklistCompletedCount": "appearances.shows_checklist_completed_count",
        "showsSectionTitle": "appearances.shows_section_title",
    },
    "KanbanCard": {
        "completionEvents": "cards.completion_events", "decision": "cards.outcome",
        "finishSchedule": "cards.finish_intent", "startSchedule": "cards.start_intent",
        "inactive": "cards.inactive", "locationOptions": "cards.location_options", "metadata": "cards.metadata",
        "missedNote": "cards.outcome_note", "planReminder": "cards.reminder",
        "routineOrigin": "cards.routine_origin", "todayFocusTitle": "cards.today_focus_title",
    },
    "KanbanChecklist": {"showsCompletedCount": "cards.checklists.shows_completed_count",
                        "style": "cards.checklists.style", "subtitle": "cards.checklists.subtitle"},
    "KanbanLabel": {"parentID": "labels.parent_id"},
    "KanbanLabelColor": {"rawValue": "base_label_color", "rgb": "labels.rgb"},
    "KanbanList": {"retiredCardIDs": "recovery_local"},
    "PersonalCollection": {"emptyBoardRetiredIDs": "recovery_local"},
    "LocalProfile": {"personalDirection": "profiles.direction", "savedPlaces": "profiles.saved_places"},
    "LocalProfilePreferences": {"showsChecklistCompletedCount": "settings.shows_checklist_completed_count"},
    "PlanRichText.Run": {"destination": "rich_content.runs.destination",
                         "imageAlignment": "rich_content.runs.image_alignment",
                         "imageFileName": "rich_content.runs.image_asset_id", "imageWidth": "rich_content.runs.image_width"},
    "PlanningRoutineLibrary": {"revisions": "template_revisions"},
    "WeeklyReviewRecord": {"routineResponse": "routine_responses"},
}
STORES = {
    "settings": "ActivityPreviewCount Cards.expandSectionsOnAdd CompletedCards.appearance.v1 CompletedCards.hidden.v1 CompletedCards.hideEmptySections CompletedCards.useInactiveStyle.v1 CompletedDayLists.hidden.v1 ConfirmMovesBetweenLists DayAddButton.style.v1 InactiveCards.style.v1 ListCounts.boards ListCounts.week Metadata.ShowInNew NewCardLayout.v1 PlanReminders.v1 StrikeSettings.v1 Today.ReturnDelay",
    "saved_filters": "LibrarySavedFilters.v1",
    "strike_plans": "StrikePlans.v1",
    "reflections": "PersonalReflections.v1",
    "custom_icons": "CustomItemIcons.v1",
    "device_local": "ActivitySavedOrder.v1 BoardViewport. ComfortMode.v1 CompletedItems.hidden.v1. DayListHistory.v1 FirstRun.v1 InactiveCards.fold.v1. Metadata.CreationPrecision NoteBackground.Next.v1 PlanAlarmSignatures.v1 PlanReminderSnoozes.v1 PriorityPicker.RoutineExpanded ReadingSize.v1 TodayFocus.CelebratedDay.v1 TodayFocus.didRevealDelete.v1 WeekBuilderDraft.v1",
    "operational": "DisplaySettingsRestored Inspiration.invitation ListSwipeActionsShouldReset LocalProfilePlacesChanged NextRecommendations PlanReminderContentChanged",
    "recovery_local": "ExampleCardLocations.Applied.v4 ExampleCardLocations.Backup.v4 ExampleCardLocations.Pending.v4"
}


####################################################################################################
# @fcn        windows_fields
# @brief      Inventory Windows native values.
# @details    Inspect the two plain value headers without executing desktop code.
#
# @return     (dict)
####################################################################################################
def windows_fields() -> dict:
    result = {}
    for path in [WINDOWS / "Workspace/DemoWorkspace.h", WINDOWS / "Presentation/DailyMoods.h"]:
        source = re.sub(r"/\*.*?\*/|//[^\n]*", "", path.read_text(), flags=re.S)
        for name, body in re.findall(r"^    struct (\w+)\s*\{(.*?)^    \};", source, re.M | re.S):
            fields = []
            for declaration in body.split(";"):
                head = declaration.replace("{}", "").split("{")[0].strip()
                if head and "(" not in head:
                    fields.extend(re.findall(r"\b(\w+)\s*(?=,|$)", re.sub(r"<[^>]+>", "", head)))
            result[name] = fields
    return result


####################################################################################################
# @fcn        catalogue
# @brief      Map SwiftSyntax declarations against the frozen release.
# @details    Require an explicit destination for new model families.
#
# @param[in]  inventory  SwiftSyntax source inventory.
#
# @return     (dict)
####################################################################################################
def catalogue(inventory: list) -> dict:
    old = json.loads((MODEL / "Source-Coverage.json").read_text())
    previous = {m["source_type"]: m for m in old["models"]}
    destinations = {n: group for group, names in TARGETS.items() for n in names.split()}
    types = {}
    for source in inventory:
        for item in source["models"]:
            name = item["name"]
            baseline = previous.get(name, {})
            target = destinations.get(name.split(".")[0], baseline.get("scope"))
            if not target or name in types:
                raise ValueError("Review Swift type " + name)
            fields = [x["name"] for x in item["fields"]]
            prior = {x["source_field"] for x in baseline.get("fields", [])}
            record = dict(file=source["file"], disposition=target, fields=fields, cases=item["cases"])
            record["declarations"] = [" ".join(x["declaration"].split()) for x in item["fields"]]
            if baseline:
                routes = ADDITIONS.get(name, {})
                if set(fields) - prior != set(routes):
                    raise ValueError("Review new fields for " + name)
                record["routes"] = routes
                record.update(added=sorted(set(fields) - prior), removed=sorted(prior - set(fields)))
            types[name] = record
    prior_keys = {k["key_or_prefix"]: k["scope"] for k in old["storage_keys"]}
    prior_keys.update({"Plenact." + key: group for group, names in STORES.items() for key in names.split()})
    keys = {s for f in inventory for s in f["key_segments"] if re.fullmatch(r"Plenact\.[.\w]+", s)}
    unknown = keys - prior_keys.keys()
    if unknown:
        raise ValueError("Review preference keys " + str(sorted(unknown)))
    return dict(ios=types, key_segments={k: prior_keys[k] for k in sorted(keys)}, windows=windows_fields())


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("inventory", type=Path)
    parser.add_argument("--write", action="store_true")
    args = parser.parse_args()
    result = catalogue(json.loads(args.inventory.read_text()))
    path = CONTRACT / "source-index.json"
    if args.write:
        path.write_text(json.dumps(result, ensure_ascii=False, sort_keys=True, indent=2) + "\n")
    elif json.loads(path.read_text()) != result:
        parser.exit(1, "Model drift. Review source-index.json before accepting the new inventory.\n")
    print(len(result["ios"]), "Swift types,", sum(len(m["fields"]) for m in result["ios"].values()),
          "stored fields,", len(result["windows"]), "Windows types.")
