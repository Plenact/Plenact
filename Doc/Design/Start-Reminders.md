# Start reminders in scheduling editors

Item-backed Start editors support an explicit list of reminders at the event (zero minutes) or any nonnegative number of minutes before it. Presets and custom minute entry can be combined; duplicate offsets are rejected. Each alert has a distinct owner-qualified identity, including its offset, so several early alerts coexist rather than replacing one another.

## Access and draft behavior

Open a Card/Note's Start date, an editable preview Start label, Today's Focus Start time, or New Card → Dates → Start. The same controls also appear in Reminder & Alarm. Finish editors and standalone settings/template-anchor clocks do not gain event reminders because they do not represent an item's Start event.

Date and reminder choices stay local until Save. Cancel/swipe dismissal retains previous item data. Existing item saves publish the reminder and Start value together; failed saves retain the editor and draft. New Card choices remain unsaved until Add and pass through the existing checked capture path. Switching a creation draft from Date & time to Date only requires a reminder clock before Add. Card revision history names these edits Reminders and can undo the reminder choices with the recorded date change.

## Precision rules

- **Date & time:** reminders resolve relative to the entered Start timestamp.
- **Date only:** users explicitly enable/select a reminder clock time; midnight is never inferred.
- **Time only:** use the owning Day list's civil date. An undated list requires an explicitly chosen reminder day. Moving to a dated Day uses that owner's day instead.

Calendar construction follows the supplied calendar/time zone, including daylight-saving transitions. Missing anchors do not produce guessed alerts. Past alerts are skipped. Removing the Start schedule suppresses custom Start alerts; completion, inactivity, archival, deletion, or per-item Off excludes the corresponding desired alerts through the existing scheduler.

## Existing settings and delivery

A nil custom list retains previous Plan reminder behavior, including the single early reminder. A custom list replaces the default early/at-event alerts; follow-ups remain separately controlled. An empty custom list means no custom early/at-event alerts. The existing alert mode controls at-event notification versus alarm, while early alerts use notifications. Use default reminder times removes the custom offsets and auxiliary clock/day choices.

Plan reminders must be enabled and notification/alarm permissions granted. The editor links to the existing settings/permission flow and shows when the global switch is off. Reminder choices persist with the Card's Codable payload and native backup data; device delivery remains local. iOS pending-notification capacity is respected: the earliest available window is scheduled and refreshed when the app becomes active or relevant content changes. A saved reminder is not a guarantee of delivery without permissions or beyond the current scheduled window.

## Verification

PlanReminderTests covers multiple offset identities, exact timing, explicit date-only clocks, time-only owner/override days, DST civil-day resolution, legacy decoding, invalid offsets, native persistence/relocation, notification payloads, completion/cancellation, Today’s Focus merge behavior, and date/reminder revision undo. Hosted previews cover all three precision modes without invoking Save, alongside the existing creation precision/no-creation check.
