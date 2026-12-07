# Local storage and portable data

This folder contains local snapshot stores, native backup/recovery, and the reviewed Model 1.0
migration and portable editing adapters. Feature-specific stores also remain beside their features.

## Live stores

`KanbanBoardPersistence` serializes background Board saves. Checked destructive saves and export
barriers wait behind earlier writes. Use the checked/queued entry points rather than introducing a
synchronous shortcut. `PersonalCollectionStore.saveChecked` propagates encoding/decoding failures
and skips an unchanged snapshot. Bookmark, recent-history, and example-undo stores retain their own
keys and behavior.

`VerifiedPreferenceWrite` shares the existing single-key synchronization/readback and rollback
mechanics used by daily, weekly, and periodic planning stores. Callers still own encoding,
validation, baseline conflicts, and user-facing errors. It is not a multi-store transaction and
does not strengthen the underlying preference store's durability guarantees.

## Backup and conversion

Native backups preserve original local stores and media. `LegacyStoreValidation` audits source
values; migration previews convert only reviewed fields. Portable package review, installation,
identity evidence, and edited export are separate stages. Unsupported fields or structural edits
must be rejected rather than silently omitted. These adapters do not establish runtime sync.

Keep raw source preservation, version validation, recovery journals, owner-qualified identities,
and archived/shared media retention intact. A successful encode is not a multi-store transaction;
use the existing transaction/recovery boundary where the operation requires one.

Run focused persistence, corruption, history, backup, and export regressions after changes. Tests
must use isolated preference suites and synthetic media, never production user data.
