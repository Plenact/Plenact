# What belongs next?

## First release

Post provides a dedicated **What belongs next?** row beneath today's review. The same decision experience remains step 2 of Today's Review. Opening the dedicated entrance does not advance or complete the three-step review.

Candidates include today's Day-list content and priorities, items scheduled for today, earlier overdue items, and active On the Table content. In the Queue is optional and starts hidden. Completed, inactive, divider, and Reference-labelled items are excluded from pending decisions. Workspace search supplies active owners and lists; each candidate retains its owner-qualified identity.

Users can leave an item in place, move it onto the Table, choose tomorrow or another day, return it to the Queue, mark a Card complete, or archive it. Each action requires confirmation. Existing move behavior preserves item details and existing dates; moving onto another Day list is not an implicit deadline change. Nothing is copied or automatically moved by a recommendation.

## Gentle suggestions

A persistent **Show gentle suggestions** switch permits a quiet review. Suggestions use recorded facts: an earlier due date, retained move decisions, or the choice of another day versus leaving work in place. They never infer motivation, diagnose behavior, or automatically schedule work. Time-only values are not treated as overdue calendar dates.

## Progress and safety

Confirmed decisions use the existing checked daily-review transaction and retain source, destination, action, and timestamp. They survive leaving the view, and pending items exclude decisions already accepted that day. Existing baseline conflict and rollback handling remains in force. Leaving without selecting an action does not alter content. No review completion or empty-list requirement is introduced.

## Next increments

Dated **bring forward for consideration** intentions, a dedicated Up for Brew collection/filter, optional decision reasons, workload-aware suggestions, and Sunday-specific Queue invitations remain follow-up work. A consideration date must stay distinct from a scheduled start or deadline. These are not represented by fabricated dates in this release.

## Verification

Focused tests cover scheduled Notes, overdue items, optional Queue inclusion, inactive/reference exclusion, date-only versus time-only recommendations, owner-qualified move-history checks, and existing review persistence. Manual checks: enter from Post and review step 2; confirm a move and reopen; cancel an action; turn suggestions off; enable Queue; verify the original item and its retained details at its chosen destination.
