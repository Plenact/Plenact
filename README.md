# Plenact for iOS

Version: 1.5*   (12/13/26)

Revision history: [Changelog](CHANGELOG.md) · [Published releases](https://github.com/Plenact/Plenact/releases)

Plenact is an iPhone planning and organization app being built around a calm, list-based daily workflow. The current revision provides a Today front door and a horizontally navigable kanban Board for tasks, routines, ideas, and open work

The product draws on lessons from successful traumatic brain injury recovery, with an emphasis on predictable navigation, readable information, and reduced cognitive load. Plenact may be useful to individuals, teams, and people in recovery settings, but it does not provide medical treatment and makes no clinical claims

## Query

This work today has been great, thank you, Alex. Hey how many lines of .swift source code does the Plenact application now have, excluding the test file and folder contents? Please do not include whitespace, comments, lines with only brackets or function signature bars please. And how many commits do we have now in the main branch of this repository? :)

..

And thank you so much for your help recently, Alex, it is appreciated. Now periodically I like to review my code and ask, if there is any bloat, over-complications, duplications or cleanups that I find on review. We have been doing much lately, and this is impressive! But with all these changes, updates and improvements, can we go back and take a moment to check on all of these questions? See if there are opportunities for cleanup & standardization in our source code now for Plenact, helping keep its source strong and its filesystem layout clean and sustainable. What do you see? Please take your time for a full, detailed review of our .swift source in this Plenact iOS project for review, response and help with this prompt and its questions

...

Yes!! Great detail, can you help us implement this new feature? :)

This is beautiful, thank you Alex!! Can you help me with a good git commit message for these updates? :)

# Next

* Database

* Testing

# Opens

- Sign in with Google, Apple or Password (Microsoft?)

- Sync workspace docs

- Database

- Website

- Windows App

## Next

- Reminders

- Space morning unroll feature

- Have init demo calendar flood the calendar, like you are living life, dates and times and people and tags included!

- All cards in a section have time values, when a section is minimized its time range in shown in the collapsed header bar text (e.g. "School (7-2)")

- Spacing now at top of lists?

- Allow the User customization setting of how to display Week naming, with WW work week opotion!
	
- Drag and access to content feels more hands-on like Trello does

- Make sure photos, covers and galleries work well

- Custom icons

- Settings menu re-org!

- Clear 'Recent'

## Upcoming Development Work

- Dragging on the Today view slogan rolls off gradually, and not immediate like present

- Careful keyboard upper buttons selection and actions for all keyboard locations in app

- Random header color selector option for cards and color thems

- Giving other user the ability to view/share selected content &/or accounts

- A partner app for Plenact, that accesses and navigates your lists. Consider multiple apps, as different interfaces and tools into your core Plenact data and life plans

- Website Go!!! Android & Desktop applications too

  - Full app representation!! Win/Lin/Apple/Android/Web-Desktop/Web-Mobile

- Widget Extensions!

## Carryover

Opens

- Ability to clear and reset and restart your database files

- style.swift updates
	Import leading statements in style.swift
	struct headers
	
# Product Direction

Plenact is intended to grow across several related planning jobs:

- Daily scheduling and routine planning
- Task and personal-project organization
- Capturing notes, ideas, and useful context
- Brainstorming and coordinating work with others
- Connecting plans to the actions needed to move them forward

The emerging product model is **Lists organize; Cards describe activities; checklist items express actions**. Today and Week should present the same underlying planning records, while a possible weekly review would help people reconsider those plans without automatically changing them. This model and its implementation boundaries are documented in [Plenact Life Planning & Management Model](Doc/Life-Planning-Model.md); weekly review is not currently implemented.

Potential audiences include individuals, teams, therapy and recovery centers, and people recovering from traumatic brain injuries or with similar accessibility needs. These are product-design audiences, not claims that Plenact provides treatment or has clinical validation

The earlier question of a parent surface for Planner, Labels, Notes, and Attachments is now taking shape through Today as the front door and Board as the current source of truth. Schedule, Projects, Notes, and Team remain possible future destinations rather than implemented navigation

## Desktop expansion

The [Windows demo handoff](Doc/Strategy/Architecture/Windows-Demo-Handoff.md) describes the first C++/Qt demo, the synthetic workspace it can open, and the iOS behaviors to use as reference. The [connected multiplatform roadmap](Doc/Strategy/Architecture/Connected-Multiplatform-Roadmap.md) covers the private service and cross-device synchronization.

## Exploratory Roadmap

The following ideas came from revision-0 planning and require separate product, privacy, data-model, and testing decisions before implementation:

- Importing and exporting user-controlled data, potentially including JSON
- Distinct personal, office, or other planning profiles
- A structured schedule and optional calendar integration
- Standalone notes and idea capture
- Accounts and collaborative/team workflows
- TestFlight distribution and production-release preparation
- A database or other storage architecture beyond the current local snapshot
- Tablet support and possible desktop or web experiences

Current development should not describe these roadmap items as available features. Cloud services, accounts, calendar permissions, and sharing require explicit approval and privacy review

## For Developers

Plenact is a SwiftUI app with one `Plenact` application target. The project currently targets iPhone, iOS 17.0, and Swift 5 language mode

```sh
xcodebuild -project Plenact.xcodeproj -scheme Plenact \
  -destination 'platform=iOS Simulator,name=iPhone 17' build
```

Simulator availability varies by machine. Use `xcodebuild -showdestinations -project Plenact.xcodeproj -scheme Plenact` to discover an installed destination

The shared `Plenact` scheme includes an active `PlenactTests` unit-test target. Run tests with the same simulator destination by replacing `build` with `test` in the command above. Use the four documented profiles under [`Test/`](Test/README.md) for developer, production, defensive, and edge-case verification. The production gate retains coverage and requires matching release acceptance evidence

## Repository Guide

- [`Src/`](Src/README.md): application source, features, assets, and preview support
- [`Doc/`](Doc/README.md): architecture, UI direction, demos, and coding-style references
- [`Work/`](Work/README.md): product-discovery reference material; not runtime app data
- [`Test/`](Test/README.md): active unit tests and persistence compatibility fixtures
- `Plenact.xcodeproj/`: Xcode project configuration. Treat this as tool-managed project structure
- `Plenact.code-workspace`: VS Code workspace configuration

## Data and Privacy Boundary

Board and label data are stored locally on the installation. Attachment media is stored in the app's private container. Local storage should not be described as synchronization, cloud backup, secure sharing, or multi-user access. Persisted Codable models and attachment filenames are compatibility contracts and require deliberate migration when changed

Personal collections use a separate local snapshot and do not replace the Week board. A List starts with one card column; a Board starts with Ideas, In progress, and Done columns. Both use the existing card editor and retain bookmarks within their own collection. Labels remain shared across the app. Today and global Search continue to use Week; Saved shows bookmarks from Week and active personal collections while keeping their local bookmark stores independent. Personal collection cards are created and edited within their collection. Load Example and its undo operate only on Week.
