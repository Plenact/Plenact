# Plenact risks

Recorded December 12, 2026

## Launch reliability

Omolola reported intermittent launch-screen stalls in TestFlight, including a fourth icon partway through its appearance. Her installed build, device state, and a diagnostic trace have not yet been confirmed. These findings come from source review and are not a confirmed diagnosis of that incident

### LAUNCH-001 — Readiness depended on decorative waits

**Mitigated in source, awaiting device verification**

Previously, cancellation of any of three decorative sleeps returned before `hasLoadedBoard` became true. A retained view without a restarted task could remain on the loading overlay

Restoration and required checked saves now establish readiness without decorative sleeps. The native overlay performs its existing opacity fade independently. Returning to the foreground dismisses a remaining overlay only when restoration is already complete

Verify by backgrounding and returning during cold launch, both before and after restoration, with Reduce Motion on and off. Never bypass unfinished restoration to satisfy a timeout

### LAUNCH-002 — Calendar and checklist preparation blocked the main actor

**Partially mitigated**

Calendar decoding, validation, legacy layout repair, new-week preparation, and checklist-default scans across weeks, collections, and templates previously ran on the main actor

Calendar preparation and checklist scans now run in detached user-initiated tasks using local snapshots. The calendar worker is read-only. Required checklist migration still completes before readiness, and its checked transactional saves remain on the main actor. Snapshot checks prevent publishing checklist changes over changed live owners

Remaining risk: root profile/preferences initialization, initial personal-collection loading, equality comparisons, JSON encoding during checked saves, recovery-journal serialization, and synchronous preference flushes can still delay launch. Profile realistic large workspaces before restructuring these persistence boundaries

### LAUNCH-003 — Nonessential maintenance delayed the reveal

**Mitigated for the initial reveal; residual interaction cost remains**

Day ordering and one-time example-location maintenance previously ran immediately after the readiness assignment, before the UI had a chance to render

These operations now wait until the loading overlay is gone and the scene is active. A short cancellable delay allows the initial screen to appear. Interrupted deferred work can retry on a foreground return; completed maintenance runs once per root lifetime. Existing checked saves and location-migration backups are retained

Remaining risk: maintenance itself still runs synchronously on the main actor and may cause a later interaction hitch. Measure it before introducing background mutation or stale-owner conflicts

### LAUNCH-004 — Synchronous persistence has no bounded completion time

**Open**

Board checked saves wait on a serial persistence queue. Review transactions serialize recovery snapshots and call `UserDefaults.synchronize()` on the main actor. There is no established deadlock from this review, but queue backlog or slow local storage can freeze animation until those calls return

Do not remove recovery journals, ordering barriers, or checked saves as a shortcut. A future storage-worker design must preserve serialization, conflict checks, recovery, and error visibility

On December 18, 2026 the iPhone 15 Pro Max simulator logged a preferences size fault at the 4 MiB threshold and switched to direct mode. The Week screen showed an empty range and full date badges despite matching persisted Board and Week lists. A failed launch save can produce this fallback, but the log does not establish the cause of that instance.

Launch now skips the redundant transaction when the retained calendar is unchanged, the stored Board is present, its loaded lists match the current Week, and no recovery journal is pending. This reduces write pressure. The size risk remains open. Verify large workspaces through restart, Week rollover and recovery before relying on this mitigation alone.

### LAUNCH-005 — Icons do not identify the blocked operation

**Open**

The four launch icons are paced by elapsed time independently of restoration stages. A partially visible fourth icon does not prove that storage work is complete

Consider privacy-preserving stage timing diagnostics and accurate progress presentation. Record durations and failure categories, never profile answers, addresses, Card content, or photos. Compare the affected TestFlight build with the source under investigation

### LAUNCH-006 — Connectivity hypothesis remains unconfirmed

**Unconfirmed**

The reviewed readiness path does not await a remote request. Notification reconciliation is scheduled separately and is not explicitly awaited by restoration. Other concurrently scheduled main-actor work can still contend with startup

Compare offline and connected cold launches on the affected build. Collect device/iOS/build information and whether the icons continue moving. Do not treat location or network quality alone as the cause, and do not require reinstalling or deleting user data to investigate

## Verification before release

- Build and run targeted calendar, launch-presentation, checklist, transaction, and root-size checks
- Test a fresh install and an existing workspace with several weeks and templates
- Background and foreground during restoration and during the reveal; confirm the app becomes usable without bypassing required saves
- Check Reduce Motion, date/week rollover, and notification entry
- Repeat on a physical device and obtain a new TestFlight result from Omolola


## Data compatibility

### DATA-001 — Inactive items need portable schema support

**Open — native persistence supported, portable migration gated**

The optional native Card/Note `inactive` field is retained by native Codable storage, native backups, and identity-preserving movement. Missing values mean active, preserving existing data semantics

The User Data Model 1.0 portable adapter has no reviewed inactive-state field. Its strict native-source guard rejects inactive records rather than exporting them as active and losing intent. Add a reviewed canonical field and corresponding schema, conversion, import, edited-export, and cross-platform tests before enabling portable export/migration for workspaces with inactive items. Older app builds can ignore and discard this optional field on subsequent writes, so avoid downgrading a workspace that uses inactive items


### DATA-002 — Inactive appearance needs portable schema support

Native `ItemAppearance.inactiveStyle` is retained in native storage and backups. Model 1.0 portable conversion rejects this metadata rather than silently dropping it. Add schema, conversion, import, and edited-export coverage before enabling portable transfer of these overrides. The device-wide default remains a local display preference
