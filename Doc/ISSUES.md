# Plenact issues and follow-up work

Recorded: December 14, 2026

Keep these records open until their resolution is demonstrated and documented. This register includes both observed defects and unfinished delivery work; it does not replace the linked architecture plans or authorize deployment, data upload, or synchronization activation.

## PLENACT-WEEK-MIDPOINT-HITCH-001 — Week scrolling pauses between Day Lists

**Type:** Observed usability/performance defect  
**Status:** Open; root cause unconfirmed  
**User impact:** The repeated interruption in Week scrolling is distracting during everyday use

### Description and evidence

On a physical iPhone 15 Pro Max, horizontal Week scrolling pauses near the midpoint between adjacent Day Lists. It repeats in both directions and after revisiting the same Lists, so first-time List loading alone does not explain it.

The December 8, 2026 conversation established this tag after reviewing two recordings. Fast-pass examples showed approximately 150–230 ms holds. In `Example List Swiping Issue Bump v2.mp4`, examples included 8.40–8.55 s (~150 ms), 10.62–10.82 s (~200 ms), and 61.02–61.22 s (~200 ms). Slow-pass holds were less conclusive without touch markers.

Video demonstrates interrupted movement; it does not establish a blocked main thread or a particular expensive operation. Instruments recording attempts disconnected, so no conclusive performance trace was obtained. No diagnostic code changes had been applied when the issue was tagged. This record does not assert that subsequent unrelated changes fixed it.

### Next investigation

1. Reproduce on the current physical-device build, including fast swipes in both directions and revisited Lists. Compare Week and Life in Motion at the same zoom and presentation, including a run opened directly without Xcode.
2. Trial deferring secondary Day-selection reporting—remembered Day and toolbar-destination updates—until scrolling settles. Preserve native scrolling and snapping.
3. If the hitch remains, isolate incoming List layout, measurement, and viewport-restoration work.
4. Then isolate snapping separately. Change one variable at a time and retain only changes with repeatable evidence of improvement.

### Resolution evidence required

- Repeat the same swipe pattern before and after the candidate fix on a physical device; record the build, device, conditions and observed holds
- Demonstrate improvement in both directions and after Lists have already been visited
- Verify remembered position, correct Day/toolbar destinations, opening Cards/Notes, and swipe-to-delete still work
- Record remaining limitations and attach any useful trace or recording references before closing

**Relationship to database work:** No causal connection to database or synchronization has been established. Investigate on evidence rather than assuming network activity explains the hitch.

### Jreina Notes

Let’s tag it
PLENACT-WEEK-MIDPOINT-HITCH-001

- Physical iPhone 15 Pro Max: horizontal Week scrolling pauses near the midpoint between Day Lists.
- Repeats in both directions and on revisited Lists.
- Two videos supplied; fast-pass examples show roughly 150–230 ms holds.
- Root cause unconfirmed; no diagnostic code changes applied.
- Next trial: defer secondary Day-selection reporting until scrolling settles.

> And PLENACT-WEEK-MIDPOINT-HITCH-002

## PLENACT-DATABASE-SYNC-001 — Deliver reliable private persistence and cross-platform user-data synchronization

**Type:** Ongoing delivery work; not an established synchronization defect  
**Status:** Open; implementation and release readiness must be verified against the current checkpoint  
**User impact:** Dependable cross-device access is needed before transitioning essential plans and daily workflows into Plenact

### Description and known boundaries

Bring the database/private service online, connect durable offline iOS editing to it, and synchronize compatible desktop and other clients against the shared user-data contract. Preserve authored content, identities, relationships, schedules, settings and media within the supported scope.

The existing roadmap records bounded local iOS migration/export beta acceptance, followed by synthetic Bluehost backend staging, iOS synchronization, and additional clients. That recorded checkpoint is not evidence that a private production service or cross-device synchronization is deployed today. Local storage, export, and a separate shared demo must not be represented as production cloud backup or synchronization.

Justin's stated requirement is to establish confidence in reliability, security, and demonstrated backup/recovery before relying on Plenact for essential plans. Parallel evaluation can build that confidence; transition of critical workflows follows earned evidence.

### Next delivery steps

1. Reconcile the latest database implementation, staging environment and test evidence with the architecture checkpoint; record exactly what is implemented, deployed, enabled and still pending.
2. Establish authenticated private-owner/workspace persistence using isolated synthetic data, with authorization, transactional writes, retry safety, media verification and tested restore.
3. Connect durable local transactions/outbox and pull/reconciliation. Preserve unsent edits through restart, offline use, unavailable servers and expired sessions; surface conflicts rather than silently discarding work.
4. Integrate desktop and other supported clients through the same versioned contract and common acceptance checks.
5. Demonstrate backup/recovery, security boundaries and cross-device convergence before any production activation or critical-workflow transition.

### Resolution evidence required

- Clearly bounded supported data and platform scope, including unsupported operations
- Authorization/isolation checks and failure-safe, retry-safe persistence
- Offline/restart/reconnect tests, explicit conflict handling, and no silent loss of local edits
- Verified content/media round trips and equivalent schedule/date interpretation across supported clients
- Demonstrated restore with documented operational/support procedures
- Explicitly recorded deployment and activation status, remaining risks, and user acceptance

### Existing plans and contracts

- [Connected multiplatform roadmap](Strategy/Architecture/Connected-Multiplatform-Roadmap.md)
- [Current application and data plan](Strategy/Architecture/Application-Data-Plan.md)
- [Step 1 beta closeout](Strategy/Architecture/User-Data-Model/Step-1-Beta-Closeout.md)
- [Synchronization protocol](Strategy/Architecture/User-Data-Model/Synchronization.md)
- [Database documentation](Database/README.md)
- [Launch and other recorded risks](RISKS.md)

### Jreina Notes

And the database work, tag that too!

Thank you so much!!! And all XYZ123 are stored in the Users Data for record and retrieval, right? I want to make sure these records don't get lost, and are part of the User Data we are storing in the cloud next for Plenact cross-platform synchronization support

## Maintaining these records

Append dated findings, implementation references and validation evidence to the relevant issue. Distinguish hypotheses from confirmed causes, and implementation from verified deployment. Close an issue only when its acceptance evidence is recorded; link follow-on work if part of the scope remains open.
