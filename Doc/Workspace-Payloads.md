# Large workspace records and recovery

## Before upgrading

Keep an independent native backup and verify it on a disposable installation. Older builds cannot follow the new file references. Do not install an older build over a migrated workspace or copy its preferences alone. Preserve both preferences and Application Support if recovery is needed.

## Storage contract

Use WorkspacePayload in Src/Persistence/VerifiedPreferenceWrite.swift for the Board, calendar weeks, personal collections, Day list history, routine library including revisions, example undo, daily review journal and example location backup. The existing keys and logical document formats stay the same.

Records below 512 KiB stay inline. For larger records the app atomically writes the bytes in Application Support/PlenactPayloads-v1, checks the file contents and then stores a 51-byte reference under the original key. The reference contains the UTF-8 prefix `Plenact-payload-v1:` and a SHA-256 digest of the UTF-8 preference key followed by the payload bytes. The filename is the lowercase hexadecimal digest plus `.blob`. Reads check the digest. Test suites use a separate folder.

At launch the app recovers review and workspace switches and any pending location migration, then converts large inline records and checks existing references. A failure enters the recovery screen. After successful recovery the app can remove unreferenced live blobs older than 24 hours. Allow extra disk space for old versions and snapshots. This design still depends on the preferences index and adds file reads during startup.

## Migration and backups

The location migration verifies a snapshot of the original records, prepares replacements and persists a pending marker before changing the originals. A pending operation without the applied marker restores the originals, including absent keys, and checks the results before clearing pending. A committed operation only needs marker cleanup. Keep the recovery snapshot available.

Workspace exports include resolved bytes. Import prepares local files from the supplied bytes. Internal full workspace snapshots retain Application Support with their preferences. Never manually remove individual blobs to free space.

## Release checks

Run WorkspacePayloadTests, LocalBackupRestoreTests, PlanningTemplateHistoryTests and the rejected location write tests. On an isolated device with an older large workspace, record original items and revisions. Interrupt migration after each replacement, relaunch twice, and compare restored records byte for byte. Verify backup, restore and undo across restarts. Check startup time, free space and write failures. A fresh UserDefaults reader in a simulator test does not establish persistence after process termination.
