# Plenact calendar picker cohesion

## Direction

One consistent date-selection language with three experiences: navigate, schedule, and choose a destination/range. A shared calendar and a shared time control are the intended building blocks. This document records implemented scope separately from later adoption.

## First implementation — navigation

Today’s heading calendar, the Day title and date calendars, and the Week chooser now use the same `PlenactNavigationCalendar` sheet through the existing Day/Week adapters. The full Calendar browsing screen remains separate; it is a content browser rather than this compact destination chooser.

- Warm paper background, teal accents and selected-day fill, serif purpose heading, consistent month controls and visible sheet handle
- Current date outlined separately from the selected day; Week mode also highlights the selected week
- Calendar first weekday, locale, and time zone come from the caller, with calendar-aware day/week boundaries
- Existing selected Day/Week is shown on reopen; tapping that same day still confirms navigation
- Previous/next month and **This month** only browse; they do not confirm, create a Week, alter schedules, or persist content
- A deliberate day tap confirms once, resolves the containing Week where needed, and uses the existing navigation callback
- Swipe down dismisses without confirming; navigation no longer needs Cancel or Show day buttons
- A scrollable sheet supports smaller displays and larger text; full-date accessibility labels, selected/today semantics, labeled month controls, and reduced-motion transitions are retained
- Planned/scheduled content indicators remain in Week/Day-title selection where the caller supplies workspace content

The Day and Today adapters retain the existing call signatures during adoption. Their old `selectsImmediately` argument is accepted for source compatibility, but all navigation now selects immediately. Schedule/destination editors have not been switched to immediate confirmation.

## Remaining adoption

Schedule adoption for existing Card/Note Start/Finish editors is implemented below. New-item creation adoption is implemented below; template schedule adoption is implemented in the final pass below. Other inline summary controls can be reviewed separately.
Destination and review-date adoption is implemented below. Period boundaries remain separate From/Through fields using the shared calendar; this does not introduce a drag-to-select range interaction.
Review remaining creation/template schedule fields after focused regression and device acceptance coverage.

No new scheduling, movement, template-application, or review persistence behavior is introduced by this navigation pass.

## Verification

Focused regressions cover month-grid alignment and first-weekday rules, month-end and leap-year transitions, local-day selection across DST, one-shot confirmation including the original date, no navigation during presentation/browsing, retained Week content, and existing Today routing for prepared/unprepared Weeks. Hosted layout exercises the chooser without saving. Full release confidence still follows the test operations playbook; this change does not resolve the separately recorded production gate blockers.

Device acceptance: open Today’s heading, Day title, Day date and Week selector; browse months and return with This month; dismiss without choosing; choose the original date and a different date; confirm the right Day/Week opens once. Check selected-week/current-day distinction, item indicators, short-screen scrolling, large text, dark appearance, VoiceOver, and Reduce Motion. Movement editors retain their existing behavior.

Navigation-phase validation: the simulator build passed, followed by seven focused XCTest checks with zero failures in `/private/tmp/plenact-calendar-cohesion-verified.xcresult` (log: `/private/tmp/plenact-calendar-cohesion-verified-tests.log`). The hosted preview was reviewed at 393×852; a 320-point-wide day presentation also verified no navigation callback on presentation. An initial new-test failure was corrected because the existing date-key helper returns local noon, not midnight; the corrected DST test starts from the actual start of day. Original failed results remain separate. Physical interaction, dark appearance, VoiceOver, and large-text acceptance remain device checks. The dedicated QA simulator was shut down after validation.


## Second implementation — Card/Note scheduling

Existing Card/Note Start and Finish sheets, including their Focus and preview entry points, now share `PlenactCalendarMonthView`, the paper/teal palette, and purpose heading with navigation. Date-only, time-only and date-and-time precision remain available, with the existing five-minute clock control. Calendar locale and time zone remain caller-controlled.

All date, clock and precision changes stay in the sheet until Save. This deliberately replaces the previous automatic save when choosing a different day. Cancel or swipe dismissal discards the draft. Start/Finish ordering validation still disables invalid saves; Remove retains its existing checked callback. A rejected save or removal keeps the sheet open and displays an inline error.

Choosing a day preserves the draft clock using calendar-aware civil-day calculations. Selecting the same day preserves the exact instant during a repeated daylight-saving hour. A nonexistent spring-forward clock advances to the next matching valid time while retaining minutes. No persistence occurs from month browsing or a day tap.

Acceptance: test Card and Note Start/Finish from detail and preview/Focus entry points. Change day and time, cancel, and confirm the original survives; repeat with Save. Check date-only normalization, equal/reversed clock rejection, removal, time-only mode, larger text, dark appearance and VoiceOver. Destination/range pickers are unchanged.

Scheduling-phase validation: simulator build passed. Eight focused XCTest checks passed with zero failures in `/private/tmp/plenact-calendar-stage2-verified.xcresult` (log: `/private/tmp/plenact-calendar-stage2-verified-tests.log`). These cover clock preservation across DST, repeated-hour identity, spring-gap adjustment, Start/Finish ordering, five-minute time control behavior, and shared navigation/calendar regressions. The first run caught minute loss for a nonexistent 2:30 AM; the civil-day helper was corrected to preserve minutes, and the full focused set passed again. Interactive scheduling Save/Cancel, failure feedback, and appearance/accessibility acceptance remain device checks; this is not a full production-gate run.


