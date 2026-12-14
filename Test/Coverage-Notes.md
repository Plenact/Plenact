# Plenact Tests

This directory contains the active unit-test target for Plenact

The suite is organized into feature-specific files while retaining its XCTest class and method
identities. `Support/BoardDocumentTests.swift` contains shared helpers; `Support/PresentationFixtures.swift`
contains reusable hosted-view probes. See [the current project layout](../Doc/ProjectLayout.md).

## Running and supporting tests

Start with the [test operations playbook](../Doc/Testing/README.md). Four `.bat` entry points and matching macOS `.sh` runners live here. Every invocation creates a new `out_nnnn/` beside them; reports, command logs, selected-test inventory, native results, and coverage stay together. iOS execution requires macOS/Xcode; Windows supports planning only.

Tests are grouped into `Boards`, `Capture`, `Planning`, `Profile`, `Library`, `Persistence`, `Migration`, and shared `Support`. Existing XCTest identities and target membership are retained. `Runner` contains the shared orchestration and its self-tests.

## Current Coverage

`ArchiveActionTests.swift` verifies Card/List archive rejection leaves both live bindings and
stored bytes unchanged, and accepted archives preserve full records and bookmarks. Stale,
ambiguous, divider, and archived targets are rejected. Detail-menu requests require the checked
owner result before allowing dismissal. Manually verify menu/VoiceOver dismissal and failed-save
feedback in Card/Note detail, List options, Today List selection, Search, and Calendar; these
callback tests do not establish native menu gesture behavior.

`PersistenceWriteTests.swift` injects synchronization rejection and mismatched readback in isolated
preference suites. It verifies exact prior-value restoration, removal of rejected new keys,
successful retry, and the unchanged write-error contract for daily, weekly, and periodic stores.
The shared single-key helper does not replace multi-store recovery transactions.

Editor banner spacing regression hosts otherwise identical Cards and Notes with None and Orange backgrounds, requires the redundant native navigation bar to stay hidden in all four cases, and verifies layout emits no record updates. Compare colored/uncolored upper action positions on a device; background selection must not add an empty bar above the controls.

Appearance menu consolidation acceptance: verify Card/Note upper actions omit Mark complete/incomplete and the separate Card Cover entry. The Card checkbox must still toggle normally. Open **Appearance → Card Cover**, exercise every cover source/removal, and verify Done returns to Appearance with its unsaved icon/background draft retained. Cover changes save immediately; canceling Appearance discards only its icon/background draft. Check nested library/photo chooser presentation, import completion after closing sheets, large text, and VoiceOver. Hosted Appearance coverage includes the cover-entry callback and verifies presentation alone never invokes it.
Full-header banner acceptance: verify the background spans the entire Card header and upper navigation bar, Note location/title/date header and upper navigation bar, Board List title/count/subtitle/control header, and the focused Today's entire upper bar. Appearance preview titles and compact Card/Note rows in standard/Overview Board, focused Today, and Today Focus must retain their normal backgrounds with leading icons still visible. Verify no vertical accent bar or Title accent picker remains, including records with retained legacy accent metadata. Background None and canceled editing must preserve the default layout. Existing Codable tests retain legacy accent metadata without requiring it to render.

Banner background coverage verifies legacy appearance objects without background/nil-key omission, all six background-only values, invalid-value rejection, independent removal/reset, and complete Card round trips/relocation. Existing appearance List persistence/archive/rename and Note-edit fixtures now include backgrounds; layout fixtures include combined and background-only styles at standard/accessibility sizes. A sizing regression requires the full proposed 320-point banner width in light/dark mode and no rendered size for accent-only legacy decorations. On a device, verify Background color Save/Cancel/None/Reset in every Appearance entry, unchanged icon choices, full-header styling across Board/Today/editor/List surfaces, light/dark and increased contrast, long titles, and VoiceOver. Gesture and native picker operation remain hands-on acceptance items.

Title appearance regressions cover missing legacy metadata/nil-key omission, independent color/icon round trips, rejected invalid enum values, canonical List updates/reset, missing/archived/ambiguous List rejection, Card/Note relocation/archive/restore, personal List rename, and isolated Week/personal persistence with attachment identities retained. Hosted appearance sheets cover None, color-only, icon-only, and combined choices at standard/accessibility text sizes without saving on presentation. Decorated Note title/body edit and row sizing fixtures protect existing content/layout behavior.

Appearance device acceptance: on a Card, Note, Week List, and personal Board/List column, open **Appearance**, change background/icon independently, preview, Cancel, then Save and reopen. Reset and Save must remove both decorations without changing text, dates, completion, covers, Gallery order/captions, or archived records. Check standard/Overview rows, Today Focus/day view, Card/Note title fields, and List headers; copy/rename/move/archive/restore and relaunch. Verify the Today day-options entry, nested List-actions sheet, failure feedback, keyboard focus, light/dark modes, long titles, large text, and VoiceOver named choices. Symbols are decorative, not replacements for readable titles. Native picker/Save/Cancel operation and real-device accessibility still require hands-on acceptance; hosted tests do not establish those interactions.

Library Examples hosted regressions present the chooser with/without an undo snapshot at standard and accessibility text sizes, confirming presentation invokes no Week load, restore, or personal-List creation callbacks. Undo persistence coverage includes active cards, archived cards, archived Week Lists, and captioned Gallery metadata in an isolated preference suite.

Library Examples device acceptance: open **Library → + Examples**, verify **Load Example Week View** is in a distinct Week section alongside the unchanged personal List examples, and confirm the profile screen no longer contains Load/Undo. Cancel Week loading and verify all content remains; confirm loading only with disposable example work, inspect the three Galleries in Week, and check Today resolves the current weekday. Reopen Examples to confirm **Undo Last Load** is available after relaunch, cancel restoring, then confirm and verify active/archived Week content and shared media return. Edits since loading are replaced only after restore confirmation. Personal Lists/Boards must remain unchanged. Verify large text, VoiceOver, and failure feedback; hosted layout tests do not establish confirmation-tap behavior.

Verify successful Week load/undo dismisses Examples, personal List selection dismisses it before presenting the draft, and canceled confirmations or failures leave Examples open.

Photo Gallery regressions verify legacy attachments without captions, nil-key omission, caption trim/clear and invalid-ID nonmutation, exact mixed-media reorder with cover/nonphoto slots preserved, rejected permutations, isolated Week/personal persistence, and archived filename retention. Hosted layout tests cover a horizontally scrolling Gallery at 320/700 points and accessibility text sizes without invoking mutation callbacks; the existing Card/Note layout fixtures now include captioned Gallery photos and a separate cover.

Example Week Gallery coverage checks the three named activities, exact bundled-image order, eight captions and one uncaptioned photo, unique attachment identities, unchanged cover count, resource decoding without personal files, full-record Codable round trips, and independent edits that preserve cover/checklists and do not mutate the example source. The existing shared-demo seed test confirms all local Gallery/cover attachments are excluded from its document.

Gallery device acceptance: on both a Card and a Note, use Add Attachment for the first photo, then Gallery Add photos for multiple images. Edit and clear captions, cancel an edit, verify full text in preview and VoiceOver, and reorder in both directions using drag, Arrange handles, and Move earlier/later. Confirm the first/last movement boundary, cover separation (including Note Details and the paperclip browser), video/link previews, canceled/confirmed removal, and shared archived/copy media after relaunch. Test long captions, missing files, large text, rotation, keyboard dismissal, and nested caption/Arrange sheets from the Note paperclip browser. Hosted tests do not establish PhotosPicker, sheet gestures, native drag recognition, or VoiceOver operation; those interactions still require device acceptance.

Today Focus regressions cover all seven weekdays, reordered lists, local midnight rollover, time-zone changes, case/whitespace matching, and missing/renamed/archived/ambiguous day lists without fallback or record changes. Existing manual-selection tests apply to Quick Capture's independent destination. Device acceptance should verify the Focus panel has no Change button or weekday title, opens/toggles the current day's canonical cards, and shows no checkboxes/count/progress when that day's list is unavailable. Also check midnight/resume and large text.

`ChecklistMigrationTests.swift` verifies revision 0 string and card-member migration, stable registered-user assignee round trips, repeatable migration IDs, rich action round trips, the Monday-through-Sunday starter-board contract, and linked-card/Action Detail coverage for every seeded activity card

`LocalProfileStoreTests.swift` verifies isolated local profile persistence, removal, personalization, and avatar initials without reading production preferences

The feature-specific `PlenactBoardDocumentTests` extensions also verify overlapping database activity, persistent error feedback, ordered background Board saves, preservation of unreadable saved data, and API activity cleanup after success, timeout, and cancellation. Persistence tests use isolated UserDefaults suites; API tests intercept synthetic requests without contacting a server.

