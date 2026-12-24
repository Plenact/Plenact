# Local Profile

This feature provides a local-only identity, Today avatar, Account & Settings screen, and personalization without passwords, authentication, accounts, or network access.

## Shape my routine

In Getting Started → Your starting point, choose **Shape my routine** for a guided Week or **Create my own routine** for the manual Day or Week editor. If a draft already exists, **Continue my routine** resumes it. Only one setup draft is kept at a time.

1. Name the week and optionally add a wake-up Card and regular commitments.
2. Choose time for a focus and a habit. Expand **Inspiration from my profile** to consult existing planning context or personal direction. Tapping a value can fill an empty focus. Opening the section alone adds nothing.
3. Add time to recharge and a concrete step that would make the week feel successful.
4. Preview all seven days. Blank activities are skipped. Named activities need at least one weekday. Times are optional, and shared start times are flagged for review. Use **Previous step** to change answers.

**Keep draft** retains the answers locally during setup. **Use this draft** converts the answers into editable Cards and replaces the questionnaire with the routine review. Choose **Keep shaping my routine** to edit individual Cards. **Confirm** saves a reusable template in Library. Applying it to current plans requires a separate preview and decision. The future Weeks switch starts on for a saved Week and can be changed before completing setup.

## Contents

- `ProfileModels.swift`: Codable local identity, avatar palette, and preferences.
- `LocalProfileStore.swift`: versioned local persistence isolated from Board data.
- `AccountSettingsView.swift`: profile creation/editing, shared preference controls, privacy details, and profile removal.
- `PlanSettingsView.swift`: compact settings directory and checked shared-draft save lifecycle.
- `PlanSettingsPages.swift`: focused preference modules, navigation labels, and bindings.

Week example loading is not a profile setting. Use **Library → + Examples → Load Example Week View**; **Undo Last Load** is in that same chooser. These confirmed Week-replacement actions retain their existing local undo format and do not change personal collections or profile data.

## Data Boundary

The profile is stored in local `UserDefaults` under `Plenact.LocalProfile.v1`. Removing only the profile does not remove Board cards, labels, Today selections, or attachment files. Email is optional local text and is not verified or transmitted.

No password, token, Sign in with Apple credential, analytics identifier, or remote account is created. Future authentication should replace or wrap the store boundary rather than changing the local profile into a pretend online account.

## Account & Settings navigation

Today’s profile button opens Account. The gear in Account’s upper-right toolbar pushes a Settings directory from the right; Back returns to Account. There is no Today gear or segmented Account / Settings selector. Profile and preference drafts stay in the parent across navigation; Save from Account or the Settings directory applies the complete edit, while Cancel in Account discards it. Avatar editing and independent editors retain their existing save behavior.

## Personalization

- A preferred Board list may fill Today when no date-specific choice exists.
- Reduced content hides optional supporting copy on Today.
- Larger controls increase the height of primary Today actions.

System Dynamic Type, VoiceOver, contrast, and Reduce Motion behavior remains authoritative.
The Settings tab includes **Visible rows in Today's Focus**: 1–12 or Expand all rows. The local profile stores `todayFocusItemCount` (0 expands all rows); older profiles default to 4. Save commits the draft; Cancel leaves the existing preference intact. This controls viewport capacity on both device layouts, never the number of matching items. All additional matches remain scrollable, preserving configured order and completion filters. The day's total progress remains unchanged.


Settings opens from Account’s gear as a compact directory of focused pages.
The pages share one preference draft: Back retains changes; Save from the Settings directory
or Account commits the full edit and closes Account. Cancel in Account discards the draft.
Studio, review reminders, shortcuts and templates retain independent save controls. Saved
preferences survive profile-only removal. See
[Modular Plan Settings](../../../Doc/Design/Plan-Settings-Navigation.md) for the page map and validation.


Ordinary writing fields explicitly request sentence capitalization, including titles,
subtitles, planning reflections, captions, checklist text and rich-text bodies.
Search, email, URLs, usernames and emoji retain their existing input behavior;
label/category names retain word capitalization and color hex input stays uppercase.
These keyboard traits do not rewrite existing content.

## Optional personal direction

Your profile’s More profile options (during setup), and the optional fields in Account & Settings afterward, now include A little more you. Three collapsible groups collect What matters to me, Who I’m becoming, and A reminder to myself. Suggested values are optional and can be removed; custom values typed with commas are included when the parent profile Save is used, without a separate Add action. Cancel discards the draft, and new direction edits block accidental swipe dismissal

`ProfilePersonalDirection` is an optional `LocalProfile.personalDirection` Codable field, retaining selected/custom values and the user’s own direction and reminder wording. It normalizes surrounding whitespace and duplicate value names without rewriting prose. Empty data remains nil, preserving the original profile encoding when unused. Existing profiles decode with no direction. Parent profile Save/reload and native backup retain the fields; previews and avatar-only profiles do not write them

This first increment is a place to record and revisit personal statements, not an automated personalization engine. It does not display the reminder on Today, alter reflection questions, schedule an alert, or send these words to AI. Cloud/portable-profile schema support still needs explicit implementation; the strict existing portable converter refuses unsupported profile fields rather than silently dropping them

## Shared Account settings modules

Account → gear → Settings offers eight destinations: Appearance & Studio, Today’s Focus, Planning, Reminders & Alarms, Navigation & Shortcuts, Display & Accessibility, Maps, and Your Data. Focus inclusion filters have their own short page. Your Data groups local backup and user-data export; identity and profile removal remain in Account

