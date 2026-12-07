# Canonical content models

These Foundation-based value models retain authored content independently of its SwiftUI surface.

- `KanbanCard.swift`: shared Card, Note, and divider records and completion events.
- `KanbanList.swift`: active/archived items, List metadata, and destination-aware item creation.
- `CardHistory.swift`: reversible field changes, attribution, edit grouping, and revision undo.
- `ChecklistModels.swift`: typed checklist actions, nested details, and creation defaults.
- `ItemMetadata.swift`: presentation, schedule, members, comments, and related metadata.
- `PersonalCollection.swift`: personal List/Board ownership and bookmarks.

Mutations have deliberate side effects: assigning List Cards applies creation defaults and records
content edits; changing completion retains completion events. Preserve those boundaries when
moving code. Copying, archiving, decoding, and templates have different lifecycle requirements.

Persisted keys, omitted legacy values, and history identities are compatibility contracts. Model
changes must be reviewed against native decoding, backups, and the explicitly supported portable
conversion/export paths. Do not add SwiftUI dependencies to make a model extraction convenient.
