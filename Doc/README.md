# Plenact Documentation

Product, UX, architecture, demonstrations, and engineering references. Current behavior and future direction are identified explicitly

## Start here

- [How Plenact schedules a day](Design/Scheduling-System.md) — 13 timing choices, examples, reminders, list placement and future ideas
- [Strategy](Strategy/README.md) — architecture, product delivery planning, and organizational references
- [Connected multiplatform roadmap](Strategy/Architecture/Connected-Multiplatform-Roadmap.md) — current four-step plan, bounded migration closeout, Bluehost staging, offline synchronization, platform targets, and acceptance gates
- [Current application and data plan](Strategy/Architecture/Application-Data-Plan.md) — secured decisions, native backup milestone, cloud/client implementation boundaries and next steps
- [Versioned server-data examples](Strategy/Architecture/User-Data-Model/Doc/Examples/README.md) — synthetic SQL/database layouts and portable JSON
- [JSON, SQL and MySQL](Database/JSON-SQL-and-MySQL.md) — representation versus storage

- [Versioned User Data Model](Strategy/Architecture/User-Data-Model/README.md) — Version 0 cloud-connection baseline and final Version 1.0 iOS/web/Windows specification, schemas, conformance evidence and GitHub release

- [Your Planning Rhythm](Design/Planning-Rhythm.md) — approved operating vision for Today's Vision, Today's Check-in, Today's Review, Weekly Review, and Periodic Review; morning, midday, and evening reviews are implemented; Weekly Review is implemented; the first Periodic Review flow is implemented
- [Review invitations and reminders](Design/Review-Rhythm-Invitations.md) — daily/weekly invitations, Table carry decisions, Queue activation, and optional local notifications
- [Planning Rhythm delivery plan](Design/Planning-Rhythm-Delivery.md) — staged delivery, source identity, local persistence, interruption safety, and acceptance gates
- [Life planning model](Design/Life-Planning-Model.md) — current organizing model, default Lists, and the connection between daily action and reflection
- [Today's Focus: give shape to your attention](Design/Todays-Focus.md) — product principles, implemented ordering/grouping/completion choices, and future exploration
- [Today interaction design](Design/Today-View-UI.md) — current Today experience and proposed Today's Plan evolution
- [Application architecture](Design/Today-View-Architecture.md) — current ownership and proposed shared review foundation
- [Board and scheduled planning](Design/Board-and-Scheduled-Views.md) — dated views, the Scheduled List, and the separate agenda proposal

## Supporting references

- [Day Add button styles](Design/Day-Add-Button.md) — six visual choices, raised teal default, and inline/floating geometry

- [Structured Card capture](Design/Structured-Card-Capture.md) — first-line title, prose description, and dash-prefixed checklist creation

- [Inactive and completed Card styles](Design/Inactive-Card-Styles.md) — display defaults, compact previews, and My Week template overrides

- [Card and Note images](Design/Card-and-Note-Images.md) — six image roles, placement versus attachment ownership, and consistent terminology
- [Engineering lessons](Lessons/README.md) — reflections on complexity, verification, maintainability, and building Plenact with AI
- [Personal emoji reactions](Design/Emoji-Reactions.md) — expressive Card/Note marks, local authorship, persistence, and future sharing boundaries
- [Slide to read long headers](Design/Sliding-Header-Text.md) — manual title/subtitle reading, editing, accessibility, and gesture boundaries
- [Board presentation](Design/Board-Presentation.md) — historical implementation detail with a current-context note
- [Checklist actions](Design/Checklist-Actions-Architecture.md) — action identity and detail boundaries
- [Local profile](Design/Local-Profile-Architecture.md) — device-local identity, settings, and session boundary
- [Users](Users/README.md) — separate shared-demo user/account direction
- [Database](Database/README.md) — current Model 1.0 storage plan with preserved Version 0 references
- [Server](../Server/README.md) — separate API and SQL work
- [Organization profile source](Strategy/Organization/GitHub-Organization-Profile/README.md) — repository-maintained public-facing copy; editing it does not publish remotely
- [Demo recordings](Demo/README.md), [coding style](Style/README.md), and [legacy source pointers](Src/README.md)

## Historical release handoffs

These are October 4, 2026 audit snapshots, not current implementation inventories. Preserve their dated evidence and consult the updated design documents for subsequent direction

- [Agent One handoff](Establishment/Production-Preparation-Handoff_AgentOne.md)
- [Agent Two handoff](Establishment/Production-Preparation-Handoff_AgentTwo.md)

## Current data-model status — October 24, 2026

The app has local Today/Week/Day/Calendar planning, personal Lists and Boards, Cards and Notes, labels, Activity, Appearance, starter tutorials, and offline example workspace restoration. Today's date opens a saved Today's Plan with linked priorities and optional intention, constraints, and concerns

Planning/review records and shared settings are included in the final Model 1.0 definition. Native iOS source-backup preparation is implemented on the current branch; complete portable conversion and iOS/web/Windows synchronization remain pending. The published definition and synthetic SQL examples do not deploy a production API. See the current application/data plan for verified boundaries.

## Documentation rules

- Label implemented, approved/proposed, exploratory, and historical material explicitly
- Keep one shared operating vision and link supporting docs to it
- Distinguish local Calendar planning from external-calendar synchronization
- Distinguish the separate shared-demo client/server from private production accounts or synchronization
- Do not describe planned reviews, notifications, cloud/team sync, or web/desktop clients as available
- Preserve historical verification dates; documentation changes are not new runtime test evidence
- Avoid medical, treatment, clinical-validation, privacy-compliance, or regulatory claims
- Keep examples respectful and update documentation as implementation is validated

The `.webloc` files are local resource shortcuts, not source dependencies. This update publishes Markdown within the repository; it does not deploy a website or modify remote services

- [Today’s lower perspective section](Design/Today-Perspective.md)

- [Day schedule overview](Design/Day-Schedule-Overview.md)

- [Bottom toolbar hold shortcuts](Design/Toolbar-Hold-Shortcuts.md)

- [Unified Card and Note creation](Design/Unified-Item-Creation.md)

- [Optional lower-left Back shortcut](Design/Lower-Corner-Back.md)

- [Day sections and example routines](Design/Day-Sections.md)

- [Examples and Today’s Focus](Design/Examples-Todays-Focus.md)

- [Test operations and Support playbook](Testing/README.md): developer, production, defense, and edge-case runners; release evidence and triage