## Third implementation — destinations and review periods

`PlenactCalendarDateField` opens a shared, locally drafted `PlenactCalendarDestinationSheet`. Cancel or swipe dismissal leaves the owning field unchanged. Use date / Use week confirms the field value; it does not itself apply a template, move content, or begin a review. Week selection highlights the containing week. Existing Move/Choose sheets embed `PlenactCalendarSelectionPanel` directly so their existing confirmation remains the only commit step.

Adopted entry points:

- Card/Note Move to a day and section-move destination day
- Daily and weekly review Move to a day
- Template source day/week and template destination day/week
- Daily history Review day and weekly review Week containing
- Periodic review From and Through boundaries

Movement callbacks, review decision confirmation, template preview/application, dirty-review guards, and period ordering checks are retained. Browsing months and choosing a date never execute those application actions. Date-only destination selection uses the caller’s calendar and civil day. New-item creation now adopts the shared schedule sheet as described below. Template item schedule editing is adopted in the final pass below.

Acceptance: choose and cancel a move; then confirm a move and verify the destination and retained content. Select a template destination and verify the preview before Apply. Check weekly highlighting, review selection with an unsaved draft, and periodic From/Through validation including equal-day checkpoints and reversed boundaries. Confirm cancellation does not change the prior field. Review small displays, large text, dark appearance, VoiceOver and Reduce Motion.

Destination-phase validation: seven focused XCTest checks passed with zero failures in `/private/tmp/plenact-calendar-stage3.xcresult` (log: `/private/tmp/plenact-calendar-stage3-tests.log`). Coverage includes day/week destination presentation without confirmation, movement across dated/general lists, independent template copies, DST/week-start template shifts, periodic review continuity, and shared calendar regressions. Hosted day/week previews at 393×852 were produced; the week preview was visually reviewed. Full physical interaction and accessibility acceptance remain device checks. This does not claim a full production gate pass.


## Fourth implementation — New Card/Note creation

The full creation form’s optional Start and Stop rows now use `PlenactCreationScheduleField` to open the existing shared scheduling sheet. This applies to both Card and Note creation, including the form’s two layout variants. Existing Start/Stop toggles and Include times remain the source of precision. The nested sheet therefore hides its own precision selector and Remove button; turning off a date stays in the parent form.

Save changes only the unsaved creation draft. Cancel or swipe dismissal leaves that draft date unchanged. Add remains the only item-creation action, with the original schedule ordering validation and checked creation path. Date-only selection preserves the draft’s hidden clock so turning Include times off and back on does not discard the chosen time; final date-only normalization remains in the existing submission model. Date-and-time mode uses the shared month grid and five-minute time wheel, with the creation calendar and time zone.

Acceptance: New → Card or Note → optional scheduling controls → enable Start date or Stop date → tap its date row. Change a date and cancel; reopen and Save; verify no item exists before Add. Test Include times on/off, clock retention, same-day date-only schedules, rejected equal/reversed timed schedules, and creation into a selected Day and a personal List. Review short-screen scrolling, large text and dark appearance.

Creation-phase validation: simulator build passed, followed by seven focused tests with zero failures in `/private/tmp/plenact-calendar-creation.xcresult` (log: `/private/tmp/plenact-calendar-creation-tests.log`). Coverage includes hosted date-only/timed creation sheets without a save on presentation or dismissal, five-minute time mode, personal-list capture, selected-day capture, schedule ordering, and DST clock preservation. The timed sheet preview was visually reviewed at 393×852. Physical Save/Cancel, parent Include times toggling, and final Add acceptance remain manual checks.


## Fifth implementation — template schedules and review reminder clocks

`PlenactScheduleValueField` uses the same checked draft sheet for template Start/Due values and review reminder time preferences. Template source values support Date only, Time only, and Date & time in the sheet rather than a separate precision picker and native combined control. Guided routine items deliberately retain a time-only sheet and their existing date-and-time storage semantics, so their times continue to follow the day chosen when applying the routine. Optional-date toggles remain in the template editor.

Evening and weekly review reminders now use the same time-only five-minute wheel with Save/Cancel. Confirming a clock updates the settings draft; the existing outer Save still persists settings and updates notifications. Opening or cancelling the clock does not request permission, schedule notifications, or write preferences. Existing stored minute values are retained unless the user confirms an edit.

Access: Library → Templates → edit a template → open an item → Source start / Source due. Guided routines show Start time / Finish time instead. For review clocks: Account → gear → Reminders & Alarms → Review invitations & reminders → Evening time / Weekly time. Today → Planning rhythm → Review invitations & reminders offers the same settings.

Acceptance: change each template precision and save the template, then apply it to a different day to verify relative dates. Cancel a nested sheet and verify the prior draft survives. For guided routines verify only the clock changes. For review clocks, check Cancel, Save back to settings, outer cancellation, and outer Save with notification choices retained. Check existing off-grid stored minute values are not rewritten merely by opening the screen. Review dark appearance, large text, VoiceOver, and short-screen scrolling.

