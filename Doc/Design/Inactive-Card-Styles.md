# Inactive and completed Card styles

## Choosing a default

Open **Account → Settings → Appearance & Studio → Inactive & Completed Cards**

The choice saves immediately for this profile on this device. Profiles without a saved or inherited preference start with **Quiet paper** and **Natural fold (B)**, including My Week. Existing selections are preserved.

| Style | Treatment |
| --- | --- |
| Original marker | Existing appearance with the small pause icon and Inactive label |
| Softened paper | Warm paper surface, quieter text and a softer shadow |
| Quiet side rail | Existing surface with a thin grey rail |
| Compact resting state | Condensed content with a disclosure control |
| Softened paper + italics | Paper surface with dark grey italic titles and supporting text |
| Compact paper + italics | Compact content with the paper and italic treatment |
| Quiet paper | Compact italic text on warm paper with a folded corner |

## Quiet paper

Select **Quiet paper** in the inactive styles, then choose a **Paper fold** from the three previews. **Whisper fold** is small and flat, **Natural fold** is the default with a light shadow, and **Warm fold** adds a golden tint. Changing the fold leaves the schedule and template intact.

The fold replaces the pause icon and Inactive line. VoiceOver still identifies inactive titles. Planned dates remain in the editor. For completed Cards choose **Completed style → Use inactive style** to show the actual completion date and time when recorded. An unfinished Card never displays a planned finish as a completion.

## Other compact styles

Compact previews keep the title, completion control, available schedule and disclosure visible. Disclosure expands the preview without activating the Card; tapping the row continues to open its editor. Titles still follow accessibility text sizing. Active Cards keep their existing appearance, and activation restores that appearance without rewriting colors or artwork

These styles apply to shared Board/Day previews and dense List rows. Detail editors keep their existing artwork and inactive status controls

## My Week template preference

My Week (formerly Jmr) activity Cards retain `appearance.inactiveStyle = compactPaperItalics`. This item preference takes priority over every profile style except Quiet paper and copies into newly applied routines. It is dormant while a Card is active

Bundled routine revision 11 fills absent style preferences in the recognized Jmr template while preserving explicit preferences, locked Cards and other templates. Existing scheduled Cards are not retroactively changed

## Storage and compatibility

UserDefaults stores the style and fold locally under `Plenact.InactiveCards.style.v1.<profile>` and `Plenact.InactiveCards.fold.v1.<profile>`. The suffix is the profile UUID or `guest`. The previous unsuffixed style remains a fallback until the profile chooses a style.

The optional native `ItemAppearance.inactiveStyle` field survives Codable/native backups and template copying; an absent override inherits the default. Model 1.0 portable conversion explicitly rejects this field until a reviewed portable schema supports it, preventing silent loss of the preference


## Completing a Card

Check a Card to save its completion immediately. The checkmark draws in, the title softens and the preview settles. Use the chevron to see compact details without reopening the task. Marking it unfinished restores the active preview. Picture, title and text layouts retain their format with the default style.

**Completed style** offers Soft sage + compact, Soft sage, Quiet paper, Completion rail, Resting Card (compact), Original character and Use inactive style. The last option follows the existing inactive preference and template overrides. The new choice uses `Plenact.CompletedCards.appearance.v1`. Until a choice is made, devices that previously disabled inactive styling for completed Cards use Original character.

With Hide Completed on, a direct completion tap briefly keeps the checked row visible before it closes. Reduce Motion skips the animated check and compact transition. To verify, try completing and reopening a Card in a Week and a Day, then repeat with hiding enabled. Check the remaining order and turn hiding off to see the completed Card again.

## Completed content options

The same Settings page provides these independent controls, saved immediately on this device

| Option | Default | Behavior |
| --- | --- | --- |
| Completed style | Soft sage + compact | Applies a soft green tint and tucks details behind the chevron on standard completed Cards |
| Hide Completed Cards? | Off | Hides checked-off Cards from Board/Day rows, Today’s Focus rows, and Library saved-filter/label results |
| Hide completed day lists from their Week boards? | Off | Hides calendar Day columns dated strictly before today, regardless of Card completion |

**Completed Day means a day that has already passed in time**, not a Day whose tasks are all checked off. For example, on February 1, 2026, every January 2026 Day is eligible for hiding, including empty Days or Days with unfinished Cards. Today, future Days, and undated Lists remain visible. Date comparisons use calendar day boundaries rather than a rolling 24-hour cutoff

These are display projections only: Cards, Day lists, schedules, history and completion totals remain in storage. Turn hiding off to restore listings. General workspace search and calendar navigation remain available, and a Week with every Day hidden offers **Show completed Day lists**

List reordering maps filtered offsets back to canonical records. Week boundary jumps and Card-drag edge navigation skip hidden Day columns