Account editing owns one complete `LocalProfilePreferences` draft rather than separate copies of every preference field. Back retains that draft; Save in the directory or Account applies the complete edit, and Cancel in Account discards it. Completed-card visibility and automatic section expansion join that same transaction. Studio, reminders, personal reflection settings, shortcuts, templates, and the default Card layout retain their existing independent save controls


## Collapsible personal context

Account groups Planning context and A little more you into separate disclosure rows, initially collapsed. Each header includes a short preview of its current words when populated. A little more you contains the existing values, becoming, and reminder categories; collapsing any level retains the parent-owned draft, including custom values awaiting Save

`ProfilePlanningContextFields.swift` provides the multiline “What is shaping your days right now?” prompt and a Personal reflections entry. It opens the same `PersonalReflectionHistory` used by Today, with the same questions, saved responses and independent save controls. Opening or closing reflections does not save or discard the Account draft. Context remains optional profile text, not an automatic scheduling or personalization input


Account → gear → Settings → Your Account holds the profile creation date and confirmed local-profile removal. The row follows Your Data and appears only for an existing profile. The same choice is available in Choose Icon. **Remove profile only** retains the workspace. **Remove profile and local data** requires a second destructive confirmation and resets the entire device workspace, including archives, pending shares, internal backups, preferences, reminders, and media. External exports and separate online accounts are unaffected. Restore any personal workspace held aside by the demo before resetting. Interrupted removal resumes before normal workspace loading.

Optional Email is edited in Settings → Your Account alongside local-profile details, rather than in the main profile form or initial setup. It remains part of the parent Account draft: Back keeps edits, Save in Your Account applies the full profile draft, and Cancel in Account discards unsaved changes. Existing email values remain stored and unchanged until an explicit Save

Settings directories share `PlanSettingsGroup`: Planning & rhythm (Focus, Planning, Reminders), Appearance & accessibility (Studio, Display), Navigation & tools (Shortcuts, Maps), and Data & account (Your Data, followed by the Account-only Your Account route). Section headings change presentation only; preference drafts, save controls and all destination identifiers remain intact


## Saved places

Account → Settings → Your Account → Saved places manages named addresses such as Home or Work. Add/Update edits the Account draft; Save in Saved places, Your Account, Settings, or Account publishes it. Back keeps draft edits, Cancel in Account discards them, and pending place changes block accidental sheet dismissal. Places can be reordered, edited, removed, and opened in the selected Maps app

`SavedPlace.swift` defines stable UUID/name/address records. Optional `LocalProfile.savedPlaces` preserves old-profile decoding and omits the key when unused. Existing profile copies and preference updates retain the field; native backup/export keeps the complete profile bytes. Addresses are entered manually without location permission. Cloud synchronization and portable profile-schema support remain separate work; the strict portable converter refuses unsupported profile fields rather than discarding them

The shared Card/Note Locations picker reads saved places when opened. Selecting one copies the address into the ordinary location-options draft and uses the existing checked item Save path. Address alternatives are deduplicated; existing choices remain available. Names stay in the profile, while items retain independent address strings, so later profile edits or removal do not rewrite scheduled content or existing maps destinations. New-item and template location pickers use the same component

`SavedPlacesTests` covers legacy profiles, normalization, invalid drafts, profile round trips, order and identity, independent Card/Note copies, deletion boundaries, native backup bytes, and read-only screen rendering


**Display & Accessibility → Comfort Mode** defaults to off. By default it sets a minimum Dynamic Type size of XX Large, enlarges standard controls that support control sizing and keeps navigation labels visible. Larger system text remains intact. Use the Text size slider in either mode to preview the device default and each larger size. Turning Comfort Mode on or off resets the slider to that mode’s default. Save applies both choices together. Removing the profile clears both local choices. If text is too large to reach Settings, hold New and choose **Use Device Text Size**. This restores the device text size immediately while preserving Comfort Mode and your data.

Saving changes in Display & Accessibility shows a six-second reminder about the New menu shortcut. Undo restores the previous display choices together and keeps other saved edits. The New menu reset also offers Undo.

In Debug, creating a profile named \`Alan\` or \`Alan Kowaleski\` defaults Comfort Mode to on. An explicit switch choice wins. Editing a profile never reapplies this default. The shortcut works independently of private saved places and routine selection.

Debug builds can optionally seed saved places on the first save of a matching new profile via `DevelopmentSavedPlaces`. The private configuration is kept outside committed source under Work/Development; Release uses neither the private input nor the seed code. Existing profiles and intentionally cleared places are never reseeded. See [local development defaults](../../../Work/Development/README.md) for setup and disabling the shortcut

The private Debug shortcut can also define profile-name aliases and Jmr title-to-place mappings. Matching profiles receive current Saved places addresses only in newly generated Jmr instances and previews. A private direct-address mapping supports development-only destinations without adding extra saved places. Existing Weeks, stored templates, other template IDs, editing locks, and authored location overrides are preserved

Cards and Notes also offer **Locations → Manage saved places**, opening the same saved-place editing surface in its own draft. Save updates only places in the latest matching local profile and preserves independent app preferences; changed saved-place baselines or removed/replaced profiles are rejected. Cancel discards only that saved-place draft, and returning to Locations keeps its active address and alternatives unchanged. The Locations list refreshes from profile storage after saved-place changes. Users without a profile can create one from this entry point

Getting Started proposes **Use [template] for future Weeks** as on after a Week template is chosen or a personal Week routine is saved. The choice is committed only when setup completes; resuming setup preserves a previously saved off choice. Turning it off shows an informational notice that future Weeks will start blank. Completing setup with that off choice also clears an earlier default Week template, while leaving current plans and the template library contents intact. Skip setup continues to leave pending default choices uncommitted
