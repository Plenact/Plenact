# Activity Saved ordering

Activity → Saved displays bookmarked Cards and Notes from Week and Plans together, most recently updated first. Existing search, bookmark membership, navigation, and archive/delete actions are retained.

## What moves an item up

The latest available timestamp wins: creation, edit history, comments, completion/reopening, or a local receipt for a successful bookmark or saved-item change. Reading or opening an unchanged item does not change its position. Equal timestamps and older items without timestamps retain their source order; historical bookmark times are not invented.

Successful Calendar and personal-collection saves record ordering receipts under owner UUID plus card ID, keeping identical numeric IDs in separate collections distinct. Legacy Week bookmarks use a separate namespace. Removing a bookmark removes its receipt. No-op persistence does not refresh it.

## Persistence and recovery

`Plenact.ActivitySavedOrder.v1` is a device-local UI ordering cache, not a new canonical Card field or a cloud synchronization contract. Canonical creation and history timestamps remain available when the cache is absent. Malformed receipt bytes are retained and sorting falls back to canonical timestamps.

Native backups recognize and validate the cache. Portable content comparisons classify it with other device preferences. Review transactions snapshot and roll it back with content, while recovery continues accepting older journals that predate this key.

## Verification

Regression coverage in `Test/Boards/ImportanceActivityTests.swift` checks mixed creation/edit/bookmark ordering, stable unknown records, unchanged saves, owner identity collisions, bookmark removal, transaction rollback, legacy recovery, and native-key validation.

Manual check: bookmark two items, edit the older one, and reopen Saved. The edited item should move to the top across Week and Plans. Merely opening the other item should leave the order unchanged. Unbookmarking and bookmarking it again should move it up.
