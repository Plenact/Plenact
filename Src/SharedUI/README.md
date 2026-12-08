# Shared interaction components

Shared components provide editing, navigation, and presentation behavior while canonical owners
retain mutation and persistence responsibility.

- `TextEditSaveScheduler.swift`: coalesced checked text saves, bounded checkpoints, and explicit flush.
- `RichTextEditor.swift`: native rich-text editing and inline image representation.
- `KeyboardToolbar.swift`: editing context and toolbar visibility.
- `ContentLifecycleActions.swift`: archive/delete presentation and retained swipe Undo.
  The deletion banner's history button opens a newest-first list with individual Restore actions.
  Its five-second timeout pauses while the list is open and restarts when dismissed. Restoring
  removes only the accepted entry, retains failed entries and remaining media protection, and uses
  owner-scoped original neighbors to recover positions when deletions are restored out of order.
- `NavigationShortcuts.swift`: lower-corner navigation and native navigation helpers.
- `WorkspaceHeaders.swift`: adaptive headings and creation-title focus.
- `TransferNotices.swift`: transfer confirmations and guarded Undo.
- `PaperSurfaces.swift` / `PreviewText.swift`: shared surfaces and measured preview presentation.

Preserve focus, accessibility, cancellation, and success-only callbacks when extracting components.
Archive callbacks that close a surface must report saved success; rejected operations keep the
caller open. Similar-looking native editors or gestures may have different lifecycle requirements; share the
common policy without assuming all interaction coordinators are interchangeable.
