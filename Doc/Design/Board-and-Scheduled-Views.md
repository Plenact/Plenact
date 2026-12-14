# Board, Day, Calendar, and Scheduled Planning

> **Data-model context — October 24, 2026:** The [current application/data plan](../Strategy/Architecture/Application-Data-Plan.md) supersedes older cloud, ownership and cross-device assumptions below. Model 1.0 is published for iOS/web/Windows; runtime synchronization remains unimplemented. Dated feature/design evidence below retains its original scope.

**Status:** Current local planning reference and approved future review direction, updated October 16, 2026. The first guided Today's Vision flow is implemented. A separate Scheduled agenda destination and weekly and periodic Planning Rhythm reviews remain planned; Today's Review is now implemented

## Canonical planning content

Dated weeks and personal collections own ordered Lists, Cards, Notes, and dividers. Today, Calendar, Search, Activity, and future reviews present or mutate those canonical records with owner context; they do not maintain duplicate task bodies

Dated weeks retain explicit date-to-List mappings in `PlanningCalendarDocument`. List titles remain editable. Cards can hold date-only or date-with-time values; neither a typed title nor membership in Scheduled creates an appointment or notification

## Current views

- Week shows the dated week's ordered Lists and supports changing the displayed week
- Day opens a chosen date's List and allows changing the displayed day
- Calendar browses local dated planning content; it is not external-calendar synchronization
- Plans opens Library, which browses personal Lists, Boards, and labels
- Standalone personal Lists use one screen title rather than repeating the same panel heading; List actions remain accessible
- Standard/Overview presentation, continuous zoom, Gallery, and viewport memory provide complementary ways to navigate content
- Appearance supports optional Board/List/item preview colors and personal backgrounds; dated Week/Day backgrounds retain their established treatment

Source locations, archives, bookmarks, and cross-owner movements must preserve identity and metadata. Back returns to the real presenter rather than an assumed tab

## Scheduled List versus a future agenda

**Scheduled** is an implemented default personal List for dated commitments or tasks. Its tutorial explains that users must set dates explicitly

**ScheduledView** is an older proposal for an optional ordered agenda projection. It is not a shipped destination or a prerequisite for Planning Rhythm. If developed, it should reuse canonical dates and preserve source ordering/context rather than parse times from titles or create parallel events

External calendar events, import/sync, recurrence, and notification delivery require separate design and authorization

## Planning Rhythm relationship

The [five reviews](Planning-Rhythm.md) connect the existing working surfaces:

- Morning: choose priorities and confirm any Scheduled-to-On-the-Table transfers
- Midday: inspect live progress and adjust expectations
- Evening: decide where unfinished Day/On-the-Table items belong
- Weekly: reflect on summaries and process In the Queue without requiring an empty List
- Periodic: assess direction and revise optional objectives or milestones

The review record stores decisions and reflection, not another Board. A daily priority reference may point to an item in a personal List or dated week without moving it. A confirmed move must retain the original item and resolve any changed owner-qualified identity

## Navigation and acceptance

Use owner-qualified List/Card references, preserve ordering and divider placement, and provide a repair path for missing targets. Do not resolve destinations solely by their editable title

Support explicit controls alongside drag/swipe gestures, Dynamic Type, VoiceOver, contrast, Reduce Motion, and both orientations. Check real keyboard and Back behavior. Validate canceled and interrupted moves, archives, media references, and local restoration before releasing review integrations

## Related references

- [Planning Rhythm vision](Planning-Rhythm.md)
- [Delivery plan](Planning-Rhythm-Delivery.md)
- [Today UI](Today-View-UI.md)
- [Architecture](Today-View-Architecture.md)
- [Board presentation history](Board-Presentation.md)

## Legacy Sunday date repair — October 17, 2026

A legacy Monday-through-Sunday List order could be initialized using the device's Sunday-start calendar, placing the preceding Sunday's date at the end of the displayed Week. Startup detects that exact dated order and repartitions the calendar to Monday-start using existing date associations. The current Saturday/Sunday sequence is then October 17/18 in the reported case; October 11 records remain in the preceding week instead of being relabelled. Canonical Sunday-first calendars remain unchanged. New initial Week workspaces use Monday-start; the existing week-start setting can still choose Sunday

## Bottom boundary when pulling past a long List

Normal-size Week columns and standalone List/Day views reveal a subtle rounded bottom-edge stroke when the user pulls upward beyond the natural end of overflowing content. The cue follows native rubber-banding and disappears as the List settles. Short Lists, ordinary mid-list scrolling, horizontal Board scrolling, Overview, and zoomed/panoramic Board layouts do not show it.

The existing native viewport probe draws a noninteractive layer; it does not change content offsets, insets, bounce settings, gesture ownership or saved data, and does not publish per-frame SwiftUI state. Geometry includes the native adjusted content insets so the cue accounts for bottom content margins and safe areas. The layer is removed when disabled or the probe is released.

Device acceptance: in a normal Week column and a standalone List, scroll a long List to the last Card and capture row, then pull farther upward. Check the rounded edge becomes visible and recedes with the bounce. Confirm short Lists and zoomed/Overview boards are unchanged, and that swipe-to-delete, row dragging, Add, and viewport restoration still work. Check light/dark appearance and safe areas on a physical device.

Bottom-boundary validation: simulator build passed and four focused tests passed with zero failures in `/private/tmp/plenact-list-bottom-boundary.xcresult` (log: `/private/tmp/plenact-list-bottom-boundary-tests.log`). Checks cover pull thresholds/insets, short-list exclusion, native layer visibility and cleanup, unchanged content offsets, viewport restoration, and inner-list swipe priority. Physical pull feel and appearance remain device acceptance checks.

## Idle retreat for built-in List information cards

Automatically raised information cards in On the Table, In the Queue and Scheduled pause for eight seconds after their entrance, then retract upward with the existing gentle 1.9-second slide/collapse. Capture stays available, and the Board column releases the guide’s reserved height as it retreats. No Cards or preferences are deleted or changed.

Tapping or scrolling the List, interacting with the card, opening Read guide, or changing the item count cancels the idle retreat for that visit, including interaction before the entrance completes. A manually reopened card remains open. Swipe-up and header-toggle dismissal continue to work. The timer is cancelled while the view is absent, the app is inactive or the reading sheet is open. VoiceOver prevents automatic retreat; Reduce Motion uses the existing short fade treatment.

Acceptance: open each eligible built-in List and leave it idle; after the entrance and pause, verify the guide and reserved space recede together while Add remains available. Repeat with an early tap, scrolling, reading the guide, adding an item, and reopening from the header; verify intentional interaction keeps it available. Check background/foreground transitions, VoiceOver and Reduce Motion on device.

Idle-retreat validation: simulator build and six focused tests passed in `/private/tmp/plenact-guidance-idle-retreat-verified.xcresult` (log: `/private/tmp/plenact-guidance-idle-retreat-verified-tests.log`). Hosted tests exercise all three automatic guides, retained capture visibility, interaction before reveal, manual reopening, first-item insertion, and native inner-list swipe priority. Tests use a shorter injected idle pause while retaining real entrance timing. Physical animation feel, VoiceOver, Reduce Motion and lifecycle acceptance remain device checks.
