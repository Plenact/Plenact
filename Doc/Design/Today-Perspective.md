# A little perspective

> **Data-model context — October 24, 2026:** The [current application/data plan](../Strategy/Architecture/Application-Data-Plan.md) supersedes older cloud, ownership and cross-device assumptions below. Model 1.0 is published for iOS/web/Windows; runtime synchronization remains unimplemented. Dated feature/design evidence below retains its original scope.

The lower Today section offers optional perspective after capture, Focus, and the
user’s pinned shortcuts. It is not another ranked task feed or a required step.

- **Close the loop** hosts the existing daily and weekly review invitations and
  Planning rhythm controls. Timing, Later, Skip, opt-in notifications, and manual
  review routes remain governed by Review Rhythm settings.
- **Worth noticing** appears only when today’s canonical Day list contains
  completed non-divider items. It shows a count and the first two in source order,
  then opens Today’s Post space for reflection. These are completed items on that list,
  not claims that completion happened today. No streak, score, or inferred emotion.
- **A glance at tomorrow** reads the dated calendar’s next local day, including
  week boundaries. It shows up to two unfinished non-divider items in source order
  and the remaining count. Absent and empty lists have different copy. Its action
  opens Tomorrow’s Plan; browsing the panel does not create or move content.

Panels use Today’s existing translucent surfaces, short sentences, readable labels,
and one main next step. The completion panel disappears when irrelevant. Essential
reminders retain their existing paths; no action depends on discovering this area.

This first pass does not invent summaries, infer recent wins from completion flags,
rank overdue work, or automatically carry anything into another day.

## Moving between the two spaces

Browse this week stays close to the planning shortcuts and uses adaptive secondary
text color for a quieter transition. On iPhone, a 56-point
inset before the perspective section preserves a quiet transition without the
previous 120-point blank pause. The heading and landscape introduce the lower space.

The outer Today scroll view uses native scroll target settling. A deliberate upward
swipe crossing the perspective reveal boundary settles at the start of perspective,
clamped to the available scroll range. A downward swipe crossing back above the
shortcut captions settles at the top. Short movements and scrolling within either
space keep their ordinary destinations. Focus’s nested list has no snap behavior.
Reduce Motion disables this optional snap and retains ordinary scrolling.

## Landscape entrance

When Worth noticing is absent, the decorative landscape sits above Close the loop.
Its space stays reserved while the artwork rises from below the panel edge and
fades from fully transparent to fully visible over 1.8 seconds. The entrance begins
as soon as its reserved space enters the Today scroll viewport.

The first visit animates. Each later entry restarts a five-minute cooldown; returns
within that interval show the landscape immediately. The last visit is remembered
per scene across navigation. There is no repeating timer or change to user plans.
Reduce Motion shows the artwork immediately without a rise or fade.

## Browsing action retreat

On iOS 18 and later, Browse this week stays visible during scrolling into the lower
space. The lower heading’s measured viewport position identifies this space, including
short content whose scroll destination is clamped by screen insets. After native
scrolling settles there, the button moves upward and fades out over
0.8 seconds. Returning toward the planning area restores it. Its layout space stays
reserved, and the hidden action receives neither taps nor accessibility focus.
Reduce Motion changes visibility without movement or animation. Earlier systems
keep the action visible because native scroll-phase reporting is unavailable.

## Artwork visibility recovery — December 16, 2026

The landscape is drawn in its reserved slot independently of scroll visibility callbacks. A missing viewport measurement or interrupted appearance must not leave it transparent or displaced offscreen. Visibility changes now gate only the optional sunrise; leaving cancels that animation and restores the settled sun position. The five-minute visit cooldown and Reduce Motion behavior remain. Regression coverage renders the section without a scroll viewport and checks that the hills remain visible, alongside existing cooldown and presentation tests.

## Moving the sun

Touch the sun and drag it across the sky. A light pickup haptic and a warmer
glow acknowledge the touch. A flick adds a short glide. After about five seconds
the sun returns to its original position. Catch it again to interrupt the return.
The sun remains decorative and never changes plans, dates, or saved preferences.

Only the sun receives drags. The surrounding artwork remains available for
scrolling. Reduce Motion keeps direct placement and glow, removes enlargement
and momentum, and resets the position without animation. Leaving the scene
clears the temporary placement. The original sunrise cooldown still applies.

For device verification, drag vertically from the sun and then from open sky.
Only the second gesture should scroll Today. Flick toward each edge, catch the
returning sun, and repeat with Reduce Motion enabled. Check the light pickup
haptic on a supported iPhone.
