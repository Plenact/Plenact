# Confirming edits to completed Cards and Notes

Completed items have a temporary reading state before interactive editing. This is separate from the persistent Lock editing feature: completion does not set or serialize an editing lock.

## Detail behavior

- Opening and reading a completed Card or Note does not prompt or write an edit
- The reading surface offers Edit item; tapping its title or body also requests editing
- Confirmation explains that the item is complete and allows editing until the user leaves
- Cancel leaves content, completion state and permission unchanged
- Approval restores normal editing for that visit without marking the item unfinished
- The session ends after pending writing is flushed on departure; the next visit asks again
- An item already being edited can be completed and finish its current editing/reflection session; protection applies when returning to the completed item
- Existing manual locks retain their separate unlock behavior and cannot be bypassed by completion permission

The protected reading surface does not mount editable writing/checklist controls. Attachment viewing and sharing remain available. Info & History remains accessible without reversal controls until editing is approved. Direct mutation handlers used by keyboard actions also request permission, and the checked snapshot path rejects changed completed-item snapshots when permission has not been granted.

## Inline entry points

List/picture completion controls, Today’s Focus completion controls, and saved Library-filter checkboxes ask before changing a completed item. Preview and Focus date editors ask before opening an editing session. Preview action menus request editing permission before exposing mutation actions. Note-row archiving also asks when completed; existing deletion confirmations remain in place.

These are interactive individual-item protections, not server authorization or a data-model immutability rule. Background synchronization, template creation, and explicit bulk workflows retain their existing semantics.

## Acceptance

Open completed Cards and Notes from a Day list, Today’s Focus and Library. Read and preview attachments without a prompt. Request Edit, cancel, and confirm no state changes; request again and approve. Edit writing, labels, dates and checklist items without another completion prompt during the visit. Leave, reopen, and confirm protection returns. Test persistent manual locks, unchecking via inline controls, preview dates, keyboard shortcuts, Note sharing, and new completion/reflection flows. Cancel each inline confirmation and verify it does not toggle completion or save a schedule.

Full physical-device dialogue interaction remains an acceptance check alongside automated policy, no-write hosted rendering, lock and completion-history regressions.

## Verification

The simulator app build passed. Eight focused checks passed with zero failures in `/private/tmp/plenact-completed-edit-confirmation-verified.xcresult` (log: `/private/tmp/plenact-completed-edit-confirmation-verified-tests.log`). These cover the permission policy, completed Card/Note reading without editable text inputs or writes, manual-lock rendering and unchanged unlock, lock preservation through copy/archive/storage, completion invitations and retained completion history. The completed Card hosted preview was visually reviewed. Two existing lock fixtures were corrected to compare against the List constructor’s normalized records rather than pre-normalization input; no model normalization or lock rules changed. Real-device approval/cancellation and end-to-end editing remain manual acceptance checks.

## Deleting earlier completion records

How did it go? now offers swipe-left → Delete on earlier completion rows, followed by explicit confirmation. Full-swipe deletion is disabled. The active completion cannot be deleted from this listing. Locked items have no Delete action.

A successful deletion immediately removes that historical record, its rating/reflection and its matching hidden-Activity identifiers through the owning checked save path. The item's completion flag and current completion remain unchanged. An unsaved current reflection draft remains in the editor. Cancelling the overall reflection editor does not undo a separately confirmed historical deletion. Existing revisions/backups retain their normal recovery semantics.

Deletion compares the exact historical event with the live item and rejects a missing or changed record. Reopened/replaced invitation targets, missing owners, locked items and rejected saves retain the row and show failure feedback. The shared sheet is wired for detail, ordinary Week/List invitations, Today Focus, and saved Library-filter invitations.

Acceptance: create two completion cycles, add reflections, then swipe an earlier entry, cancel, and verify it remains. Repeat and confirm deletion; verify the current rating, reflection, checked state, and other events survive. Reopen the editor to verify persistence. Test an unsaved current reflection, a locked item, and a rejected save. Completed-item detail editing still requires session approval before modifications.

Historical-deletion verification: build and nine focused regressions passed in `/private/tmp/plenact-earlier-completion-delete-verified.xcresult` (log: `/private/tmp/plenact-earlier-completion-delete-verified-tests.log`). They cover current-completion preservation, Codable round trips, locked/stale/missing event rejection, live-owner merging, rejected bindings, checked detail-save failures, explicit session approval/reset, and retained reflection behavior. The existing detail reflection-save test now explicitly grants the completed-item editing permission before testing accepted/rejected owner writes. Real-device swipe/confirmation interaction remains an acceptance check.
