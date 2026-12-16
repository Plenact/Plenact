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

## Large collections

Review starts with five items from **From today**, when available. A group menu exposes counts for All, From today, Earlier overdue, On the Table, and optional In the Queue. Classification is exclusive, with today's work first, then earlier overdue items, then Queue or Table; one item is not duplicated between groups. Search matches titles and source names within the chosen group. Select All and Browse all to inspect the complete eligible set.

Sessions retain a stable set of up to five identities. Confirmed decisions remove pending rows without automatically replenishing the batch. Review another five sets remaining batch items aside for this session and selects unseen identities. Review later does the same for one item without changing its content, date, location, or saved decisions. Revisit items set aside and Browse all make these items accessible again. Search/group changes select a fresh slice of the matching items; session exclusions reset when the view is reopened.

Rows expand individually to reveal dates, actionable suggestions, and decision menus. Generic repeated recommendations are omitted. Decision history is collapsed by default. Enough for tonight closes the standalone review without requiring an empty list.

The synthetic large-review regression creates 50 Table items plus 10 scheduled unchecked Day Cards and 20 unscheduled Day Cards. It verifies that all 80 eligible identities are reached in 16 disjoint batches, and exports `Documents/LargeReviewScenario.plist` in the dedicated test simulator for deliberate QA seeding. This fixture is not part of production defaults.

Expanded review rows provide Open Card or Open Note using the existing owner-qualified Week/Library destination. The review stays presented beneath the item, preserving search, group, batch, and expanded-row state on return.

Review-row controls use explicit borderless button styling so a touch on Open Card/Note does not also invoke Review later. Session initialization runs once per review presentation, preserving the selected group, search, batch, and expanded rows when a detail cover returns.

A collapsed Show full list section at the bottom exposes every remaining eligible item, including items set aside in the session, independently of search and group selection. It shares the same safe opening and decision controls; expanding it does not change the five-item batch.

Daily and weekly item-action confirmations use short labeled blocks (Item, What happens, Details, Record). Copy is specific to the selected action; move confirmations explicitly distinguish placement in a Day list from changing a deadline.

All confirmed daily and weekly item decisions show an action-specific accessible success notice after the full checked review save returns successfully. Nested transfer notices are suppressed during review moves, avoiding premature or duplicate feedback before review persistence has committed. Cancelled or failed decisions do not show success.
