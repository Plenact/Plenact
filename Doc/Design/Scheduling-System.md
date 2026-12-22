# How Plenact schedules a day

*An overview of the scheduling system in Plenact for iOS and the ideas still under consideration.*

“Have lunch with Percy on Wednesday” can mean three different things. You might have a table booked for noon. You might know the day and still be working out the time. Or you might simply want to see Percy soon.

**How much do you actually know about when this should happen?** Plenact lets you record that much today and refine the plan as you learn more.

## What works today

There are **13 ways to express timing** in this guide. Three describe a specific date or clock time, six identify a flexible calendar period, three leave the date open, and one describes an expected arrival. The Flexible picker contains all nine phrases from the middle two families. Expected Window has its own editor and combines a start and finish.

This is a count of user choices. A Card or Note can also have no schedule at all. Start, due dates, reminders, routines and list placement answer different questions and are covered below.

### 1. Specific dates and times

| Choice | Example | What you know |
| --- | --- | --- |
| Date only | Lunch with Percy on Wednesday | The day is settled. You can agree on a time later. |
| Time only | Wake at 5 AM | The clock time is settled. A dated Day list can supply the day. |
| Date & time | Meet Percy on Wednesday at noon | Both the day and the time are settled. |

A time-only entry does not repeat by itself. A date-only entry does not imply a midnight appointment.

### 2. Flexible timing with calendar boundaries

Turn on **Flexible** in the schedule editor and choose **When**. These six choices each resolve to a day or range when you make the selection.

| Choice | Example | Calendar meaning |
| --- | --- | --- |
| Later today | Send the photos | The reference day, with no assumed hour |
| Tomorrow | Call the insurance company | The following calendar day |
| Sometime this week | Review the proposal | From the reference day through the current week’s end |
| This weekend | Walk the dog by the lake | Saturday and Sunday, or just Sunday when chosen on Sunday |
| Next week | Meet a community partner | The next full week, using the calendar’s first weekday |
| Sometime this month | Schedule a massage | From the reference day through the last day of that month |

**Tomorrow stays put.** If you choose Tomorrow on Monday, the plan points to Tuesday. Open it on Wednesday and you can still see which Tuesday you meant. Plenact saves the calendar boundaries so the intention cannot drift forward overnight.

### 3. Open-ended intentions

The same **When** menu includes three choices without calendar boundaries.

| Choice | Example | Why choose it |
| --- | --- | --- |
| Soon | Call Mom | You want to come back to it in the near future. |
| When I have time | Sort the workshop photos | You need some breathing room first. |
| Someday | Visit Italy | You want to keep a possibility alive. |

An unscheduled Card says nothing about timing. **Someday** records a deliberate choice to leave the horizon open. Neither creates a deadline. **Up for Brew** answers a separate question about where to keep an idea.

### 4. Expected Window

Suppose a grocery delivery is expected between **4 PM and 6 PM**. You need to be ready for the doorbell, but you can spend those two hours doing something else. A workshop from 4 PM to 6 PM occupies the same stretch of the clock and means something quite different.

For the delivery, use **+ → Expected Window** on the Card. Set a dated opening and a later dated finish. For the workshop, use an ordinary start and finish.

| Moment | What Today’s Focus can show for the delivery |
| --- | --- |
| Before 4 PM | **Expected** with the arrival range |
| From 4 PM until just before 6 PM | **Window open** |
| At 6 PM or later | **Did it arrive?** for an unfinished, unlocked item |

The arrival question offers **Mark received**, **Open to reschedule** and **Leave open**. Mark received completes the item. Leave open dismisses the question for that view without changing the schedule. Reaching the end never confirms delivery on the user’s behalf.

A reminder set for 15 minutes before this window counts back from the opening and targets 3:45 PM, subject to notification settings and permissions.

## What else can a schedule express?

Start describes when something begins. Finish or Due describes when it ends or is due. You can use either independently or pair them. A flexible finish can express a preference without imposing a hard deadline.

### The intention behind the time

The schedule editor offers **Time of day** when there is no exact clock time. Expand **Additional details** to describe the commitment. All these fields are optional.

| Field | Choices or meaning |
| --- | --- |
| Time of day | Morning, Afternoon, After Work, Evening, Tonight. Leave it at Anytime for no preference. |
| Importance | Mild, Moderate, Important, Very Important, Essential |
| Commitment | Considering, Tentative, Intended, Confirmed |
| Flexibility | Fixed, Somewhat Flexible, Very Flexible, Whenever Possible |
| Context | A personal explanation of why this timing matters |

**Flexible** changes how you specify when. **Flexibility** describes how easily the plan can move. You can have a precise appointment that is easy to reschedule, or an essential task that can happen any time this week.

