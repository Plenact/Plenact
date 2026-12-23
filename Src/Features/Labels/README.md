Labels are reusable, categorized tags that can be attached to cards. The label catalog is shared across cards on this installation; removing a label from one card does not remove it from the library.

This is an implemented local feature. Labels are not synchronized between users or devices.

## Using Labels

1. Open a card and tap **Labels** in the **Details** section.
2. Browse the catalog by category. Tap a label to select or deselect it for the current card.
3. To add a label, use **Create label**, enter its name, choose an existing category or create a category, and select a color.
4. Tap **Create and add label** to add the new label to the current card.
5. Tap **Save** to save the card assignments and any new library entries. **Cancel** discards changes made in the sheet.

Selected labels appear as wrapping, readable chips beneath Card and Note headings, including when a Note’s information panel is closed. Tap a heading chip to open the existing label picker; locked items display their labels without allowing edits. Unlabeled items omit the row. When no labels are assigned, use Labels in Details. Board cards show up to three chips followed by a count when more labels are assigned.

## Sublabels

In Card labels, tap the plus beside a top-level label such as **Plenact**. Enter **Idea**, choose a color, tap **Add**, then **Save**. The sublabel inherits the category and starts with the parent color. It has its own checkmark. Selecting a child alone shows one chip, **Plenact.Idea**. To reuse it, tap that row under Plenact. Cancel discards the draft catalog and assignments.

Library → Labels, saved filters, Activity and Up for Brew include children when filtering by a parent. **Plenact** includes both **Plenact.Feature** and **Plenact.Idea**. Each item appears once per group. **Finance.Idea** remains independent. In the Library filter editor, set **Parent label** to create a child directly. Labels created there are saved immediately.

Each child stores a UUID, the full display name, and an optional parentID linking it to one top-level label. Membership is computed from IDs without adding extra assignments. Existing dotted labels remain independent. A name collision with a standalone label requires a different child name. Reusing a sibling name ignores case and keeps its existing identity and color.

Native catalog backups preserve parentID. The portable v1 label schema only carries the full name, category and color. Migration preview counts pending sublabels and keeps the label store marked for later conversion to prevent loss of the hierarchy.

## Design Model

- `KanbanLabelCategory` represents a reusable category with a stable ID and display name.
- `KanbanLabel` represents a reusable label with a stable ID, name, category ID, and palette color.
- `LabelLibrary` owns the category and label definitions shared by all cards.
- `KanbanCard.labelIDs` stores the ordered IDs of labels assigned to that card. Cards refer to label definitions by ID rather than copying label names or colors.
- `KanbanLabelColor` stores a preset name or a custom `#RRGGBB` string. Choose **Color → Custom color…** when creating a label or sublabel. The v1 migration preview shows the nearest preset and counts custom colors in `pending_custom_label_color_count`. The original catalog stays pending with exact colors intact.

[`LabelModels.swift`](LabelModels.swift) owns these models and persistence. [`CardLabelsSheet.swift`](CardLabelsSheet.swift) implements label browsing, creation, category selection, and assignment UI.

Starter categories include Work, Home, Finance, Health & Fitness, Leisure, and Casual, with common starter labels in each. Sample cards receive deterministic starter-label assignments; divider rows do not receive labels.

## Persistence and Scope

`LabelLibraryStore` encodes the catalog to local `UserDefaults`, and `KanbanBoardPersistence` stores the board, including each card's label IDs, as JSON. The catalog and assignments therefore survive app restarts on this installation, but are not synced between users or devices.

Users can create labels and categories and select colors from the built-in palette. Renaming or deleting existing label definitions and automatically recommended labels are not implemented yet.

## For Developers

Treat label IDs as persisted references. Removing or changing a label definition without migration can leave card assignments unresolved. Keep palette values Codable and backward-compatible, and preserve Cancel/Save semantics in the assignment sheet.

## Product and Privacy Boundary

Labels organize local board content. They do not imply account membership, access control, secure classification, team sharing, or cloud synchronization. Avoid using labels as a substitute for an explicit private/shared ownership model if collaboration is added later.

Built-in demo Lists, Boards, mixed templates, routines and full-month examples receive a relevant starter label when an item has no authored assignment. Existing assignments are retained, dividers are skipped, and this factory-only preparation does not rewrite saved user content or custom templates
