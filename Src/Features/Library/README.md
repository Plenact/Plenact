# Library browsing and saved filters

The Library title/icon opens its browse menu. My filters adds named, label-based live views alongside All, Lists, Boards, Labels, Examples, Templates and Help

Create a filter from that menu, give it a unique name, select one or more labels, choose Cards / Notes / both, and choose Any selected label or Every selected label. Save selects the new filter; Done returns from management to its results. The Library search field narrows those results by item title, subtitle/body, or owning List/collection. Matching includes active saved Weeks and Library Lists/Boards, including completed items, while excluding archived owners/lists and dividers

Each result shows its owning collection and List and opens that canonical Card or Note. The Library container retains presentation state outside the lazy result rows, so opening stays available without a header row. No source content is moved, copied, or deleted. Stable label IDs retain membership after renaming. Missing labels are explicitly flagged; stale label assignments do not match an unavailable catalog label, and an Every rule is never silently relaxed

Manage filters edits saved rules, uses Edit/drag to reorder, and confirms removal of a shortcut only. Editing has an isolated draft with Save/Cancel and unsaved-writing dismissal protection. Definitions use `Plenact.LibrarySavedFilters.v1`, stable UUIDs, creation/update dates, and an ordered array. Checked saves reject conflicting, duplicate-name, invalid, corrupt, or unsupported data without resetting it. Merely opening or searching does not write

In Up for Brew, tap the teapot beside the title to choose All, one of the six Brew labels, or a saved Library filter. The subtitle shows the current selection. The title still toggles the List guide. All clears the filter and respects the List’s completed-item setting.

My Filters shares definitions with Library. Creating, editing, reordering or removing a filter affects both menus. Up for Brew applies the rule only to its own Cards and Notes. Choosing a filter does not assign labels to new items. Apply them in Card labels. The selection lasts for this visit.

The native user-data export/backup validation recognizes this store; the complete example-workspace backup retains/restores its key. Definitions are currently device-local: cloud ownership, portable-model migration, deletion propagation, and cross-platform synchronization still require explicit implementation. Selecting a filter is temporary presentation state and is not synchronized

Regression coverage: any/every rules, Cards/Notes, unavailable labels, owner-qualified identity, duplicate owner suppression, archives/dividers, search and live membership, persistence/reordering/removal, validation/conflicts, and no-write native menu/editor presentation

Card result rows have an independent completion button and a separate full-width open action. Notes remain open-only. Completion merges into the exact live owner and uses its checked Week/Library save, respecting editing locks, archived content and creation identity. Past-day Week tasks use the existing confirmation, and accepted completions reuse the standard optional reflection invitation. Activity events and reminder reconciliation follow the canonical saved change; failed saves do not offer a completion reflection

Filtered Card and Note rows also expose native trailing swipe Delete, without full-swipe deletion. This removes the original canonical item, not merely its filter match. It reuses the Library’s checked deletion, attachment protection, Undo banner, and consecutive-deletion history so individual items can be restored to their original owners. Locked, archived, unavailable or replaced targets are rejected; a rejected save does not offer a false Undo

Coming Soon distinguishes started items from overdue items. A passed dated start uses an amber clock while an unfinished item with a passed timed Finish/Due uses a red warning. An overdue finish takes precedence when both times have passed; date-only items due today are not marked overdue at midnight. Shelf inclusion, limits, and earlier-date ordering remain unchanged, and the accessibility reason identifies Started or Overdue explicitly
