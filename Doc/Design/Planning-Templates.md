# Day and Week Templates

> **Data-model context — October 24, 2026:** The [current application/data plan](../Strategy/Architecture/Application-Data-Plan.md) supersedes older cloud, ownership and cross-device assumptions below. Model 1.0 is published for iOS/web/Windows; runtime synchronization remains unimplemented. Dated feature/design evidence below retains its original scope.

Open Library → Templates (or + → Templates → Browse all templates). Manage routines here alongside the existing List templates. My Week is the default Week routine, with distinct timed weekdays and weekends. Work Week starts from the original demo week; Vacation Day is an editable Day example. A separate Example Week can be previewed and saved as a template. Existing installations retain all planned weeks. A fresh workspace starts from My Week; subsequent unsaved weeks use the selected default, once, on creation. Empty week disables automatic routines.

Save a selected planned day or week, edit/duplicate/delete it, preview a destination, and apply independent copies. Add retains existing work. Replace explicitly confirms replacement of active target day/dated-week items; archived content and undated destination lists survive. Captured archives/activity are excluded, completion resets, dates shift relative to the source day or by weekday/week offset, and checklist links within the captured content point to fresh copies. External card links become plain checklist actions.

Preview and editing do not mutate plans. Applying uses a target baseline, a final saved-calendar comparison and checked journaled Week/Board writes before publishing. Template store saves compare a baseline, validate unique identities and the default kind, and preserve unreadable data. Drawing/image/audio files stay protected while referenced by templates, and full workspace backup/restore includes the store and files. Templates are local to the device.

Validation covers seed/store round trips and conflicts, corrupt-byte retention, independent identities and completion reset, retained media, internal links, Sunday/Monday starts, daylight-saving dates, Day replacement and archives/bookmarks, default rollover once/disabled, read-only phone/tablet presentation, transaction recovery and workspace backup.

## My Week default routine

The My Week template uses the user's 28 weekly time blocks, interpreting weekday Work as 7 a.m.–5 p.m. and Gym as 5–6 p.m.; weekend noon stops remain p.m. Gym includes the user's meditation/walking/massage alternatives. Date-and-time fields preserve weekday alignment and wall-clock times through week-start changes and daylight-saving transitions. Older template libraries gain the preset and select it once; their prior templates and all scheduled weeks remain unchanged. Subsequent default changes or deletion remain authoritative after explicit saving.

## My Week naming update — December 16, 2026

The built-in routine previously displayed as Jmr is now My Week. Its stable UUID and internal `jmrID` remain unchanged so default selections, personalized development places, and template-specific presentation continue to resolve. Loading a retained built-in template upgrades only the exact old name; custom names, template history, content, and scheduled Weeks are retained. The rename is persisted by the next explicit template-library save.

## Setup choices — December 16, 2026

Your setup separates **Choose a routine** (Week templates) from **Choose a template** (Day templates). Both expand independently and scroll their choices into view. Selection, preview, application, and default-Week confirmation use the existing checked flow.

Three editable Week routines add distinct untimed starting points: **A gentle week** offers one priority, a pause, and reflection each day; **Work & recovery** offers weekday work/break/rest anchors and lighter weekends; **Make room to create** offers idea capture and next steps daily with three project sessions per week. Times are deliberately left for users to choose. New routines join existing libraries once at revision 12, preserving current defaults, custom content, historical revisions, and scheduled Weeks. After the upgrade is explicitly saved, deleting a new routine remains respected.

The starting-point page gently reveals its bottom after 2.5 seconds of initial inactivity. Tapping or dragging cancels the reveal for that entry; it runs once, waits for launch presentation readiness, and is disabled for VoiceOver and Reduce Motion. It does not run on the other setup pages or the ready-to-begin handoff.
