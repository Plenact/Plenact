# Workspace composition

`AppRootView` owns live calendar, Week, personal-collection, profile, and navigation state. Its
same-module extensions group checked workspace actions, content creation, return behavior, backup,
and portable activation without creating independent copies of that state.

- `AppRootView.swift`: composition, environment capabilities, and lifecycle observation.
- `WorkspaceActions.swift` / `WorkspaceContentActions.swift`: owner-scoped operations and creation.
- `WorkspaceNavigation.swift` / `BottomToolbar.swift`: destinations and toolbar routing.
- `LaunchPresentation.swift`: launch overlay and workspace entry.
- `AppDailyOpening.swift` / `AppReturnBehavior.swift`: opening and return-session behavior.
- `WorkspaceBackupRestore.swift` / `PortableWorkspaceActivation.swift`: reviewed dataset changes.

Use checked callbacks when dismissal, navigation, or cleanup depends on a successful save. Preserve
text-edit flushes before navigation and dataset changes, and retain recovery barriers around
multi-store operations. Extracted behavior must continue to use the live owning state.

See [persistence boundaries](../Persistence/README.md) and the [source map](../README.md).

Ordinary background returns preserve the Week's selected List and scroll positions. The five-minute
browsing reset applies only to Library and Activity. Explicit daily/manual Week openings and
calendar rollover remain separate navigation policies.
