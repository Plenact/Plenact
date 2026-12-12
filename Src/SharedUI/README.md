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


Quick navigation links today's mapped Day with the active personal Lists named On the Table,
In the Queue, and Scheduled. `NavigationShortcuts.swift` resolves exact owner/List references;
missing or ambiguous destinations are disabled. Corner taps share the existing 44-point lower
strip. Inward swipes must begin within 20 points of its physical side edge, travel at least 60
points, and remain predominantly horizontal. Keyboard visibility hides the strip; row gestures
above it keep their existing behavior. Day keeps its left-corner Back action.

`WorkspacePinnedListView` replaces its visible destination within one navigation session without
accumulating Back history. Back exits to the screen that opened the session, regardless of how many
corner hops were made. When entered from an already-presented Day or Library List, the session
uses that original presenter's exit callback, so Back reaches its parent rather than exposing a
second List surface underneath. Standalone Library Lists use `LinkedListQuickNavigation`
to enter that session. The searchable Quick navigation help article also appears in Day/List options.

Native Card/Note Lists use `ResetListSwipeActions` to clear revealed row actions when their surface disappears, the scene becomes inactive, or navigation posts `listSwipeActionsShouldReset`. Only the native List surface is recreated; owner data, deletion confirmations, and Undo state remain outside that identity. Transient viewport capture restores the previous scroll offset. Boards retain their existing per-column swipe cleanup and viewport memory, resetting potentially exposed columns on navigation and inactivity without changing ordinary paging identities

User navigation through tabs, Card/Note entry, Today spaces, primary shortcuts, and toolbar creation uses `ListSwipeNavigation.perform` to request row cleanup before changing presentation state. It allows a 260 ms render interval (including the Focus row’s 220 ms slide-back animation) and coalesces repeated requests to the latest destination. Scene inactivity still resets immediately because system locking/backgrounding cannot be delayed. Shortcut transition snapshots are captured after cleanup so they do not retain an exposed Delete button

Today’s Focus uses a controlled `SlidingFocusDeleteAction` instead of rebuilding its List. Navigation cleanup slides the exposed action back over 220 ms, keeps only one row exposed, and respects Reduce Motion. The existing owner callbacks still handle deletion and Undo; full-swipe deletion is not enabled

Today’s Focus displays a grey italic swipe hint below its items until the first completed gesture reveals Delete or the hint has remained on screen for eight seconds. It then fades away and stays retired on this device via `Plenact.TodayFocus.didRevealDelete.v1`. Leaving the view before the timeout cancels its timer; short or vertical drags do not count as discovering Delete. Empty Focus states do not show it, and VoiceOver describes the available Delete action instead of requiring the visual gesture