Final-adoption validation: simulator app build passed. Eight focused tests passed with zero failures in `/private/tmp/plenact-calendar-final-adoption-verified.xcresult` (log: `/private/tmp/plenact-calendar-final-adoption-verified-tests.log`). These cover clock-only sheet presentation and five-minute mode, guided and ordinary template item rendering without draft mutation, template editing without saves, independent copies and DST-relative dates, review timing defaults, local notification routes, and settings persistence/corrupt-data retention. The first test build exposed a missing required list title in the new synthetic fixture; it was corrected before this passing run. A clock-only preview was visually reviewed. Physical Save/Cancel interactions, accessibility and notification delivery remain acceptance checks, not claims of a complete release gate.


## Sixth implementation — Day-list rescheduling and final control audit

Conflicting timed drops in a chronologically ordered Day list now use `PlenactScheduleValueField` for Start and Finish. These fixed date-and-time sheets preserve the previous precision and date-selection capability. They update only the rescheduling draft; outer Reschedule remains the checked commit, Cancel discards it, and failed writes retain the draft. Existing endpoint toggles, Start-to-Finish duration adjustment, automatic ordering, live-owner validation and locked-item checks are unchanged. The outer rescheduling form uses the shared paper background and teal accents.

Time-only scheduling headings now use a clock icon; date-bearing headings retain the calendar icon. Both icons remain decorative for accessibility; the title names the purpose. Existing month/day labels, selected traits, hints and reduced-motion handling remain shared.

A source scan now finds no direct SwiftUI DatePicker calls in feature screens and no standalone uses of FiveMinuteDatePicker outside the shared scheduling sheet. The full Calendar content browser remains purposefully separate. This completes control adoption, not a claim that all real-device accessibility or date/time edge cases have been exhaustively verified.

In Day and Week, dragging a timed item to a position that chronological ordering would undo opens **A change of plans?** Manual ordering and compatible drops keep their normal behavior. Keep current schedule cancels the entire move, including a proposed move between days.

- Schedule for the suggested time to accept a five-minute slot that fits the existing duration. Items with only one time reserve five minutes for this calculation.
- Choose another time to edit Start and Finish. Save returns to the draft. Reschedule confirms the change and chronological ordering determines the final position.
- Remove scheduled time to retain date-only placement in the requested slot. Timed notifications pause and the item keeps its reminder offsets.

Successful changes refresh local reminders and show a green confirmation. A rejected save leaves the draft open.

Acceptance: cancel an endpoint edit, change Start with both endpoints enabled and verify duration, adjust Finish separately, reject reversed ranges, verify a failed outer save retains the draft, and confirm final order. Test VoiceOver focus/announcements and date selection on device, 12/24-hour formats, large text scrolling, dark appearance and Reduce Motion. The automated locale/time-zone fixture includes Africa/Lagos with en_NG to exercise a user context outside the developer’s location.

Preview review found and corrected a pre-existing formatting inconsistency in the Day rescheduling summary: day and current endpoint text used implicit device formatting while picker values used the request calendar. The summary now explicitly uses the request calendar, locale, and time zone. The Africa/Lagos regression asserts the Sunday label and 10:00 clock value independently of the device zone.

Rescheduling-phase validation: the simulator app build passed, followed by eight focused tests with zero failures in `/private/tmp/plenact-calendar-reschedule-verified.xcresult` (log: `/private/tmp/plenact-calendar-reschedule-verified-tests.log`). Coverage includes narrow-screen light/dark and accessibility-size hosted layouts without saves, Nigeria locale/time-zone propagation, summary-zone consistency, duration retention, inverted neighbors and finish-only schedules, time-only stored dates, failed/wrong-owner saves, live-owner edits, and redraw timestamps. The initial passing preview run exposed the summary formatting mismatch above; all eight checks passed again after correction. VoiceOver interaction, scrolling reachability, and full device acceptance remain manual checks.

## New Card shortcut — December 16, 2026

A calendar button beside Add opens the existing Start and stop dates controls in a separate sheet. The shortcut and lower form share the same unsaved scheduling state, precision choices, and validation. A small accent dot and accessibility value indicate whether dates are present. Done closes the date sheet; only the composer Add action submits the new item.

## Start-day placement — December 16, 2026

Saving a changed date-bearing Start value in an existing Card/Note offers a separate choice to move the same item into that calendar day’s list or keep its current list. The date editor closes before the placement prompt opens. Same-day clock changes, removed dates, time-only values, and Finish/due-date edits do not propose movement. Date persistence succeeds first; a rejected move leaves the saved dates and original placement intact. Existing checked owner-aware movement preserves content and follows the moved record.

New Card date editing offers the same choice on return to the composer. An accepted day appears in the destination field, and only Add creates the item through checked Week creation. A declined suggestion is remembered for that Start date; changing the date or selected list clears the choice. Add also checks for an unresolved Start/list mismatch. Finish-only captures retain their selected list.
