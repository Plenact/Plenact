# Application source

Plenact is a single-target SwiftUI iOS application with a local workspace. Cards and Notes share
canonical content models; Week, Day, Today, Library, and Activity present owner-qualified views of
that content.

## Source map

- [App/](App/README.md): startup, workspace ownership, navigation, and checked mutation callbacks.
- [Models/](Models/README.md): canonical Cards, Lists, collections, checklists, and Card history.
- [Features/](Features/README.md): feature interfaces, policies, and their local stores.
- [Persistence/](Persistence/README.md): local snapshots, backup/recovery, migration, and portable data.
- [SharedUI/](SharedUI/README.md): shared editing, navigation, and presentation components.
- [App.swift](App.swift): application entry point and scene setup.
- [../Test/](../Test/README.md): feature, persistence, compatibility, and hosted-view regressions.
- [../Doc/ProjectLayout.md](../Doc/ProjectLayout.md): detailed file map and source-size convention.

## Ownership and persistence

`AppRootView` owns live Week, calendar, and personal-collection state. Child views receive bindings
and checked callbacks; derived search, preview, and history surfaces must resolve the owning record
before mutating it. Cards retain identity within their owner; a numeric Card ID alone is not a
workspace-wide identity.

Local stores use versioned preference keys. Attachment metadata belongs to records; media bytes
live in private app directories. Keep checked saves, queued Board writes, recovery journals, and
success-only media cleanup intact when extracting code. Never clear unreadable data to make a
load succeed. Codable changes require compatibility and backup/export review.

## Product and compatibility boundaries

A local profile is not an online account. The shared-demo API foundation is separate from normal
local editing and is not mounted in Account & Settings. Model 1.0 migration and portable editing
support reviewed subsets; unsupported fields or changes must fail closed. A native backup remains
distinct from portable conversion. See the [application/data plan](../Doc/Strategy/Architecture/Application-Data-Plan.md).

## Maintenance and verification

Prefer existing models and focused helpers over new application layers. Extract a concrete child
view when a real rendering or lifecycle boundary is needed; moving an opaque view getter to another
file alone does not create that boundary. Preserve the Note editor's child-view stack boundaries.
Follow the [Swift style reference](../Doc/Style/README.md).

Build the shared `Plenact` scheme and run focused tests on the existing iPhone 15 Pro Max simulator.
For device-specific rendering failures, also verify fresh launches on a physical iPhone. Hosted
layout tests do not establish native gesture, picker, or hardware behavior.