> **Call Percy**
>
> Tomorrow · After Work
>
> Important · Intended · Very Flexible
>
> Give him a little time to settle in after his shift.

After Work carries meaning without assigning a clock time. If you agree on 6 PM, you can replace the phrase with a dated time and change the commitment to Confirmed. Context stays out of list badges. History and backups may retain it, so treat those copies as private.

## How the pieces work together

### List placement and calendar visibility

- **Set the start first on a new item.** A start that resolves to a single day can select that Day list automatically, even in another week.
- **Choose a list first.** If the start points to a different day, you can keep your chosen list or accept the move. An existing saved item also asks before moving.
- **Keep a range intact.** A multi-day intention can match several calendar days while the item stays in one list. Calendar and evening review can use the range. Today’s Focus draws from the current Day list.
- **Keep the timing independent.** A time alone supplies no new day. An open intention supplies none either. The Scheduled list is a place to organize work, and a Card can have a schedule while living elsewhere.

### Reminders and alarms

You can request several Start reminders, including one at the event and others a chosen number of minutes beforehand. Each needs a concrete reference point.

| Timing | How a Start reminder gets its reference point |
| --- | --- |
| Date & time | Use the entered timestamp. |
| Date only | Choose a reminder clock time. |
| Time only | Use the owning Day list’s date or choose a day in an undated list. |
| Flexible or open | Choose an explicit reminder day and clock time. The intention can stay flexible. |
| Expected Window | Use the opening timestamp. |

An item can follow Plan settings, turn alerts off, or use a notification or alarm. Early alerts use notifications. Delivery depends on settings, device permissions and scheduling capacity. Up for Brew is excluded from reminder planning. See [Start reminders](Start-Reminders.md) for delivery and recovery rules.

### Routines and review

A routine describes the pattern you want to reuse. Applying it creates live plans you can change as the week unfolds. A flexible phrase in a template resolves for the new occurrence. Personal timing context is stripped when capturing a template.

At the end of the day, **Post → What belongs next?** gives unfinished work another decision. If Wednesday lunch fell through, you might choose a new date, move the idea to another list or leave it where it is. The useful outcome is knowing what you want to do next.

## Ideas under consideration

These are possibilities for future design, not available schedule controls or release commitments. The examples describe behavior that would still need to be built.

| Idea | What someone might want to say | Question to resolve |
| --- | --- | --- |
| Recurrence | Every other Friday | Can I change one occurrence without changing the series? |
| Conditional timing | When the weather improves | Who decides the condition is met? |
| Dependency | After the database is online | What happens if the linked Card is deleted? |
| Relative timing | Three days after my appointment | Should moving the appointment move this too? |
| Estimated duration | I’ll need about 45 minutes | Can I estimate effort before choosing a start? |
| Availability | I’m free between 2 PM and 5 PM | How should available time appear alongside occupied time? |
| Waiting on someone | Waiting for Alan’s feedback | When would a follow-up be helpful? |
| Preferred and firm deadlines | Ideally Wednesday, absolutely by Friday | Which date should trigger overdue status? |
| Seasonal timing | When spring arrives | How should the season be defined for this person? |
| Location-based timing | Next time I’m at Walmart | Can the person opt in and control location access? |
| Energy-based timing | When I have enough energy | How could someone express capacity on their own terms? |
| Shared opportunity | When Percy and I are both free | What could we coordinate without revealing either calendar? |

Two other ideas concern how people enter a schedule. Plenact could propose timing from a sentence or offer to infer After Work from a routine. Both should let the person inspect the proposed time before accepting it.

## Implementation and verification

For maintainers, the four families above describe the experience. The underlying model is smaller.

- [PlenactSchedule](../../Src/Models/PlenactSchedule.swift) represents one endpoint. A Card or Note has a start and a finish. Each can hold a date with a precision, a flexible expression with saved bounds, an open expression or no value.
- Expected Window reuses two ordered Date & time values with an expected flag on the start. The opening is inclusive and the finish is exclusive. [Today’s Focus](../../Src/Features/Today/TodayFocus.swift) derives the visible phase.
- [The iOS model guide](PlenactSchedule.md) covers persistence, compatibility and the shared versioned definition. [The reminder planner](../../Src/Features/Planning/PlanReminderModels.swift) resolves alert times separately.
- [Capture tests](../../Test/Capture/CaptureTests.swift) cover placement and expected windows. [Reminder tests](../../Test/Planning/PlanReminderTests.swift) check alert timing. [Portable reconstruction tests](../../Test/BugFixes/Fix03FocusTitleTests.swift) include an expected Note.

**Design principle for future work** — Preserve what the person meant when the plan was made. When a feature needs more precision than the person supplied, ask for the missing detail.