Archive coverage verifies legacy list decoding, unchanged JSON shape for empty archives, full-card archive/restore round trips, divider retention, reserved archived IDs, exclusion from active search, local-only shared-Board validation, and archive preservation when renaming personal lists.

List/board archive coverage verifies active/archive binding partitions, list restoration ordering, complete Week snapshots, preserved bookmarks and nested archives, backward-compatible board flags, unique restored titles, and personal-board persistence through archive and restore.

Personal-board archive failure tests verify save-before-update ordering, unchanged active state and stored data on encoding failure, and rejection of missing boards.

Permanent-deletion regressions cover canonical active/archive card removal, Board-local bookmarks and independent copies, complete list removal and surviving order, safe empty-Board encoding, personal-list archive save failure, and success-only queued-save completion. Checked Week deletion waits behind earlier saves and leaves persisted bytes unchanged when the remaining snapshot cannot be encoded.

Synthetic media tests remove only explicit candidate files, protect archived/shared references, preserve unrelated files, and reject empty, dot-directory, and parent/path filenames. Tests create uniquely named files and clean only those fixtures; no customer content or production preferences are used.

These regressions do not establish gesture/confirmation behavior. On a device, exercise Cancel and confirmed Delete from every entry point in the [lifecycle matrix](../Src/Features/Boards/README.md#archive-and-permanent-deletion), relaunch after deletion, inspect/restore retained content, delete with focused draft text and an in-flight photo import, and verify shared attachment copies, large text, VoiceOver, and error feedback. The corrupt-store recovery blocker remains outside this milestone.

List-reordering tests verify movement in both directions, persistence of order and complete list contents, invalid/missing targets, exact viewport-edge thresholds used for hold-and-drag edge scrolling, first/last Board navigation targets, and horizontal-swipe classification for threshold, direction, vertical-dominant, and nonfinite values. A hosted header sizing regression checks that short titles still fill the available swipe width and provide at least 44 points of touch height, with and without a back action. Device acceptance should use both menu actions and header swipes on a long Week and personal Board, including swipes starting in the empty space beside the title in both directions. Repeat each action and verify animated scroll, unchanged order, normal horizontal scrolling, working back/calendar/add/options controls, and VoiceOver labels. Hosted sizing and classifier tests do not establish physical touch recognition.

Note-presentation regressions cover legacy Card/default-key omission, invalid presentation values, full-record Note/Card round trips, unchanged empty-body/attachment values on editor initialization, Note creation without seeded checklists, divider preservation, list-default isolation, collection rename, isolated personal persistence, and archive/restore. A hosted editor regression updates synthetic title and body text through native multiline fields and checks complete canonical callback snapshots, including hidden checklist/completion state and an unwritten body that must stay nil during a title-only edit.

Note device acceptance: create multiple Library Lists. From inside an open personal List, tap the center New button and verify its writing-first New Note draft initially targets that List. Tap the draft's List label, select a different active personal List, and verify the title/body remain and the label updates; Save creates exactly one Note in the selected List and none in the initial List. Repeat from the Library directory. Cancel after changing destinations must create nothing, and failed persistence must leave the draft, text, and chosen destination open for retry. Confirm archived Lists, personal Boards, and Week are absent from the picker; test selection with the keyboard open, VoiceOver, and large text. Return to the Library directory and tap New: verify it opens the same Note composer and initially targets the most recently opened active personal List. Before opening any List, verify it initially targets the first visible active personal List. Verify a Library with no active personal Lists explains that a List must be created first, while personal Boards and destinations outside Library retain the Week composer. In a Note, tap its location label, move it to another active personal List, and verify the same Note remains open, the location updates, and subsequent title/body/Details edits persist in the destination. Also verify bookmarks and attachments remain, destination ID collisions do not replace another item, and a failed move leaves the original Note intact. Move it back and confirm both lists. Set a list's new-item default to Note through Edit Collection and add a Note from both list Add entry points. Write a multiline/long body, rename it, open Details, add attachments/checklists/dates, switch Note → Card → Note with the keyboard focused, and verify all text and hidden fields survive. Relaunch and reopen through collection navigation, Library search, Saved, and Week/Today/Search for Week-owned items. Check bookmarks, archive/restore, confirmed deletion/cancellation, large text, VoiceOver, rotation, and keyboard dismissal. Relocation to the Week Board remains explicitly deferred.

Note toolbar acceptance: verify the saved Note shows Back / Details / Attachments / Share / Add along the bottom, with only one bookmark at the top and no inline Show Details row. Details must reveal and scroll to retained fields; hiding it returns to the writing area. Add Checklist must still focus the new item rather than jump to the start of Details. The paperclip must open existing thumbnails, allow preview/removal and adding attachments, and leave remaining thumbnails visible in the main Note. Test empty and populated galleries. Share must preview current edited title/body and attached web links, excluding local media and hidden metadata; canceling must leave the Note unchanged. On a device, verify Messages/Mail where configured, keyboard-open behavior, safe-area placement, portrait/landscape, accessibility text sizes, and VoiceOver labels. The rightmost Add menu modifies the current Note; it does not create another Note.

Note creation-date acceptance: open New Note from both Library and an open personal List and verify localized date/time appears immediately below its title before Save. Wait, edit text, change destination, and retry a failed Save; the displayed creation time must stay fixed and match the saved Note. Cancel must persist nothing. Verify the composer remains scrollable with large text, landscape, and the keyboard open. Relaunch, edit title/body, move it to another List, switch Card/Note presentation, and archive/restore; the original creation time must remain unchanged. Older undated Notes must show no invented date, including after conversion. New Card creation followed by **Appearance → Display as → Note → Save** must show the Card's original creation time. Verify the display in 12/24-hour settings, another locale/time zone, large text, and VoiceOver. Creation time must not alter start/due dates or appear in shared text. Automated tests cover draft timestamp retention across selection/save failure/retry, legacy missing-key decoding/omission, malformed timestamp rejection, creation-time bounds, Codable round trips, editor snapshots, collision moves, and persistence/archive retention.

Board-presentation tests verify exact Standard/Overview widths, portrait/landscape capacity, invalid/narrow geometry, accessibility sizing, and local preference persistence without changing saved Board/collection snapshots. Hosted card tests measure actual content-fitting heights and accessibility growth. Hosted Board re-layout checks retain active/archived content and bookmarks without requesting a Board save. These tests do not replace physical rotation, modal-draft, gesture, or VoiceOver checks listed in [Board Presentation](../Doc/Board-Presentation.md).

Single-list collection width regressions check exact full-viewport Standard widths while retaining Week/multi-list caps, Overview sizing, and accessibility behavior. A hosted personal-collection adapter test compares actual native card-container widths for List versus Board collections in portrait/landscape-sized viewports and both presets, with unchanged synthetic snapshots. Visually verify single-list collections, multi-list Boards, large text, and rotation on a device.

Card-layout regressions also compare short/tall height proposals and measure actual navigation-linked List rows to catch excessive vertical expansion in the scrolling container. Landscape root-toolbar appearance and keyboard overlay behavior still need a hands-on check.

Week navigation coverage opens a synthetic Card Detail in the real hosted navigation stack, changes the explicit Week-root request, and checks that the stack returns to the Board root without changing card records or bookmarks. On-device acceptance should tap Week from Card Detail, switch away and return through Week, and verify current edits and list position remain intact.

Library row coverage hosts a long synthetic collection title at portrait/landscape widths and checks content-fitting growth at accessibility text sizes. A hosted Library regression checks exact native List item counts with populated Week data, active/archived personal collections, a separate restored Week Board, and an empty Library: one Saved shortcut plus personal rows or the empty-state row appear, and snapshots remain unchanged. On device, activate the Library Saved shortcut and verify it selects the existing Saved tab, including during Library search/edit mode, without creating a collection. Current Week navigation and archive/deletion actions belong to the Week tab, not Library. On-device acceptance still needs Library navigation, search, create/cancel, edit/reorder, Saved restoration, VoiceOver, and both landscape directions. This presentation update does not introduce standalone notes or a new persistence format.

Personal-list example tests verify all six template names, the 5–20-card requirement, distinct card IDs, ownership, empty date/personal-media/assignment fields, and Codable round trips. Three examples now include one original bundled cover each. Isolated-store tests check draft creation has no writes, repeated selections receive fresh collection IDs and collision-safe titles, renaming preserves card identities, and explicit append/save preserves retained collections and Week bytes. These model tests do not establish sheet dismissal or Cancel/Save interactions; exercise both Examples entry points, preview/select, cancel at each stage, repeated insertion, and narrow/large-text button layout on device.

Cover tests verify backward-compatible decoding and omitted nil keys; explicit photo-only selection; missing-ID/video/link/divider rejection; removal without fallback or photo deletion; archive/restore and independent-copy retention; actual bundled-resource loading; a synthetic 2400-by-1600 photo downsampled to exactly 960-by-640; and bounded Standard/Overview hosted rows with isolated visibility preferences. The synthetic API seed test verifies local cover and illustration metadata are omitted without contacting a server.

Cover device acceptance: verify an uncovered Card has no inline Card Cover section, empty preview, or setup prompts, and a Note has no inline cover controls in writing or Details. Open upper actions (ellipsis) → Appearance → Card Cover to browse the library, choose an attached photo, or add a photo as cover. Verify selecting a cover shows its Card preview, while removing it hides the preview without removing the attachment. Add a new photo as a cover, choose/change an existing photo using the visual chooser, cancel selection, remove the cover from settings and row menus, remove selected/unrelated attachments, hide/re-enable covers in Board Settings, relaunch, copy a list, and archive/restore through Week and personal collections. Close the settings during a photo import and verify completion still updates the card. Check large photos, unavailable files, photo-transfer errors, Remove Cover or replacement during a pending transfer, deletion with an in-flight import, landscape, large text, and VoiceOver. Automated model/layout checks do not establish picker or gesture behavior.

Offline library coverage verifies exactly six categories of eight illustrations, no missing/duplicate category membership, and all 48 files in the actual app bundle. Each decodes at exactly 960-by-480 pixels with distinct PNG bytes; total artwork stays below one MiB. The original three enum cases retain their names/order for demo compatibility.

Selection regressions cover all 48 choices, matching-attachment UUID reuse, personal-photo retention, replacing/removing/reselecting covers, unchanged descriptions, archive Codable round trips, independent copies, and divider rejection. Hosted library checks exercise narrow/landscape/accessibility layouts without selecting or attaching anything.

Library device acceptance: open Browse Cover Library from Week and personal card details, browse all six filters and All Covers, scroll to the last image, Cancel without changes, select/replace/remove/reselect, hide/re-enable row covers, and relaunch. Check retained photos, archive/restore, copying, large text, both landscape directions, VoiceOver category/preview/current-cover labels, and replacing a photo import that is still in flight. Hosted layout/model tests do not establish taps, sheet dismissal, or VoiceOver behavior.

Historical artwork-only validation on October 5, 2026 passed two focused bundle/demo tests before the chooser was implemented. That initial 27-image payload was 591,408 bytes; the completed 48-image payload is 978,105 bytes. Neither figure represents App Store download size.

Cover gallery acceptance: select a cover with other photo/link/video attachments present and verify only the selected cover's thumbnail is omitted from the main Card gallery. With only a cover attached, verify no empty Attachments section appears. Change/remove the cover and verify the old photo returns to the gallery, all attachment references survive relaunch/archive/restore, and Note galleries remain unchanged. Invalid or missing cover references must not hide unrelated attachments.

Completed Cover Library validation on October 5, 2026: the focused run with `-only-testing:PlenactTests/PlenactBoardDocumentTests` passed **62 tests, 0 failures**, and the full command below passed **81 tests, 0 failures**. App/test targets built, the 48-image contact sheet was visually reviewed, editor diagnostics reported no errors in changed Swift files, and `git diff --check` passed. This local feature did not access a live service; PHP checks were not rerun. New chooser interactions and VoiceOver still require device acceptance.

## Running Tests

Card-drag coverage checks canonical-record retention, cover and personal-file metadata, archive/bookmark preservation, stable-ID insertion into empty/populated lists, same-list boundaries/no-ops, atomic rejection of stale/missing/divider/archived/ambiguous sources, and Week/personal-store reloads with an independent Board. Geometry checks exact row midpoints in a nonzero-origin global viewport, outside/gap/nonfinite locations, empty targets, and unmeasured rows in long lists. Pointer, viewport, list-panel, and card-row measurements share global coordinates. Hosted Standard/Overview/accessibility layouts verify that actual card cells have enabled `UIDragInteraction` sources and insertion markers do not add native reorderable rows or mutate records. Native-source tests verify token-only provider data, once-only session cleanup, and survival of source virtualization until session end. Existing horizontal edge-threshold and Board re-layout tests also apply.

Card-drag device acceptance: hold the card itself (there is no longer a hand-shaped handle), move between lists in both directions, drop before/after cards and into an empty list, reorder in the same list, and hold at both horizontal edges across multiple lists. A native whole-card preview is now expected; a highlighted destination and insertion line distinguish a supported cross-list drop. Verify that ordinary scrolling, card taps, completion, menus, swipe deletion, and explicit Reorder cards mode still work. Check cancellation outside the Board, interruption/backgrounding, rotation, preset changes, and leaving the screen; canceled gestures must not move anything. Relaunch Week/personal Boards and inspect Saved, cover/attachments, checklists, dates, labels, members, comments, and archives. Check both landscape directions, large text, Reduce Motion, and VoiceOver's Move to List alternative. Custom edge scrolling is horizontal; scroll long lists vertically before dragging. Hosted/model tests do not establish actual touch recognition or scrolling behavior.

Card-drag validation on October 5, 2026: the focused Board run passed **68 tests, 0 failures**; the full suite passed **87 tests, 0 failures**. After the October 6 device-reported release bug, the same focused and full commands passed again: **68** and **87 tests**, zero failures. App/test targets built, editor diagnostics reported no errors in changed Swift files, and `git diff --check` passed. The fix puts pointer and measured destination frames in global coordinates, validates the actual release point, and removes the competing gesture-state cancellation callback. An intermediate build failed on an untyped infinite-width test fixture; using `CGFloat.infinity` resolved it before the successful full run. Xcode's no-AppIntents metadata notice remains unchanged. No live service was accessed and PHP checks were not rerun for this local feature. Touch gestures, interruption handling, edge scrolling, and VoiceOver actions still require device acceptance.

October 6 video follow-up: the supplied simulator recording shows the drag preview following the finger and the horizontal Board auto-scrolling, but the original card remains in Monday after release over Tuesday. Inspection found a per-handle `onDisappear` cancellation that could terminate the Board-owned drag if SwiftUI removes/virtualizes the source row during auto-scroll. That row-local cancellation was removed; cancellation remains owned by Board-level disappearance, backgrounding, viewport/presentation changes, and gesture release. The full iPhone 15 Pro Max suite passed again: **87 tests, 0 failures**. This identifies and removes a concrete cancellation path, but automated tests cannot reproduce the simulator gesture; owner must verify a successful cross-list drop on-device.

October 6 second recording (historical handle implementation): the preview is a snapshot of the entire card rather than the custom floating title, and the final frames show the original card reordered within Monday. This is evidence that native List reordering is handling the gesture instead of the cross-list handle. Native reordering was explicitly disabled outside Reorder cards edit mode, and its callback also guards that mode. The focused Board command passed **68 tests, 0 failures**, but the third recording showed body-drag attempts no longer moving cards. The owner then approved replacing handle-only dragging with whole-card native dragging. Prior passing model/layout tests did not establish the actual gesture path.

The whole-card implementation installs an app-restricted native `UIDragInteraction` on each task row's content container and matching drop destinations on Board list panels. It does not replace card data or save during hover. A process-only random Board token identifies the drag; native session callbacks report pointer positions and end cancellation. Begin and update callbacks are separate so an interrupted session cannot reclaim canceled Board drag state. The source coordinator stays alive with the local drag item even if the row leaves the viewport. Two additional tests cover native-source lifecycle and token payload; the hosted-row test now verifies actual installed drag interactions. Physical/simulator touch acceptance remains unverified.

Whole-card validation on October 6: `xcodebuild test` with the focused Board selector reported **70 tests, 0 failures**, and the full command reported **89 tests, 0 failures**, including the hosted interaction-installation checks. Both commands stalled after reporting suite completion and were stopped; neither produced a final `TEST SUCCEEDED`/successful runner exit. The first compile failed because `UIDragSession.location(in:)` requires a view; querying the source window corrected it before tests ran. Editor diagnostics were unavailable for the final run because no VS Code client was connected. `git diff --check` passed. The runner teardown stall and real touch/drop acceptance remain unverified; do not describe these runs as clean command completions.

October 6 fourth recording: destinations highlight but cards do not move after release. Inspection identified an incorrectly named optional UIKit session-end callback; it is now `dragInteraction(_:session:didEndWith:)`, with a regression asserting its Objective-C selector is registered. SwiftUI drop delegation was replaced by a native list receiver that validates the local drag item's source coordinator and Board token. Visible rows share one retained receiver per collection; collection-view drop callbacks also forward into canonical movement. Explicit reorder mode disables that receiver and restores the original collection drop delegate. A new drop regression exercises actual receiver logic through movement into an empty destination and rejects foreign/ended sessions. Hosted tests assert both receiver installation/count and collection drop-delegate registration.

Validation of this revision: an initial incremental link failed on stale initializer symbols; `xcodebuild clean test` rebuilt the targets and exposed a missing receiver in the accessibility layout when Add card was offscreen. Visible-row installation corrected that test. The final focused Board command reported **71 tests, 0 failures**, but again stalled after reporting suite completion and was stopped. The full suite was not rerun for this revision. The changed active Board/test files pass scoped `git diff --check`; separate concurrent edits in legacy `Src/Models.swift` were not changed. Physical drop completion and session termination remain owner acceptance checks.

### Current acceptance status — October 6, 2026

The fifth owner-supplied recording confirms cross-list movement of “Review the week ahead,” movement of “Plan Monday priorities” into Monday, same-list repositioning, and cleared preview/highlight with ordinary scrolling after release. The owner subsequently reported completing testing on a real iPhone successfully. These are owner-observed interaction results, not an automated XCTest run. Physical drop completion and drag-session termination are now confirmed; the earlier unverified statements above describe historical revisions.

The owner did not enumerate individual relaunch, VoiceOver, orientation, or interruption checks in that report, so those acceptance cases remain individually unrecorded. After registering the custom drag type, the focused native-source declaration test passed **1 test, 0 failures**, and the full simulator command below passed **90 tests, 0 failures**, including **71 Board tests**, with `TEST SUCCEEDED` and exit code 0. The earlier runner teardown stall did not recur in these runs; its historical reports above are retained. `plutil -lint Src/Info.plist` passed, editor diagnostics reported no errors in the plist/test changes, and scoped `git diff --check` passed without modifying the owner's intentional whitespace in legacy sources.

The native drag's custom `com.plenact.local-board-card` identifier is declared under `UTExportedTypeDeclarations` in the app's active Info.plist, conforming to `public.data`. The native-source regression checks this declaration in the actual built app bundle. This registers the type with iOS; it does not change the process-only token representation or app-restricted drag session, and does not enable data sharing or synchronization.

Use the shared `Plenact` scheme with an installed iPhone simulator:

```sh
xcodebuild test -project Plenact.xcodeproj -scheme Plenact \
  -destination 'platform=iOS Simulator,name=iPhone 15 Pro Max' \
  -parallel-testing-enabled NO
```

Discover locally installed destinations with `xcodebuild -showdestinations -project Plenact.xcodeproj -scheme Plenact`

Archive/delete validation on October 5, 2026: the full command above passed **72 tests, 0 failures**. The focused run adding `-only-testing:PlenactTests/PlenactBoardDocumentTests` passed **53 tests, 0 failures**.

Card-cover validation later on October 5, 2026: the final full command above passed **78 tests, 0 failures**, including **59 Board tests**. An intermediate focused run passed **58 Board tests** before the additional large-local-photo regression. Editor diagnostics reported no errors in the changed Swift files, and `git diff --check` passed. Xcode emitted its metadata-extraction notice because these targets do not depend on AppIntents. No live service was accessed; PHP contract checks were not rerun for this local Swift feature.

Keep persistence fixtures focused on compatibility contracts. Do not use real customer, health, or private board data in tests

### Mixed display-format regression checks

`testDisplayFormatsOverrideLegacyDividersWithoutChangingRetainedContent` checks missing/invalid metadata, explicit dash-divider overrides, complete-content round trips, and relocation. `testMixedDisplayFormatsPersistMoveRenameAndArchiveWithIndependentDefaults` checks mixed Lists, default changes, movement, archive/restore, rename, both isolated local stores, and retained photo references. `testHostedMixedDisplayFormatsAndPicturePlaceholdersDoNotMutateRecords` hosts all four formats at standard/accessibility text sizes and captures Picture/placeholder rows. Hosted layout tests do not establish actual taps, gestures, VoiceOver, nested picker behavior, or device acceptance.

Picture row regressions verify natural-aspect height across standard/Overview densities, blank/retained titles, accessibility text, and two widths: there is no footer or internal padding, while existing outer row margins remain. Starter/Example Week checks verify three explicit bundled Picture covers, retained actions/titles, unique IDs, no personal media filenames, and Codable round trips. Existing Gallery and demo-seed checks retain the separate Gallery content and strip all local Picture/media metadata from the dormant demo payload. Device VoiceOver and tapping still need hands-on acceptance.

## Native source backup — Model 1.0 preparation

`LegacyWorkspaceExportTests` passed seven focused iOS simulator tests on October 24, 2026. They use isolated preference suites and temporary synthetic media: absent/registered stores, corrupt/recovery bytes, unknown-key review, all four media roots, symlink refusal, native version/type checks and missing/unsafe references. This proves saved-source preservation boundaries, not complete portable conversion or recovery. See [iOS export milestone](../Doc/Strategy/Architecture/User-Data-Model/iOS-Migration-Export.md) for Files-provider and interruption acceptance.

## Native migration preview

`MigrationPreviewTests` adds 15 isolated cases alongside the seven source-backup tests: stable qualified IDs, stale/invalid journal protection, exact writing and category references, native preference types, integrity/recovery blocking, local lifecycle classification and resumed backups. Actual Swift output is attached as `native-migration-records.json` for independent schema checking with `Tools/UserDataModel/validate_native_preview.py`. All 22 focused tests passed. Full workspace/account conversion and real-device Files acceptance remain pending.

## Simulator source recovery

`LocalBackupRestoreTests` adds six isolated review/restore/undo cases. They run with 22 source-backup/migration regressions and two existing dataset recovery tests (30 total). No personal source ZIP is imported by these tests. See [owner-driven recovery acceptance](../Doc/Strategy/Architecture/User-Data-Model/iOS-Local-Restore-Test.md); Files and live navigation acceptance remain manual.

## Expanded canonical content preview

`MigrationContentTests` adds ten cases covering the complete nested content slice, all six bundled templates, independent template owners, source preservation/retries, explicit timezone context, raw projection conflict, unknown fields, prevented example seeding, pinned DST transitions, journal v1→v2 compatibility, null/empty distinctions and rejection of ambiguous source identities. The combined focused native run passes 40 tests. Actual emitted Records/ContentGraph/date-case attachments pass independent Python/schema checks; the full synthetic fixture emits 172 records. See [current content evidence](../Doc/Strategy/Architecture/User-Data-Model/iOS-Content-Migration.md).


## Label and personal-selection preparation

Supported User Data Model versions: 1.0. Three additional content tests cover absent-catalog fallback provenance and stable IDs, owner-qualified bookmark/importance merging, orphan/projection review, legacy one-star defaults, invalid levels and ambiguous template owners. The focused native suite now passes 43 tests, and model/tooling checks pass 71 tests. Independent validation accepts the actual 179-record default-catalog fixture and its separate bookmarked three-star selection draft. Account binding and full workspace conversion remain pending.


## Calendar and template metadata preparation

Supported User Data Model versions: 1.0. Four additional native cases cover exact Week/template mappings and stable retry IDs, invalid calendar values, invalid template values and authoritative cross-Week checklist overrides. The focused suite now contains 47 passing native tests; independent model/tooling checks contain 74 passing tests. Actual emitted 181-, 188- and 192-record synthetic slices pass schema/relationship checks. See [metadata evidence](../Doc/Strategy/Architecture/User-Data-Model/iOS-Calendar-Template-Migration.md). Real exported snapshots still require owner-driven review; full workspace conversion remains pending.


## Verified original files and Asset preparation

Supported User Data Model versions: 1.0. `MigrationAssetTests` adds four isolated tests for exact originals, drawing dependencies, stable retry IDs, missing files, tampered/undeclared/symlink media and cyclic relationships. The focused suite now passes 51 native tests; the model/tooling suite passes 77 checks. Independent verification compares nine actual emitted original files, all content field references and four unreferenced originals. Audio/video inputs are signature probes, not playback tests. See [Asset evidence and limitations](../Doc/Strategy/Architecture/User-Data-Model/iOS-Asset-Migration.md).


## Profile/preferences and Today shortcuts

Supported User Data Model versions: 1.0. `MigrationSettingsTests` adds five isolated cases for saved/default precedence, explicit false/zero/null, stable draft identities, profile/avatar preservation, owner-qualified shortcuts, legacy compatibility and safe source review. The focused suite passes 56 native tests and 80 model/tooling checks. Actual synthetic output is independently compared with source values, journal mappings and avatar bytes. See [settings evidence](../Doc/Strategy/Architecture/User-Data-Model/iOS-Settings-Migration.md).


## Studio and global appearance preparation

Supported User Data Model versions: 1.0. `MigrationStudioTests` adds four isolated cases for surfaces/materials, online credit, shared originals, exact style/palette/order preservation, stable IDs, absent stores, malformed source and explicit global/order mapping gaps. The focused suite passes 60 native tests and 83 model/tooling checks. Synthetic source/output/identity/file attachments support independent verification. See [Studio evidence](../Doc/Strategy/Architecture/User-Data-Model/iOS-Studio-Migration.md).


## Daily plans and review history

Supported User Data Model versions: 1.0. `MigrationPlanningTests` adds five isolated cases for historical snapshots, all review actions, owner/creation-qualified references, deleted/reused IDs, null/empty history, independent objectives, source presence and invalid data. The focused suite passes 65 native tests; model/tooling passes 86 checks. Actual five-record planning output is independently compared against source values and record relationships within a 46-record synthetic snapshot. See [planning evidence](../Doc/Strategy/Architecture/User-Data-Model/iOS-Planning-Review-Migration.md).


## Additive Model 1.1 appearance representation

Supported User Data Model versions: 1.0 base and working 1.1. Three additional Studio cases verify exact authored library order, explicit absent/empty metadata, separate versioned record streams and non-destructive journal format-3 upgrades. The focused suite passes 68 native tests and 93 model/tooling tests. Actual new records, source values and original files validate independently; frozen 1.0 contract hashes remain unchanged. See [versioned definition](../Doc/Strategy/Architecture/User-Data-Model/Version-1.1.md).


### Native portable test package

Supported User Data Model versions: 1.0 base and working 1.1. `MigrationStudioTests.testCombinedPortableTestPackage` prepares a combined synthetic native workspace and retains package assembly, manifest and original blobs as XCTest evidence. `testPortablePackageRejectsSourceReview` verifies unknown saved data blocks preparation. The focused migration/source-recovery suites pass 70 tests; independently validate exported attachments with `Tools/UserDataModel/check_synthetic_assembly.py --native-package`. No personal workspace is imported and these tests do not prove portable application recovery.


### Isolated portable installation

Supported User Data Model versions: 1.0 base and working 1.1. The combined `MigrationStudioTests` fixture exercises isolated portable installation, fresh-instance reopen, undo, retained state and failure-before-activation. `testPortableUndoRejectsCorruptPreviousGeneration` verifies corrupted undo data cannot change activation. The focused native suite passes 71 tests. These tests use only temporary synthetic stores; main app-model import and power-loss recovery are not claimed.


### Editable content reconstruction

Supported User Data Model versions: 1.0 content and working 1.1 package input. `MigrationContentTests.testPortableContentReconstructsEditableModels` checks actual editor models, nested/history/file values and stable retained aliases. `testPortableContentRejectsUnknownFieldsAndMissingFiles` checks unsupported fields, unresolved originals and ambiguous civil-time context. The focused native suite passes 73 tests. Full active-workspace integration is still pending; these tests do not use personal data.


### Editable calendar and metadata

Supported User Data Model versions: 1.0 base and working 1.1 appearance. Native tests now compare calendar/template metadata, profile/effective settings, shortcut ownership and Studio/ordered-artwork projections with isolated source-model oracles. Importance/bookmark projections use the retained Card alias map. The focused native suite passes 76 tests. Planning/review reconstruction and complete main-workspace activation remain pending.


### Editable planning and staged originals

Supported User Data Model versions: 1.0 base and working 1.1 appearance references. `MigrationPlanningTests.testEditablePlanningReconstruction` covers historical text, nullable check-in history, decision/objective snapshots, unavailable links and reminder intent without executing actions. `MigrationStudioTests.testVerifiedNativeMediaStaging` covers exact original bytes, collision-free names, source preservation, overwrite refusal and corruption detection. The focused native suite passes 78 tests. Complete candidate activation is not part of this checkpoint.


### Protected editable activation and format-two recovery

Supported User Data Model versions: 1.0 base and working 1.1; native backup formats 1/2. `MigrationStudioTests.testProtectedEditableWorkspaceActivationAndRecovery` checks a visibly different isolated destination, coordinated import, exact retained metadata, format-two capture/review/source restoration, full undo, retained post-import history and injected installation-failure rollback. The focused native suite passes 79 tests. Personal Simulator installation is user-driven. Fresh canonical export after native edits is not implemented.


The protected portable activation/recovery test now also exercises edited export and native reconstruction with stable aliases, title/description/history changes, null removal, completion, stale-copy rejection and unsupported structural edits. `EditedPackage-*` attachments support independent `check_synthetic_assembly.py --edited-package` validation. Supported versions: 1.0 base and working 1.1; synthetic isolated containers only.


Structural portable export coverage (supported versions: 1.0 base and working 1.1) reserves native identity ranges, tests canceled reservations, uses the real Card factory/default checklists, creates a List/Card, moves and reorders within an existing owner, and verifies repeated export plus fresh native installation/re-export with identical canonical bytes. `StructuralPackage-*` artifacts support independent `--structural-package` validation. These are synthetic container tests; owner-operated structural acceptance is separate.


Rich structural export coverage (1.0 records within working 1.1) now adds a new PNG/cover/caption, comment, four checklists/progress, completed state, bookmark, legacy one-star importance and history. Independent structural-artifact checks verify the richer content and exact originals. New original modification and unsafe comparison filenames fail closed. Fresh installation/re-export must preserve canonical assembly bytes; all containers and photos are synthetic test fixtures.


### Existing imported Card edits checkpoint

Supported models: 1.0 records and working 1.1 package composition. Edited export now reconciles existing Card comments, checklists/progress, members, reactions, appearance and attachment metadata/covers while retaining identities and untouched canonical fields. Independent original-file checks, clearing and fresh import/export are covered by 52 affected native tests and 112 Python tests. See [Editable import](../Doc/Strategy/Architecture/User-Data-Model/Editable-Import.md) for scope and remaining Step 1 work. This does not enable cloud synchronization.


Existing List metadata export (1.0 records, working 1.1 package) is covered in the protected editable-workspace acceptance test: rename, subtitle, new-item default and appearance; retained List/Card identities; fresh installation and byte-identical re-export; and clearing authored values. The affected native suite passes 52 tests. Its `ExistingListPackage` attachments are independently checked by the tooling's `--existing-list-package` mode.


Saved preference reconciliation uses synthetic content-density and Today Focus row-count edits in the protected editable-workspace test, followed by native reconstruction, fresh installation and byte-identical re-export. `PreferencesPackage` attachments feed the independent `--preferences-package` checker. Profile-detail and Studio edits remain outside this slice.


Automatic Week rollover acceptance adds a dated Week containing a Card whose local number overlaps a retained Card, verifies saved preferences and the untouched source calendar, then checks repeated export and fresh import/re-export byte identity. `RolloverPackage` evidence is checked independently with `--rollover-package`. Only isolated synthetic containers are used. Supported definitions remain 1.0 records in working 1.1 packages.


Personalization acceptance covers profile creation with a new original avatar, Studio photo wallpaper/defaults, saved-look addition/order, Week defaults, fresh import/re-export, existing-profile edits and clearing avatar/wallpaper/library. `PersonalizationPackage` evidence independently validates all records and six original files; the seven-bookmark rollover package is also checked after personalization. All data is synthetic and isolated.


Review-rhythm edited export adds a separate `MigrationStudioTests.testReviewRhythmEditedExport` case in `MigrationPlanningTests.swift`, sharing the isolated Studio fixture rather than extending the combined activation test. Synthetic new/default and retained/edited stores cover all seven settings, retained/deterministic identity, unchanged daily-plan writing, source/runtime immutability, strict field/range rejection, fresh import and identical re-export. The affected native suite now includes `MigrationPlanningTests`: 59 tests pass. `NewRhythmPackage` and `RetainedRhythmPackage` attachments include assembly, manifest and original blobs for independent `--rhythm-package` validation. No personal data or notification scheduler is used.


`MigrationPlanningTests.testDailyPlanEditedExport` covers daily writing, check-in/mood history, new dates, clearing, unchanged canonical fields and other stores, strict reference provenance rejection, source/runtime immutability, fresh import and identical re-export. Initial package references are resolvable with exact synthetic Card creation seconds; existing migration cases retain unavailable/reused/fractional reference coverage. Evening-review changes and retained-plan removal remain rejected. The affected native suites pass 60 tests; tooling passes 112. `DailyPlanPackage` assembly/manifest/blob attachments support independent `--daily-plan-package` checks (zero synthetic originals). No personal data is used.


Daily-plan precision regression now uses a submillisecond save/check-in timestamp that reproduced the owner's unsupported-export failure. It verifies canonical millisecond reconstruction, identical re-export and byte-exact frozen/native-backup preferences. `testDailyTimestampComparisonPrecision` checks scoped comparison, changed milliseconds and authored content/count differences. The affected suite passes 61 native tests; tooling remains 112, with independent updated DailyPlanPackage validation passing. Personal archives are not fixtures.


`MigrationPlanningTests.testEveningReviewEditedExport` separately covers creation/reflection edits, achievements, retained action history plus a dated decision, stable IDs/order, submillisecond timestamps, unchanged other daily/native data, frozen evidence, fresh import and identical re-export. Clearing and malformed nested values are checked without executing actions. Shared `portableFixture` avoids repeated setup. All 62 affected native and 112 tooling tests pass. `EveningReviewPackage` attachments independently validate with `--evening-review-package` (zero synthetic originals).


`MigrationPlanningTests.testWeeklyReviewEditedExport` covers new/retained weekly writing, priorities/action history, progress/completion, real-save timestamp precision, clearing, invalid context/removal rejection, stable canonical identity, unchanged other domains/stores, frozen source/runtime, exact backup bytes and fresh import with identical re-export. The full affected suite now passes 65 native tests, including both synthetic hosted reflection-focus tests; tooling passes 112. `WeeklyReviewPackage` attachments independently validate with `--weekly-review-package` (zero originals). No personal data or action executor is used.


`MigrationPlanningTests.testPeriodicReviewEditedExport` covers periodic writing, stable/new authored UUIDs, independent starting/current objective identity/status/progress, additions and clearing, real-save precision, malformed context/objective rejection, unchanged other domains, frozen source/runtime, exact backup bytes and fresh import with identical re-export. Hosted focus tests dismiss the keyboard before checking the next field's hit target. All 66 affected native and 112 tooling tests pass. `PeriodicReviewPackage` evidence independently validates with `--periodic-review-package` (zero synthetic originals).


`MigrationStudioTests.testTemplateMetadataEditedExport` in `MigrationContentTests.swift` covers retained rename, library order/default selection/clearing, stable canonical IDs/content, unchanged other domains, frozen source/runtime, exact backup bytes, repeated export and fresh import with identical re-export. Unknown fields and unsupported context/removal/default/revision changes reject export. All 67 affected native and 112 tooling tests pass. `TemplateMetadataPackage` evidence independently validates with `--template-metadata-package` (two synthetic originals).


`MigrationStudioTests.testTemplateEditorPresentationSurvivesLibraryReload` in `MigrationContentTests.swift` reproduced immediate template-editor dismissal from duplicate Group-distributed presentations. With one stable anchor, it verifies continued presentation after loading, native Name typing and dismissal without writes using injected isolated defaults. The affected suites plus `PlenactBoardDocumentTests.testPlanningTemplateScreensRenderWithoutSaving` pass 69 native checks. No personal Simulator UI or source data is operated.


`MigrationStudioTests.testNewTemplateEditedExport` in `MigrationContentTests.swift` exercises real Week/Day capture and duplication, borrowed owner UUIDs, overlapping List/Card numbers, copied nested identities and same-owner Card links, photo/cover/caption, focus/default mapping, retained content, exact native evidence, source/runtime immutability and fresh import with identical re-export under independently allocated aliases. `retainedTemplateFixture` shares setup with metadata coverage. Unknown fields and retained-template removal reject export.

Validation passes 68 export/recovery/template checks and two existing hosted focus checks in a separate run, plus 112 tooling tests. A combined run exited in the nested keyboard test; the separate runs passed without claiming a product focus fix. Final same-owner-link coverage passes in a targeted rerun. Logs: `/private/tmp/plenact-new-template-export-final.log`, `/private/tmp/plenact-new-template-focus-final.log`, `/private/tmp/plenact-new-template-linked-final.log`. NewTemplatePackage assembly/manifest/blob evidence passes independent `--new-template-package` checks (three synthetic originals). No personal archives are fixtures.


### Template deletion checkpoint

`MigrationStudioTests.testTemplateDeletionEditedExport` verifies default/all-template deletion, explicit empty-library loading without resurrection, retained live Weeks/media, unchanged source/runtime evidence, exact native backup preferences and fresh import/identical re-export. Direct guards reject a surviving typed reference, pending Card deletion and transferred Card alias. The new-template regression additionally removes a retained rich template without losing its original image file. The latest export/recovery run passes 69 checks, excluding the two previously isolated keyboard-focus tests. Tooling passes 112 checks; independent deleted-template evidence passes with two originals. Owner acceptance remains pending against v15.


### Visible template deletion confirmation regression

`MigrationStudioTests.testTemplateDeletionConfirmationIsPresented` reproduces the missing dialog on the invisible trailing presentation anchor and passes with the dialog on its visible template row. It checks the title, destructive action and unchanged isolated saved data before confirmation/after dismissal. The editor presentation and deletion export/recovery tests also pass (three targeted checks). Personal v16 preserved the template and does not establish deletion acceptance; the owner retry is pending.


### Retained template content isolation

`MigrationStudioTests.testRetainedTemplateContentEditedExport` saves title/details through the checked template store and verifies only the intended Card fields/history change. It covers unchanged live Week/sibling templates/library metadata, stable identities, exact native backup preferences, source/runtime immutability, originals and repeat export/fresh import/identical re-export. History UUIDs/opaque values remain exact; authored history dates use declared canonical millisecond precision. The new test passes, with 112 tooling tests and independent package validation. No production exporter change or new full native-suite count is claimed.


### New retained-template Cards/Notes

`Test/Migration/TemplateEditedExportTests.swift` adds `MigrationStudioTests.testRetainedTemplateItemCreationEditedExport` using the production allocator and checked library save. It covers cancelled reservation consumption, globally distinct imported aliases, authored creation timestamps, Card/Note presentation/order, unchanged retained/live content/library metadata, original preservation, source/runtime immutability, exact native backup preferences, repeat export, fresh import/identical re-export and malformed-runtime failure without draft mutation. All 72 affected native export/recovery/template tests pass; the two previously isolated keyboard-focus tests were excluded from this run. Tooling passes 112 tests and independent package validation passes with two originals. Owner acceptance remains pending from v18.


### Retained-template item deletion

`MigrationStudioTests.testRetainedTemplateItemDeletionEditedExport` covers the existing local overlay for an ordinary template Card: unchanged canonical base, retained List membership, exact native backup preferences, source/runtime immutability, originals, repeat export and fresh import with the item absent/identical re-export. A second baseline verifies a required example-focus reference rejects deletion without changing evidence. The new native test and 112 tooling tests pass, plus independent package validation with two originals. The earlier 72 native checks remain the broader baseline; no production change or new full-suite count is claimed.


### Additive template application/export

`MigrationStudioTests.testTemplateApplicationEditedExport` uses real template application plus the production commit reservation helper and isolated calendar/importance persistence. Two additive applications prove collision-free copied identities, local checklist-link and bookmark/importance translation, fresh nested UUIDs preserved through commit, unchanged source template/library and retained Cards, exact native recovery preferences, source/runtime immutability, repeat export and fresh import/identical re-export. It rejects clearing explicit saved-Week intent and malformed runtime reservation without changing saved calendar bytes. This does not claim full UI transaction coverage. All 74 affected native tests and 112 tooling tests pass; the two previously isolated keyboard-focus tests were excluded from this native run. Independent application-package validation passes with two originals. Owner acceptance is pending from v20.


### Applied-template importance ordering

The application fixture now marks both copied items important and writes selections in descending order, reproducing the owner's Set-order boundary before the fix. `testImportanceComparisonKeepsIdentityAndUnknownValues` verifies frozen order normalization retains duplicate identities, levels and unknown values. The real application test still proves source/runtime immutability and fresh import/identical re-export. All 75 affected native tests, 112 tooling tests and independent application-package validation pass. The two previously isolated keyboard-focus checks were excluded from this native run. Owner retry is pending on the already saved application; no repeat Apply is needed.


### Week-template replacement

`testTemplateReplacementEditedExport` reuses the real application fixture in Replace mode with dated work on two days, archives, undated work and prior bookmark/importance selections. It proves exact old canonical records, precisely scoped local deletion IDs, preserved native archives/undated Lists, independent new links/selections, source/runtime/original recovery, repeat export and fresh import/identical re-export. Initial ambiguous legacy importance is avoided by seeding only after owner-qualified import, without relaxing conversion guards. All 76 affected native tests and 112 tooling tests pass; the two previously isolated keyboard-focus tests were excluded from this native run. Independent replacement evidence passes with two originals. Template-screen rendering also passes after clarified confirmation wording. Owner acceptance is pending from v22.


Day-template application/export evidence lives in `TemplateEditedExportTests.swift`: `testDayTemplateApplicationEditedExport` and `testDayTemplateReplacementEditedExport`. They share the Day/Week application fixture and exercise Tuesday-only changes, neighboring Lists and selections, archives/undated work, copied links and complete native/portable recovery. The focused Day/Week run passes four cases; the existing 77-test broad baseline is separate. Export synthetic attachments and use the Day modes documented in `Tools/UserDataModel/README.md` for independent validation. Personal archives remain outside fixtures.


`ShortcutEditedExportTests.swift` adds `MigrationStudioTests.testTodayShortcutEditedExport`: isolated absent/empty distinction, creation, order/selection changes, six pins, clearing, wrong-owner/unknown/duplicate/missing target guards, and rollover references across three owners. It checks exact native recovery evidence, source/runtime immutability, repeated export, fresh import and identical re-export. Extract its `ShortcutsPackage` attachments for the independent `--shortcuts-package` checker. No personal data is used.


`AppReturnTests` covers the device-local Home-screen return policy with injected monotonic instants and isolated viewport defaults. The return/daily-opening suite passes 12 cases plus four existing viewport/Library checks (16 total). The reset applies only to the active tab after a genuine five-minute background interval, with open work protected. Fresh-process navigation/draft restoration is deferred. The later daily-opening rule selects today's Week List on the first eligible local-day opening, with other fresh launches on Today. Additional daily-opening tests cover midnight/DST boundaries, separate device-local marker persistence, editor/missing-target priority and mounted explicit List targeting. See [return behavior](../Doc/App-Return-Behavior.md) for the precise scope and focused manual check.

Daily overview coverage in `AppReturnTests` checks the 1.25-second visible-time boundary, one-shot consumption, cancellation before/after countdown, stale requests, Reduce Motion fallback, and window-scoped typing observation with observer removal. Personal Simulator state is not used.

Manual Week-template completion coverage in `AppReturnTests` verifies leftmost active List selection independently of day mappings, empty/archived Lists, creation/replacement eligibility, and owner-isolated viewport resets. Day-template and existing-Week additive edits do not request completion navigation. The focused navigation plus template rendering/copying run passes 21 tests (`/private/tmp/plenact-manual-week-tests.log`, temporary).

`PlanSettingsTests` renders the directory, preference modules, Studio directory and reminder editor in an automated-Simulator window. Normal-size pages must fit within 1.5 screen heights; a native toggle must update only the shared draft and survive switching modules. Rendering must not save preferences. Synthetic screenshots are retained as test attachments. The focused run with profile persistence, existing settings rendering and the root navigation size guard passes 14 tests (`/private/tmp/plenact-modular-settings-final.log`, temporary).

Card/Note status-area coverage: `testDetailHeaderCoversStatusAreaWhileScrolling` hosts both presentations with default and colored banner backgrounds, compares the top safe-area pixels at three scroll offsets, and verifies that scrolling emits no edits. The Note snapshot regression also verifies retained history plus title/body history entries while comparing the complete saved payload. On a device, scroll a Card and a Note and confirm their content stays behind the header through the top of the screen.

Library collection deletion Undo: confirmed personal List/Board deletions show a bottom Undo prompt for four monotonic seconds. Undo restores the complete owner at its retained directory position, merges unrelated edits, and persists before publishing. Rapid deletions retain independent deadlines and offer the newest eligible deletion first. Pending owners protect their media references during the window. The snapshot is transient; closing the process ends Undo. Regression tests cover Lists/Boards, active and archived Cards, bookmarks, metadata, order, intervening edits, collisions, missing owners, and the exact expiry boundary. Manual acceptance: delete a disposable Library List, tap Undo within four seconds and verify its content returns; repeat with a disposable Board, then let one notice expire. Week-content deletion retains its existing behavior.

Built-in List subtitle regression: `testBuiltInListSubtitlesUseDistinctConciseDefaults` verifies On the Table, In the Queue and Scheduled use their distinct concise defaults despite sharing owner-local List ID 0. Explicit custom or empty subtitles retain priority; nil-override Codable round trips and unrelated Lists retain their existing behavior. Rendering does not rewrite saved records. Manual acceptance: open each built-in List from Library and check its distinct subtitle.

## Note background portfolio

`testNoteBackgroundPortfolioRotatesAndRetainsPortablePhotos` verifies all 15 bundled images, unique rotation and wraparound, reopened preferences, usable local JPEG bytes, surface Codable round trips, and unchanged rotation after a failed image preparation. `testNewNotesUsePortfolioWithoutOverridingAppearance` covers creation-only defaults, retained selections, explicit Plain preferences, and unchanged Card behavior. These two tests and the existing Studio creation-default and material round-trip tests pass: four tests, zero failures. See [portfolio and generation prompts](../Doc/Design/Card-Background-Portfolio.md).

Primary List removal protection: On the Table, In the Queue, and Scheduled hide Archive and Delete in Library swipes, menus, accessibility actions, open List menus, and archived collection browsers. Cards and Notes remain editable and removable. `testPrimaryListsRejectArchiveAndDeletion` checks rejected operations preserve saved content and bookmarks while ordinary Lists and Boards remain removable; `testPrimaryListColumnsRejectRemoval` checks shared List callbacks cannot bypass the menu protection.

Today quick-add preview: `AppReturnTests.testTodayQuickAddPreviewWaitsForRevealAndReturnsAfterIdle` verifies the 1.5-second boundary begins after the new Card reveal, with cancellation, one-shot consumption, stale-request rejection, and independent daily-opening defaults. It passes alongside the daily deadline, scene interaction observer, and root navigation size tests (four tests total). Manual check: empty Plus opens a Card composer; a typed Plus returns from Week to Today after 1.5 untouched seconds; interacting in Week cancels that return.

Day View Card reordering: a 0.3-second hold on a Card or Note gives its drag priority over List scrolling. A normal swipe still scrolls; dragging near the top or bottom scrolls a long List. Drops use the existing section-aware movement path. Cancellation and source detachment leave content unchanged. `testDayViewDragReordersCardsInLiveList` hosts a dated Day screen and checks gesture installation, a recognized hold surviving marker updates, cancellation, release without usable coordinates, live reordering, and exact content preservation. `testDayCardEdgeScrollingStopsWhenSourceDetaches` checks edge scrolling and cleanup. Week keeps its native drag path.

Interleaved Day scheduling: automatic time order sorts only the timed slots in each section. Untimed and date-only Cards retain manual positions before, between, or after timed Cards. With Day time order enabled, Today Focus follows that normalized arrangement. `testUntimedDayCardsCanMoveAroundTimedCards` verifies all three placements through real movement, normalization, and Codable reopen; the existing time-order tests cover rescheduling, equal times, section boundaries, and opt-out.


## Optional completion reflections

Cards and Notes record each new check-off as a distinct completion. Their upper actions menu offers
**How did it go?** while checked, with an optional 1–5 experience rating and a short reflection.
Save is explicit; Cancel leaves the completion intact without changing feedback. A failed checked
save retains the sheet draft. Reopening preserves earlier experiences; checking again begins unrated.
Legacy checked items have no invented completion time. Locked items expose history without editing.

Completed previews retain subdued titles, add a quiet outline and a footer completion/reflection
indicator, and keep their list position. Note body formatting and scheduling remain unchanged.
**Info & History** includes completion experiences. Captured templates exclude both reflection data
and source revisions; applied routines begin fresh.

Native storage and portable interchange retain completion experiences through a deterministic opaque
`plenact.completionEvents.v1` history carrier. This uses the existing history schema; it does not add
a canonical record field or claim other clients can display/edit reflections yet. The iOS decoder
extracts the carrier from visible revisions. Native backups retain the exact encoded source bytes.
The end-to-end rich Card export regression checks restored completion context as well as media.

Manual beta checks:
- Check a Card and a Note from their normal list/Today entry points; no reflection prompt interrupts.
- Open the completed item, upper ellipsis → How did it go? Save a rating, text, or either independently.
- Cancel a draft; reopen and confirm only previously saved feedback appears.
- Relaunch and reopen; confirm rating, reflection, and completion time remain.
- Uncheck and recheck. Add another reflection; inspect both experiences in Info & History.
- Capture/apply a routine; confirm the new instance has no feedback or completion state.
- Check narrow/large-text layouts, VoiceOver, keyboard dismissal, dark mode, and Note body formatting.

Automated model/editor coverage is in the `testCompletionReflection…` methods of
`PlenactBoardDocumentTests`. These tests do not replace physical menu, keyboard, or gesture checks.


Validation on December 6, 2026: the final app/test build and nine focused completion, reflection,
portable-History round-trip, revision-grouping, and checkmark-reset tests passed with a successful
runner exit. The initial broad run executed 695 cases; 86 cases failed. An isolated untouched HEAD
run executed 688 cases; 84 cases failed (158 assertions/errors, including 31 unexpected failures).
The two additional failing cases concerned revision grouping and checkmark-reset Undo; both were
corrected and passed in the final focused run. No final full-suite rerun was performed after those
corrections. The repository-wide suite is not green; existing migration, layout, capture, and related
failures need their own investigation. Actual menu/keyboard/VoiceOver behavior remains manual beta
acceptance. No live backend, account, personal Simulator installation, or TestFlight release changed.


### Completion reflection invitations

Accepted check-offs in Card/Note detail, Today's Focus, Day/List views, and Week/Board views now offer
an optional **How did it go?** banner. It opens the reflection editor without requiring feedback.
Dismissal or the shared two-second timeout leaves completion intact; VoiceOver keeps the invitation until
explicit dismissal or navigation. Undo/unchecking invalidates the banner, and stale saves recheck
the current completion identity. Today's Focus combines feedback with its matching Undo notice. Banner overlays
do not resize or reorder lists. Past-day invitations appear only after the confirmation is accepted.

Manual checks: repeat the three reported check-offs (open Card, Today's Focus, Day row), then Week.
Tap the banner and save optional feedback; dismiss/ignore another and confirm it remains complete.
Undo or uncheck before tapping; the invitation must disappear. Recheck and ensure a fresh experience.
Check the last Focus item with its celebration and Undo, large text, VoiceOver, and keyboard behavior.

Invitation validation on December 6, 2026: app/test build and nine focused request, live-merge,
refused-owner, reflection persistence/portable round-trip, revision, template, and checkmark-reset
tests passed with `TEST SUCCEEDED`. Physical banner placement, tapping, timeout, VoiceOver, and the
three reported entry paths remain manual acceptance checks. The known broad-suite baseline failures
above were not rerun for this presentation follow-up.


Today's Focus now combines the matching check-off, Undo, and optional reflection action into one
notice. It uses a shared two-second lifetime when feedback is offered; dismissal closes the whole
notice without changing completion. VoiceOver disables automatic expiry. Other completion paths
retain their standalone reflection invitation. Check that only one notice appears after a Focus
check-off, both actions target that same item, Undo retains saved feedback, and the final-item
celebration remains usable. Narrow/large-text layout and sheet interaction remain manual checks.

Combined-notice validation on December 6, 2026: app/test build and six focused Undo, reflection,
invitation, stale-request, and refused-owner checks passed. Device layout and action tapping remain
manual acceptance. No full-suite rerun was performed for this presentation change.

Timing correction: all completion invitations now use `CompletionReflectionRequest.displayDuration`
(two seconds) and a shared 0.2-second fade. Previously only Today’s combined notice had been
shortened; Day and detail invitations still used ten seconds. Check Today, Day, Card/Note detail,
and Week/Board on device; the fade follows the two-second hold. VoiceOver prevents auto-expiry.


Saved completion ratings/reflections now appear at the top of the item's Activity section under
All Activity or Card Activity. Comments-only filtering excludes them. Entries show the actual
completion time (or an explicit unknown time), rating and/or plain reflection text. Check-offs without feedback appear as **Marked complete**. Earlier experiences remain after reopening. Editing feedback updates the
same event rather than duplicating feed entries. Existing Activity collapse/layout settings apply.
Check saving feedback while the Card remains open, reopening/relaunching, rating-only/text-only
feedback, multiple completion cycles, the Activity filters, and large text. History remains available.

Activity-reflection validation: app/test build and four focused saved-event ordering, deduplication,
checked-save, portable-history round-trip, and reopening regressions passed on December 6, 2026.
Activity row appearance and filter/collapse interaction still require hands-on verification.


Unchecking a completed Card or Note now records a dated **Marked incomplete** Activity entry.
Each completion retains its own later uncheck and optional feedback. Repeatedly assigning false does
not create another entry; rechecking starts a separate completion cycle. Legacy checked items get
only the real uncheck time, without an invented completion time. Checkmark Reset/Undo continues to
restore its original metadata without manufacturing experiences. All Activity/Card Activity show
these entries, newest first; Comments-only excludes them. Verify unchecking from detail, Focus, Day,
and Week, then relaunch and inspect Activity alongside any earlier reflection.

Uncheck-activity validation on December 6, 2026: app/test build and seven focused completion-cycle,
legacy-time, reflection, portable-history, reset, and Undo regressions passed with `TEST SUCCEEDED`.
Actual row rendering and unchecking through each UI entry point remain manual acceptance checks.

Every recorded completion now appears in Activity, even without a rating or reflection. Adding or
clearing feedback updates that completion's existing row identity and original timestamp. Legacy
items with no recorded completion time do not gain fabricated check-off entries. Verify immediate
Marked complete display, ignored reflection prompts, later feedback editing, and relaunch persistence.

Unrated-completion Activity validation: app/test build and five focused completion-display, stable
row-identity, reopening, legacy-time, and portable-history regressions passed on December 6, 2026.
Immediate display and later editing still require the on-device acceptance checks above.


Completion Activity rows now support swipe-left **Hide**, with an orange eye-slash action instead
of a destructive red trash action. Only visibility changes: completion state, timestamps, rating,
reflection, and History remain intact. The saved dismissal uses a stable completion-row identity,
so adding feedback does not resurrect a hidden row. Each later completion remains independent.
Activity's gear menu offers **Show hidden completion entries** to restore them. Checked save failures
keep the entry visible. Existing comment/generated-activity deletion behavior is unchanged.
Verify completion and uncheck rows, full swipe, VoiceOver's Hide action, relaunch, feedback editing,
restoration from the gear menu, and preservation in Info & History. Physical gestures remain manual.

Swipe-hide validation on December 6, 2026: app/test build and six focused visibility, stable-row,
restoration, checked-save-failure, completion-cycle, and portable-history checks passed. Swipe
recognition, orange eye-slash presentation, and gear-menu interaction remain manual acceptance.


Completed Cards now hide empty detail sections by default. The global control is under Plan Settings
→ Appearance & Studio → Completed Cards → Hide empty sections on completed cards. It participates
in the parent Save/Cancel draft and works without a local profile. The separate local presentation
preference is included in native backup; no canonical Card fields or saved layouts are rewritten.
Unchecking restores normal configured sections. Quick Actions hide while completed; populated
writing, defined checklist groups, media, and Details remain. Activity stays reachable when retained
completion records exist, including its hidden-entry restoration controls. Note writing is unchanged.
Verify empty/populated Cards, unchecking, turning the setting off and saving, Cancel without saving,
relaunch, explicit hidden-section overrides, and restoration of hidden Activity entries.

Completed-section validation on December 6, 2026: app/test build and three focused visibility,
explicit-layout, preference persistence, and native-backup checks passed. Actual settings Save/Cancel,
live visibility changes, and accessibility layout remain manual acceptance.


Today's final-item celebration now waits until the combined completion notice has closed and any
opened reflection editor has finished dismissing. Haptics and the accessibility announcement occur
with the celebration, not at check-off. A short 300 ms clearance allows the notice fade to finish.
Undo/navigation cancels queued praise, and live List/day/completion checks run before the daily
celebration is claimed. Verify notice timeout and X dismissal, opening/saving/canceling/swiping down
the reflection editor, Undo before timeout, leaving Today, and the once-per-day behavior.

Deferred-celebration validation: app/test build and four focused qualification, feedback-gating,
live-state revalidation, daily-claim, and Undo checks passed on December 6, 2026. Physical notice
timeout and sheet dismissal sequencing still require device verification. The existing once-per-day
celebration limit remains in force.


Single-endpoint schedule previews now show only the date/time value, without Start/Finish context.
Both-endpoint previews retain existing labels, and same-day date-only suppression remains unchanged.
Semantic badge titles remain available for accessibility and correct date-editor routing. The shared
badge projection covers Card/Note, Library, and Board previews; the focused Note-row formatter follows
the same one-versus-two endpoint rule. Detail editor labels are unchanged. Verify start-only and
finish-only date/time/date-and-time values, both endpoints, and tapping Start opens the Start editor.

Single-endpoint preview validation: app/test build and five focused precision, endpoint identity,
Day suppression, and existing two-endpoint schedule checks passed on December 6, 2026. Actual
preview appearance and tapping into the correct editor remain manual acceptance checks.
