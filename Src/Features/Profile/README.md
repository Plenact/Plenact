# Local Profile

This feature provides a local-only identity, Today avatar, Account & Settings screen, and personalization without passwords, authentication, accounts, or network access.

## Contents

- `ProfileModels.swift`: Codable local identity, avatar palette, and preferences.
- `LocalProfileStore.swift`: versioned local persistence isolated from Board data.
- `AccountSettingsView.swift`: profile creation/editing, shared preference controls, privacy details, and profile removal.
- `PlanSettingsView.swift`: compact settings directory and checked shared-draft save lifecycle.
- `PlanSettingsPages.swift`: focused preference modules, navigation labels, and bindings.

Week example loading is not a profile setting. Use **Library → + Examples → Load Example Week View**; **Undo Last Load** is in that same chooser. These confirmed Week-replacement actions retain their existing local undo format and do not change personal collections or profile data.

## Data Boundary

The profile is stored in local `UserDefaults` under `Plenact.LocalProfile.v1`. Removing it does not remove Board cards, labels, Today selections, or attachment files. Email is optional local text and is not verified or transmitted.

No password, token, Sign in with Apple credential, analytics identifier, or remote account is created. Future authentication should replace or wrap the store boundary rather than changing the local profile into a pretend online account.

## Account & Settings navigation

A segmented Account / Settings control sits directly below the sheet's navigation bar on iPhone and iPad. Account opens by default. Each tab has its own scrolling form; the selector stays above the form. Profile and preference drafts live in the parent view, so switching tabs preserves edits until the existing Save or Cancel action. Avatar editing and shortcut selection keep their existing navigation and save behavior.

## Personalization

- A preferred Board list may fill Today when no date-specific choice exists.
- Reduced content hides optional supporting copy on Today.
- Larger controls increase the height of primary Today actions.

System Dynamic Type, VoiceOver, contrast, and Reduce Motion behavior remains authoritative.
The Settings tab includes **Visible rows in Today's Focus**: 1–12 or Expand all rows. The local profile stores `todayFocusItemCount` (0 expands all rows); older profiles default to 4. Save commits the draft; Cancel leaves the existing preference intact. This controls viewport capacity on both device layouts, never the number of matching items. All additional matches remain scrollable, preserving configured order and completion filters. The day's total progress remains unchanged.


Plan Settings opens from the gear in Today’s header as a compact directory of focused pages.
The pages share one preference draft: Back retains changes; Save from any preference page
commits once and closes Settings; Cancel from the directory discards the draft. Studio,
review reminders, shortcuts and templates retain independent save controls. Preferences still
save without creating a profile and survive profile removal. See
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
