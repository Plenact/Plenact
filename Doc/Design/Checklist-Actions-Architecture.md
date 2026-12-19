# Checklist Actions Architecture

> **Data-model context — October 24, 2026:** The [current application/data plan](../Strategy/Architecture/Application-Data-Plan.md) supersedes older cloud, ownership and cross-device assumptions below. Model 1.0 is published for iOS/web/Windows; runtime synchronization remains unimplemented. Dated feature/design evidence below retains its original scope.

## Planning Rhythm integration — approved direction

The [five reviews](Planning-Rhythm.md) and [delivery plan](Planning-Rhythm-Delivery.md) must reuse canonical Card/Note and checklist identities. Reviewing a checklist does not create a second action store or implicitly complete its parent Card. Checklist completion and Card completion are different recorded facts

Review suggestions require explicit confirmation before editing actions. Preserve linked-card ownership, reduced Action Detail content, ordering, and source references through moves. A tutorial's Try it checklist is guidance and should not enter the automatic unfinished-task review queue

**Status:** Stable action persistence, linked-card navigation, reduced Action Detail editing, and seeded demonstrations are implemented. The checklist menu also supports numbered items and linked Steps.

## Product Model

Plenact uses three levels of planning information:

- **Lists organize** related activities and plans.
- **Cards describe activities** and hold their working context.
- **Checklist items express actions** needed to move an activity forward.

An action should remain simple by default and gain more structure only when the user asks for it.

## Action Types

1. **Standard action:** editable text and completion state, such as “Go do laundry.”
2. **Linked-card action:** references an existing Plenact card by stable card ID. Activating the item opens that card without copying or moving it.
3. **Action Detail:** owns a reduced detail record for an action that needs description, checklists, or comments but should not appear as an independent Board card.

The UI should default to a standard action. Linking a card or adding detail should be an explicit enhancement, not a required choice for every item.

## Implemented Foundation

`KanbanChecklistItem` now provides:

- A stable UUID independent of item position.
- Editable action text.
- Direct completion state.
- Explicit standard, linked-card, or Action Detail content.
- Codable and Hashable behavior for persistence and value updates.

`KanbanChecklist.items` stores item records instead of strings. The current checklist UI still uses its existing index-based callbacks through a computed `completedItemIndices` compatibility bridge. Editing text preserves item identity.

## Revision 0 Migration

Existing `Plenact.Board.v1` snapshots encode checklist items as `[String]` and completion as `completedItemIndices`. Custom decoding now:

1. Tries the current item-record format.
2. Falls back to the revision 0 string format.
3. Creates a repeatable UUID from the checklist identity and legacy item position.
4. Transfers each legacy completion index into the corresponding item's completion state.

New snapshots encode item records and no longer write `completedItemIndices`. The board storage key remains unchanged because the decoder accepts both representations.

The active `PlenactTests` target verifies nested legacy board decoding, deterministic migration IDs, arbitrary completion positions, earlier stable-item compatibility, rich action round trips, and seeded demonstration coverage.

## Starter Demonstrations

Every seeded non-divider card receives the following examples in its first checklist:

- One linked-card action targeting a valid card in the next Board list.
- A preparation Action Detail with description, two nested standard actions, and a comment.
- A review Action Detail with description, two nested standard actions, and a comment.

Divider cards remain structural and do not receive rich actions. These examples appear only when `SampleData` initializes a new board; existing persisted boards are not overwritten.

## Checklist styles and linked Steps

In a Card or Note, expand **Checklists**, then use the checklist’s **••• → Checklist style** menu.

- **Standard** is the default for existing and new checklists.
- **Numbered** adds a position beside each checkbox. Drag a row or use Move up and Move down. Hiding completed items preserves the original positions.
- **Steps** shows a connected sequence. Tap a simple step’s circle to toggle completion. Use its **•••** menu to convert it to a Card. **New Card** creates a separate Card in the parent’s list and saves the link with it. **Link existing** searches active Cards and Notes across Weeks and Library.

Tap a linked title to open its source. Return to the sequence using Back. **Part of** lists parent sequences in the linked item’s Checklists section. Linked Steps follow the target’s completion when it is completed or reopened. Check All only changes independent items. Unlink keeps a simple step. Remove step leaves the target intact.

Links use a collection or Week identity plus a local Card ID. The picker excludes the current item and its ancestors. Missing targets remain visible as unavailable. Native checklist storage omits the style for Standard. Portable migration still requires a compatible schema for additional fields.

## Linked-Card Rules

Current linked-card behavior follows these rules:

- Store the linked card's stable ID, not its title, list index, or copied content.
- Keep checklist completion independent from card completion by default.
- Resolve the current card at navigation time so moves and renames remain safe.
- Show a recoverable unavailable state when the target card has been deleted.
- Do not silently delete the checklist item or redirect to a different card.

## Action Detail Rules

Current Action Detail behavior follows these rules:

- The detail belongs to its checklist item and does not appear independently on the Board.
- The owning checklist item supplies the title; the sheet edits description, nested checklist completion, and comments.
- Seeded nested checklists contain standard actions only.
- Save writes the complete detail back to its owning item; Cancel discards local edits.

Remaining Action Detail work includes creation/conversion controls, nested checklist authoring, destructive-removal confirmation for populated details, and any explicit promotion to a full Board card.

## Accessibility and Cognitive Load

- Keep standard text actions visually quiet.
- Use a small text-supported indicator for linked or detailed actions.
- Keep the checkbox target separate from the title-navigation target.
- Provide visible alternatives to swipe and long-press actions.
- Announce unavailable links and action type through VoiceOver without relying on color alone.


## Links in Card and Note Descriptions

Select words in an editable Description and choose **Link…** in the text selection menu. In a Note, use the main writing area. A selection can span different text styles. Select text without photos.

- **Website** takes a complete HTTP or HTTPS address.
- **Existing Card or Note** searches active Week and Library items by title, list or collection. The current item is excluded.
- **Create Card from text** suggests the selected words as a title. Adjust the title if needed, then choose **Create and link**. The new Card and the link are saved together in the source list.

Tap linked text to see its destination. Open it, choose a replacement or use **Remove link** to keep the words and destination item intact. The internal actions require a live workspace. Completed and locked items keep their editing protections.

These references do not change Step progress, add checklist actions or copy completion status. The label is the writer’s wording. Renaming the destination or moving it between lists in the same collection leaves the reference intact. Moving it across collections or Weeks can require relinking. An unavailable destination never falls back to another collection with the same numeric ID.

### Storage and verification

The native `plenact-rich-v1:` representation adds an optional `destination` to each linked text run. It contains a web URL or `plenact-item://card/<collection UUID>/<local Card ID>`. The latter resolves in the active workspace. Plain text keeps the selected words. Older editors may discard this metadata when saving edits. The existing portable migration guard rejects unsupported run fields, including destinations.

For a quick check, link a bold phrase in a Note to a Card. Rename the Card, reopen the Note and follow the link. Remove it and verify that the phrase stays bold. Repeat beside a photo, then try creating a Card and canceling before confirmation. The source should stay unchanged on cancellation.
