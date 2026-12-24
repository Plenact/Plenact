// -------------------------------------------------------------------------------------------------
// @file       PlanningTemplates.swift
// @brief      Reusable routine snapshots, bundled starters, and application policy
// @details    Defines Day and Week templates with source calendar conventions, versioned routine
//             storage, and bundled defaults. Builds destination-safe content by remapping
//             identities and links, shifting relative dates, and preserving example focus markers
//             before checked publication
//
// -------------------------------------------------------------------------------------------------
import Foundation


///
/// Retains demonstration markers for routine examples
///
/// @section    Purpose
///     Keeps important, bookmarked, and all-day source IDs available for remapping when examples
///     are applied to a live destination
///
struct PlanningExampleFocus: Codable, Hashable
{
    var important:  Set<Int> = []       /* Importance selection state */
    var bookmarked: Set<Int> = []       /* Saved Card selection state */
    var allDay:     Set<Int> = []       /* All day                    */
}


///
/// Retains a reusable Day or Week planning snapshot
///
/// @section    Purpose
///     Stores source calendar conventions and List mappings separately from live scheduled content,
///     including optional example focus markers
///
struct PlanningRoutineTemplate: Codable, Hashable, Identifiable
{
    ///
    /// Distinguishes Day routines from Week routines
    ///
    /// @section    Purpose
    ///     Selects template scope while the enclosing snapshot retains its source calendar and List
    ///     mapping
    ///
    enum Kind: String, Codable, CaseIterable
    {
        case day = "Day", week = "Week"
    }

    var id = UUID()                             /* Record UUID                */
    var name:         String                    /* Display or lookup name     */
    var kind:         Kind                      /* Content kind discriminator */
    var anchorKey:    String                    /* Anchor key                 */
    var timeZoneID:   String                    /* Time zone ID               */
    var firstWeekday: Int                       /* Calendar week boundary     */
    var collection:   PersonalCollection        /* Personal collection record */
    /// Calendar weekday -> source list identity; Day templates contain one source list
    var weekdays:     [Int: Int]                        /* Ordered weekday values */
    var exampleFocus: PlanningExampleFocus? = nil       /* Example focus          */

    ///
    /// @fcn        PlanningRoutineTemplate.calendar
    /// @brief      Resolve calendar for PlanningRoutineTemplate
    /// @details    Sets `value`, `value.timeZone` and `value.firstWeekday` before returning
    ///
    /// @return     (Calendar) calendar
    ///
    var calendar:     Calendar          /* Date calculation calendar */
    {
        var value = Calendar(identifier: .gregorian)    /* Calendar for date calculations */

        value.timeZone = TimeZone(identifier: timeZoneID) ?? .current
        value.firstWeekday = firstWeekday

        return value
    }

    ///
    /// @fcn        PlanningRoutineTemplate.itemCount
    /// @brief      Resolve item count for PlanningRoutineTemplate
    /// @details    Uses `collection.lists.flatMap`
    ///
    /// @return     (Int) item count
    ///
    var itemCount: Int          /* Item count */
    {
        collection.lists.flatMap(\.cards).filter
        {
            !$0.isSectionDivider
        } .count
    }


    ///
    /// @fcn        PlanningRoutineTemplate.demonstratingFocus
    /// @brief      Add explicit Focus metadata to a bundled example
    /// @details    Returns a copy with demonstration importance, bookmarks, and date-only Up Next
    ///             markers while preserving the intended timed schedules
    ///
    /// @return     (Self) constructed value
    ///
    /// @note       Explicit bundled demonstrations only; ordinary captured templates have no demo
    ///             markers
    ///
    func demonstratingFocus() -> Self
    {
        var copy  = self                        /* Independent working copy */
        var focus = PlanningExampleFocus()      /* Today Focus selection    */

        for list in collection.lists
        {
            let tasks = list.cards.filter       /* Linked priority tasks */
            {
                !$0.isSectionDivider && $0.displayFormat == .card
            }

            if id == PlanningRoutineLibrary.jmrID
            {
                focus.important.formUnion(tasks.filter
                    {
                        ["Work", "Gym"].contains($0.word)
                    } .map(\.id))
                focus.bookmarked.formUnion(tasks.filter
                    {
                        $0.word == "Gym"
                    } .map(\.id))
            }
            else
            {
                if let first = tasks.first
                {
                    focus.important.insert(first.id)
                }

                if let bookmark = tasks.dropFirst().first ?? tasks.first
                {
                    focus.bookmarked.insert(bookmark.id)
                }

                if let untimed = tasks.first(where:
                    {
                        $0.startDate == nil && $0.dueDate == nil
                    })
                {
                    focus.allDay.insert(untimed.id)
                }
            }
        }

        copy.exampleFocus = focus

        return copy
    }


    ///
    /// @fcn        PlanningRoutineTemplate.capture(name:week:day:calendar:)
    /// @brief      Capture a reusable day or week routine
    /// @details    Copies the chosen planning content while removing per-instance completion,
    ///             reaction, and other transient state that should not carry into a fresh
    ///             application
    ///
    /// @param[in]  name      Storage file name, symbol name, or accessible control name selected
    ///                       for this operation
    /// @param[in]  week      Dated planning week being inspected or saved
    /// @param[in]  day       Calendar day represented by the result
    /// @param[in]  calendar  Calendar supplying local-day, time-zone, and week-boundary rules
    ///
    /// @return     (Self) constructed value
    ///
    /// @throws     Explicit failures include `CocoaError(.validationMissingMandatoryProperty)`.
    ///             Errors from throwing dependencies propagate unless handled within this operation
    ///
    static func capture(name: String, week: DatedPlanningWeek, day: Date? = nil, calendar: Calendar) throws -> Self
    {
        var collection = week.collection        /* Personal collection record */

        collection.savedCardIDs = []

        let sourceLists = week.collection.lists.filter          /* Source lists */
        {
            !$0.isArchived
        }

        var weekdays: [Int: Int] = [:]          /* Ordered weekday values */

        if let day
        {
            guard let id = week.dayListIDs[PlanningDate.key(day, calendar: calendar)],
            let list = sourceLists.first(where:
                {
                    $0.id == id
                })
            else
            {
                throw CocoaError(.validationMissingMandatoryProperty)
            }

            collection.lists = [list]
            weekdays[calendar.component(.weekday, from: day)] = id
        }
        else
        {
            collection.lists = sourceLists

            for (key, id) in week.dayListIDs
            {
                if let date = PlanningDate.date(key, calendar: calendar), sourceLists.contains(where:
                    {
                        $0.id == id
                    })
                {
                    weekdays[calendar.component(.weekday, from: date)] = id
                }
            }
        }


        ///
        /// @fcn        PlanningRoutineTemplate.capture.reusableChecklist(_:)
        /// @brief      Strip instance-specific state from a captured checklist
        /// @details    Recursively builds checklist content suitable for a reusable routine rather
        ///             than retaining live linked-card ownership
        ///
        /// @param[in]  source  Original content or location supplying the operation
        ///
        /// @return     (KanbanChecklist) checklist content stripped of instance-specific state for
        ///             reuse
        ///
        func reusableChecklist(_ source: KanbanChecklist) -> KanbanChecklist
        {
            let items = source.items.map        /* Items being processed */
            {
                item -> KanbanChecklistItem in

                var content = item.content      /* Content being processed */

                if case .actionDetail(let detail) = content
                {
                    content = .actionDetail(
                        KanbanChecklistActionDetail(
                            id: detail.id, description: detail.description,
                            checklists: detail.checklists.map(reusableChecklist)))
                }

                var result =                                                                    /* Accumulated output value */
                    KanbanChecklistItem(id: item.id, title: item.title, content: content)

                result.linkedCollectionID = item.linkedCollectionID

                return result
            }

            return KanbanChecklist(id: source.id, title: source.title, subtitle: source.subtitle, style: source.style, showsCompletedCount: source.showsCompletedCount, items: items, completedItemIndices: [])
        }


        for index in collection.lists.indices
        {
            collection.lists[index].archivedCards = []
            collection.lists[index].subtitleOverride = collection.lists[index].subtitle
            let reusableCards = collection.lists[index].cards.map
            {
                card in

                var copy = card;        /* Independent working copy */

                copy.reactions = nil;
                copy.comments = [];
                copy.dismissedActivityIDs = [];

                copy.clearResolution()
                copy.isTitleChecked = false
                copy.completionEvents = nil
                copy.routineOrigin = nil
                copy.editHistory = nil
                copy.metadata = nil
                copy.startSchedule.intent.context = nil
                copy.finishSchedule.intent.context = nil
                copy.checklists = card.checklists.map(reusableChecklist)
                copy.descriptionOverride = card.descriptionOverride
                copy.subtitleOverride = card.subtitle

                return copy
            }
            // Fresh assignment avoids copying old feedback through the List's History tracking
            collection.lists[index].cards = []
            collection.lists[index].cards = reusableCards
        }

        return Self(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines), kind: day == nil ? .week : .day,
            anchorKey: day.map
            {
                PlanningDate.key($0, calendar: calendar)
            }
            ?? week.startKey,
            timeZoneID: calendar.timeZone.identifier, firstWeekday: calendar.firstWeekday, collection: collection,
            weekdays: weekdays)
    }
}


///
/// Retains the versioned routine library and bundled defaults
///
/// @section    Purpose
///     Keeps editable templates, the preferred Week routine, and one-time bundled revision state
///     separate from scheduled Weeks
///
struct PlanningRoutineLibrary: Codable, Equatable
{
    var revisions: [PlanningTemplateRevision]? = nil
    var version = 1                                     /* Serialized format version   */
    var templates:     [PlanningRoutineTemplate]        /* Reusable planning templates */
    var defaultWeekID: UUID?                            /* Default week ID             */
    /// Optional for older v1 libraries; records the one-time addition/default selection of Jmr
    var bundledRoutineRevision: Int?        = nil                       /* Bundled routine revision */
    static let jmrID                        =                           /* Jmr ID                   */
        UUID(uuidString: "B28FA7CD-1928-44CA-99E0-CDA2EE840003")!
    static let jmr: PlanningRoutineTemplate =                           /* Matching jmr entry       */
    {
        var calendar = Calendar(identifier: .gregorian)         /* Date calculation calendar */

        calendar.timeZone = TimeZone(identifier: "America/Chicago")!
        calendar.firstWeekday = 2

        let anchor =                                                    /* Layout anchor position         */
            PlanningDate.date("2026-10-12", calendar: calendar)!
        var week   =                                                    /* Dated Week under consideration */
            DatedPlanningWeek.make(for: anchor, calendar: calendar)

        /// @section Purpose
        ///     Describe a bundled routine slot with its title and Start and Finish clock
        ///     components
        typealias Slot = (title: String, startHour: Int, startMinute: Int, stopHour: Int, stopMinute: Int)

        let weekdays: [Slot] = [        /* Ordered weekday values */
            ("Wake", 4, 0, 4, 30),
            ("Morning Starbucks Pow-wow", 5, 0, 6, 30),
            ("Work", 7, 0, 17, 0),
            ("Gym", 17, 0, 18, 0)
        ]
        let saturday: [Slot] = [        /* Saturday lookup entries */
            ("Wake", 5, 0, 5, 30),
            ("Morning Starbucks Pow-wow", 6, 0, 7, 30),
            ("Gym", 9, 0, 11, 0),
            ("Car Wash", 12, 0, 12, 30)
        ]
        let sunday: [Slot] = [          /* Sunday lookup entries */
            ("Wake", 4, 0, 4, 30),
            ("Morning Starbucks Pow-wow", 5, 0, 6, 30),
            ("Gym", 7, 0, 8, 30),
            ("Church", 9, 0, 12, 30)
        ]
        var nextID = 0          /* Next ID */

        for day in PlanningDate.days(in: week.startKey, calendar: calendar)
        {
            let weekday = calendar.component(.weekday, from: day)               /* Calendar weekday number     */
            let slots   =                                                       /* Available layout positions  */
                (weekday == 7 ? saturday : (weekday == 1 ? sunday : weekdays)) + [("Sleep", 21, 0, 21, 30)]
            let listID  =                                                       /* Owner-local List identifier */
                week.dayListIDs[PlanningDate.key(day, calendar: calendar)]!
            let index   = week.collection.lists.firstIndex                      /* Element position            */
            {
                $0.id == listID
            }!

            week.collection.lists[index].subtitleOverride = ""
            week.collection.lists[index].cards = slots.map
            {
                slot in
                defer
                {
                    nextID += 1
                }

                return KanbanCard(
                    id: nextID, word: slot.title, listTitle: week.collection.lists[index].title,
                    startDate: calendar.date(
                        bySettingHour: slot.startHour, minute: slot.startMinute, second: 0, of: day),
                    dueDate: calendar.date(bySettingHour: slot.stopHour, minute: slot.stopMinute, second: 0, of: day),
                    checklists: [],
                    labelIDs: [
                        slot.title == "Work"
                        ? "day-work"
                        : (slot.title == "Gym" || slot.title == "Wake" || slot.title == "Sleep"
                            ? "day-health"
                            : (slot.title == "Church"
                                ? "day-spirit" : (slot.title == "Car Wash" ? "day-home" :
                                    "day-personal"
                                )))
                    ],
                    descriptionOverride: slot.title == "Gym"
                    ? "Choose what fits today: gym, meditation, walking, or massage" : "",
                    subtitleOverride: "",
                    todayFocusTitle: slot.title == "Morning Starbucks Pow-wow" ? ExampleCardLocations.morningFocusTitle : nil,
                    appearance: routineAppearance(for: slot.title),
                    showsDueDateInList: true, startDateKind: .dateAndTime,
                    dueDateKind: .dateAndTime, location: ExampleCardLocations.location(for: slot.title),
                    locationOptions: slot.title == "Morning Starbucks Pow-wow"
                        ? ExampleCardLocations.morningLocationOptions : nil)
            }
        }

        var template =                                                                          /* Reusable planning template */
            try! PlanningRoutineTemplate.capture(name: "My Week", week: week, calendar: calendar)

        template.id = jmrID

        template.collection.lists = addingMorningDividers(to: template.collection.lists)
        template.collection = BuiltInCardLabels.collection(BuiltInCardSubtitles.collection(template.collection))
        return Self.withJmrInactiveStyle(BuiltInTemplateHeaders.applying(to: template)).demonstratingFocus()
    }()

    ///
    /// @fcn        PlanningRoutineLibrary.addingMorningDividers(to:)
    /// @brief      Insert an unnamed divider after the morning planning Card
    /// @details    Insert an unnamed divider after the morning planning Card in each bundled
    ///             routine day Uses fresh Card identities and skips days already containing a
    ///             divider at that position
    ///
    /// @param[in]  lists  Current ordered Lists, including retained archive records
    ///
    /// @return     ([KanbanList]) result produced from the current inputs and state
    ///
    static func addingMorningDividers(to lists: [KanbanList]) -> [KanbanList]
    {
        var lists = lists
        var nextID = KanbanList.reservedCardMaximum(lists) + 1
        for index in lists.indices
        {
            guard let morning = lists[index].cards.firstIndex(where: { $0.word ==
                "Morning Starbucks Pow-wow"
             }),
                  morning + 1 == lists[index].cards.count || !lists[index].cards[morning + 1].isSectionDivider
            else { continue }

            lists[index].cards.insert(
                KanbanCard(id: nextID, word: "---", listTitle: lists[index].title, isDivider: true, checklists: []),
                at: morning + 1)
            nextID += 1
        }
        return lists
    }


    ///
    /// @fcn        PlanningRoutineLibrary.routineAppearance(for:)
    /// @brief      Select the reusable image icon for a bundled activity
    /// @details    Uses `CustomItemIconLibrary.bundled.first`
    ///
    /// @param[in]  title  Routine Card title
    ///
    /// @return     (ItemAppearance?) appearance containing the matching image icon
    ///
    static func routineAppearance(for title: String) -> ItemAppearance?
    {
        let name = title == "Morning Starbucks Pow-wow" ? "Pow-wow" : title
        guard let icon = CustomItemIconLibrary.bundled.first(where: { $0.title == name }) else { return nil }
        var appearance = ItemAppearance()
        appearance.customIcon = icon
        return appearance
    }


    ///
    /// @fcn        PlanningRoutineLibrary.updateRoutineIconsAndSleep(_:)
    /// @brief      Add routine icons and a timed Sleep Card to retained Jmr days
    /// @details    Uses `KanbanList.reservedCardMaximum`, `template.collection.lists.indices` and
    ///             `calendar.date`
    ///
    /// @param[in]  template  Saved Jmr template to update
    ///
    /// @return     (PlanningRoutineTemplate) template with the routine additions
    ///
    static func updateRoutineIconsAndSleep(_ template: PlanningRoutineTemplate) -> PlanningRoutineTemplate
    {
        var template = template
        let calendar = template.calendar
        var nextID = KanbanList.reservedCardMaximum(template.collection.lists) + 1
        for index in template.collection.lists.indices
        {
            for cardIndex in template.collection.lists[index].cards.indices
            {
                let card = template.collection.lists[index].cards[cardIndex]
                if let icon = routineAppearance(for: card.word)?.customIcon,
                   card.appearance?.customIcon == nil
                {
                    var appearance = card.appearance ?? ItemAppearance()
                    appearance.customIcon = icon
                    appearance.icon = nil
                    template.collection.lists[index].cards[cardIndex].appearance = appearance
                }
            }
            guard !template.collection.lists[index].cards.contains(where: { $0.word == "Sleep" }),
                  let day = template.collection.lists[index].cards.compactMap(\.startDate).first
            else { continue }
            template.collection.lists[index].cards.append(KanbanCard(
                id: nextID, word: "Sleep", listTitle: template.collection.lists[index].title,
                startDate: calendar.date(bySettingHour: 21, minute: 0, second: 0, of: day),
                dueDate: calendar.date(bySettingHour: 21, minute: 30, second: 0, of: day),
                checklists: [], labelIDs: ["day-health"], descriptionOverride: "", subtitleOverride:
                    "",
                appearance: routineAppearance(for: "Sleep"),
                showsDueDateInList: true, startDateKind: .dateAndTime, dueDateKind: .dateAndTime))
            nextID += 1
        }
        return template
    }


    ///
    /// @fcn        PlanningRoutineLibrary.withJmrInactiveStyle(_:)
    /// @brief      Optional examples are added to the library without replacing an existing routine
    /// @details    Uses `result.collection.lists.indices`
    ///
    /// @param[in]  template  Template (PlanningRoutineTemplate)
    ///
    /// @return     (PlanningRoutineTemplate) with jmr inactive style
    ///
    static func withJmrInactiveStyle(_ template: PlanningRoutineTemplate) -> PlanningRoutineTemplate
    {
        var result = template
        for list in result.collection.lists.indices
        {
            for item in result.collection.lists[list].cards.indices
            {
                var card = result.collection.lists[list].cards[item]
                guard !card.isSectionDivider, !card.isEditingLocked,
                      card.appearance?.inactiveStyle == nil else { continue }
                var appearance = card.appearance ?? ItemAppearance()
                appearance.inactiveStyle = .compactPaperItalics
                card.appearance = appearance
                result.collection.lists[list].cards[item] = card
            }
        }
        return result
    }


    static let sectionExamples: [PlanningRoutineTemplate] =     /* Section examples */
    {
        var calendar = Calendar(identifier: .gregorian)         /* Date calculation calendar */

        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 2

        let day                                                          =      /* Day under consideration      */
            PlanningDate.date("2026-10-12", calendar: calendar)!
        let examples: [(String, UUID, [(String, ItemAccent, [String])])] =      /* Seeded demonstration content */
            [
            (
                                "A day in chapters", UUID(uuidString:
                                    "B28FA7CD-1928-44CA-99E0-CDA2EE840011"
                                )!,
                                [
                                    ("Morning", .orange, ["Ease into the day",
                                        "Choose what matters today"]),
                                    ("Midday", .blue, ["Make room for focused work",
                                        "Take a lunch break"]),
                                    ("Evening", .purple, ["Dinner and connection", "Close the loop"])
                                ]
            ),
            (
                                "A build session", UUID(uuidString:
                                    "B28FA7CD-1928-44CA-99E0-CDA2EE840012"
                                )!,
                                [
                                    ("Setup", .teal, ["Gather tools and materials",
                                        "Choose the outcome"]),
                                    ("Build", .blue, ["Make the first version", "Try it and adjust"]),
                                    ("Teardown", .orange, ["Put tools away", "Capture the next step"])
                                ]
            ),
            (
                                "A workout journey", UUID(uuidString:
                                    "B28FA7CD-1928-44CA-99E0-CDA2EE840013"
                                )!,
                                [
                                    ("Prepare", .orange, ["Pack water and headphones",
                                        "Travel to the gym"]),
                                    ("Workout", .green, ["Warm up", "Move in a way that fits today"]),
                                    ("Return home", .purple, ["Cool down and head home",
                                        "Refuel and rest"])
                                ]
            )
        ]

        return examples.map
        {
            name, id, sections in

            var week   =                                                        /* Dated Week under consideration */
                DatedPlanningWeek.make(for: day, calendar: calendar)
            let listID =                                                        /* Owner-local List identifier    */
                week.dayListIDs[PlanningDate.key(day, calendar: calendar)]!
            let index  = week.collection.lists.firstIndex                       /* Element position               */
            {
                $0.id == listID
            }!
            var cards: [KanbanCard] = []        /* Card records under consideration */

            for (heading, color, titles) in sections
            {
                cards.append(
                    KanbanCard(
                        id: cards.count, word: "--- " + heading,
                        listTitle: week.collection.lists[index].title, checklists: [],
                        appearance: ItemAppearance(accent: color)))
                for title in titles
                {
                    cards.append(
                        KanbanCard(
                            id: cards.count, word: title,
                            listTitle: week.collection.lists[index].title, checklists: []))
                }
            }

            week.collection.lists[index].cards = cards

            var template =      /* Reusable planning template */
                try! PlanningRoutineTemplate.capture(name: name, week: week, day: day, calendar: calendar)

            template.id = id

            template.collection = BuiltInCardLabels.collection(BuiltInCardSubtitles.collection(template.collection))
            return template.demonstratingFocus()
        }
    }()
    static let currentBundledRevision = 13
    static let alanID = UUID(uuidString: "B28FA7CD-1928-44CA-99E0-CDA2EE840024")!

    /// Example time blocks only. Individual appointments and records stay in the clinic system.
    static let alan: PlanningRoutineTemplate = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let anchor = PlanningDate.date("2026-10-12", calendar: calendar)!
        var week = DatedPlanningWeek.make(for: anchor, calendar: calendar)
        typealias Block = (startMinute: Int?, duration: Int, title: String, subtitle: String, label: String)
        let morning: [Block] = [
            (7 * 60, 30, "Morning movement", "Walk, stretch or enjoy a quiet start", "day-health"),
            (8 * 60, 15, "Gather the team", "Review the clinic schedule and choose one way to make visits easier", "day-work"),
            (8 * 60 + 30, 180, "Morning patient visits", "Leave a little space between appointments", "day-work"),
            (12 * 60, 60, "Lunch away from the desk", "Step outside and give the morning a little space", "day-health")
        ]
        let clinic: [Block] = morning + [
            (13 * 60, 210, "Afternoon patient visits", "Make time for questions about everyday routines", "day-work"),
            (17 * 60, 30, "Close the clinic day", "Finish notes and follow-ups in the clinic system", "day-work")
        ]
        let days: [Int: [Block]] = [
            2: clinic + [(nil, 0, "Choose a practice goal", "What would make a visit easier for someone new?", "day-work")],
            3: clinic + [(nil, 0, "Listen for a recurring question", "Turn a common question into a future workshop topic", "day-work")],
            4: [
                (8 * 60, 60, "Walk with a community partner", "Invite a local coach or therapist to exchange ideas", "day-work"),
                (10 * 60, 90, "Design a community workshop", "Choose a topic, a venue and one takeaway people can try", "day-work"),
                (12 * 60, 60, "Lunch with a mentor", "Bring one question about growing the practice", "day-personal"),
                (14 * 60, 90, "Test one new service idea", "Sketch a small pilot and decide what would make it worth continuing", "day-work"),
                (nil, 0, "Protect a quiet evening", "Leave room for family, reading or rest", "day-personal")
            ],
            5: clinic + [(nil, 0, "Coach a team member", "Ask what could make their work easier and agree on one change", "day-work")],
            6: morning + [
                (13 * 60, 45, "Review practice finances", "Compare expenses and revenue with the plan for the month", "day-work"),
                (14 * 60, 30, "Reflect with the team", "Celebrate a win and choose one change to try next week", "day-work"),
                (nil, 0, "Leave work at work", "Hand off anything urgent before the weekend", "day-personal")
            ],
            7: [(9 * 60, 60, "Get outdoors", "Take the scenic route or meet a friend for a walk", "day-health"),
                (nil, 0, "Make time for family", "Plan something together that feels easy", "day-personal")],
            1: [(nil, 0, "A little perspective", "How did the practice serve the life you want to lead?", "day-spirit"),
                (17 * 60, 20, "Plan the week ahead", "Protect time for care, a new idea and your own well-being", "day-personal")]
        ]
        var nextID = 0
        for date in PlanningDate.days(in: week.startKey, calendar: calendar) {
            let listID = week.dayListIDs[PlanningDate.key(date, calendar: calendar)]!
            let index = week.collection.lists.firstIndex { $0.id == listID }!
            let title = week.collection.lists[index].title
            let blocks = days[calendar.component(.weekday, from: date)]!
            week.collection.lists[index].subtitleOverride = ""
            week.collection.lists[index].cards = blocks.map { block in
                defer { nextID += 1 }
                let start = block.startMinute.flatMap {
                    calendar.date(bySettingHour: $0 / 60, minute: $0 % 60, second: 0, of: date)
                }
                let finish = start.flatMap { calendar.date(byAdding: .minute, value: block.duration, to: $0) }
                return KanbanCard(id: nextID, word: block.title, listTitle: title, startDate: start,
                    dueDate: finish, checklists: [], labelIDs: [block.label], descriptionOverride: "",
                    subtitleOverride: block.subtitle, showsDueDateInList: finish != nil,
                    startDateKind: .dateAndTime, dueDateKind: .dateAndTime)
            }
        }
        var template = try! PlanningRoutineTemplate.capture(name: "A Chiropractor’s Week", week: week, calendar: calendar)
        template.id = alanID
        return template.demonstratingFocus()
    }()

    /// Lightweight untimed routines offer different amounts and kinds of weekly structure.
    static let additionalWeekRoutines: [PlanningRoutineTemplate] =
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 2
        let anchor = PlanningDate.date("2026-10-12", calendar: calendar)!
        let definitions = [
            ("A gentle week", "B28FA7CD-1928-44CA-99E0-CDA2EE840021"),
            ("Work & recovery", "B28FA7CD-1928-44CA-99E0-CDA2EE840022"),
            ("Make room to create", "B28FA7CD-1928-44CA-99E0-CDA2EE840023")]
        return definitions.enumerated().map
        { offset, definition in
            var week = DatedPlanningWeek.make(for: anchor, calendar: calendar)
            var nextID = 0
            for date in PlanningDate.days(in: week.startKey, calendar: calendar)
            {
                let dayID = week.dayListIDs[PlanningDate.key(date, calendar: calendar)]!
                let index = week.collection.lists.firstIndex { $0.id == dayID }!
                let weekday = calendar.component(.weekday, from: date)
                let weekend = weekday == 1 || weekday == 7
                let titles: [String]
                switch offset
                {
                case 0:
                    titles = ["Choose one thing that matters", "Make room for a pause", "Notice what helped today"]
                case 1:
                    titles = weekend ? ["Make room for something enjoyable", "Prepare gently for the week"]
                        : ["Choose today's work priority", "Take a real break", "Close work and make room to rest"]
                default:
                    titles = ["Capture an idea", "Leave a next step"]
                        + ([3, 5, 7].contains(weekday) ? ["Make room for a creative session"] : [])
                }
                week.collection.lists[index].cards = titles.map
                { title in
                    defer { nextID += 1 }
                    return KanbanCard(id: nextID, word: title, listTitle: week.collection.lists[index].title,
                        checklists: [], createdAt: nil)
                }
            }
            var template = try! PlanningRoutineTemplate.capture(name: definition.0, week: week, calendar: calendar)
            template.id = UUID(uuidString: definition.1)!
            template.collection = BuiltInCardLabels.collection(BuiltInCardSubtitles.collection(template.collection))
            return BuiltInTemplateHeaders.applying(to: template.demonstratingFocus())
        }
    }()

    static let seeded: Self =           /* Built-in initial content */
    {
        var calendar = Calendar(identifier: .gregorian)         /* Date calculation calendar */

        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 2

        let anchor  =                                                                           /* Layout anchor position */
            PlanningDate.date("2026-10-12", calendar: calendar)!
        let example =                                                                           /* Seeded example content */
            DatedPlanningWeek.make(for: anchor, lists: SampleData.lists, calendar: calendar)
        var work    =                                                                           /* Work operation value   */
            try! PlanningRoutineTemplate.capture(name: "Work Week", week: example, calendar: calendar)

        work.id = UUID(uuidString: "B28FA7CD-1928-44CA-99E0-CDA2EE840001")!

        var vacation = try! PlanningRoutineTemplate.capture(                            /* Vacation operation value */
            name: "Vacation Day", week: example, day: anchor, calendar: calendar)

        vacation.id = UUID(uuidString: "B28FA7CD-1928-44CA-99E0-CDA2EE840002")!

        var list = KanbanList(          /* List under consideration */
            id: 0, title: "Vacation",
            cards: [
                KanbanCard(id: 0, word: "Enjoy a slower start", listTitle: "Vacation", checklists: []),
                KanbanCard(id: 1, word: "Explore something new", listTitle: "Vacation", checklists: []),
                KanbanCard(id: 2, word: "Make room to rest", listTitle: "Vacation", checklists: [])
            ])

        list.subtitleOverride = "Leave room for the unexpected"
        vacation.collection.lists = [list];
        vacation.weekdays = [2: 0]

        return Self(
            templates: ([work.demonstratingFocus(), vacation.demonstratingFocus(), jmr, alan] + sectionExamples + additionalWeekRoutines)
                .map
                {
                    var template = $0
                    template.collection = BuiltInCardLabels.collection(BuiltInCardSubtitles.collection(template.collection))
                    return BuiltInTemplateHeaders.applying(to: template)
                },
            defaultWeekID: nil, bundledRoutineRevision: currentBundledRevision)
    }()
}


///
/// Validates and persists the reusable routine library
///
/// @section    Purpose
///     Checks template identities and structure before loading or saving and retains checked
///     updates to the stored library
///
enum PlanningRoutineStore
{
    static let key = "Plenact.PlanningTemplates.v1"     /* Persistence lookup key */


    ///
    /// @fcn        PlanningRoutineStore.validate(_:)
    /// @brief      Validate the routine library before use or saving
    /// @details    Checks supported structure and template identities so malformed or inconsistent
    ///             routines are not silently accepted
    ///
    /// @param[in]  value  Value to normalize, encode, or save as described above
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Explicit failures include `CocoaError(.coderReadCorrupt)`. Errors from throwing
    ///             dependencies propagate unless handled within this operation
    ///
    static func validate(_ value: PlanningRoutineLibrary) throws
    {
        guard value.version == 1, (0 ... PlanningRoutineLibrary.currentBundledRevision).contains(value.bundledRoutineRevision ?? 0),
        Set(value.templates.map(\.id)).count == value.templates.count,
        value.defaultWeekID == nil
        || value.templates.contains(where:
            {
                $0.id == value.defaultWeekID && $0.kind == .week
            })
        else
        {
            throw CocoaError(.coderReadCorrupt)
        }

        if let revisions = value.revisions
        {
            guard Set(revisions.map(\.id)).count == revisions.count,
                  revisions.allSatisfy({ revision in
                      value.templates.contains { $0.id == revision.template.id }
                      && !revision.summary.isEmpty
                      && (revision.savedAt?.timeIntervalSinceReferenceDate.isFinite ?? true)
                  })
            else { throw CocoaError(.coderReadCorrupt) }
            for revision in revisions
            {
                try validate(PlanningRoutineLibrary(templates: [revision.template], defaultWeekID: nil,
                    bundledRoutineRevision: 9))
            }
        }

        for template in value.templates
        {
            let lists = template.collection.lists       /* Ordered List records */

            guard !template.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            TimeZone(identifier: template.timeZoneID) != nil, (1 ... 7).contains(template.firstWeekday),
            PlanningDate.date(template.anchorKey, calendar: template.calendar) != nil,
            Set(lists.map(\.id)).count == lists.count,
            Set(lists.flatMap(\.allCards).map(\.id)).count == lists.flatMap(\.allCards).count,
            !lists.isEmpty, !template.weekdays.isEmpty,
            template.kind != .day || (lists.count == 1 && template.weekdays.count == 1),
            lists.flatMap(\.cards).allSatisfy(
                {
                    $0.id >= 0 && !$0.word.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                }),
            template.weekdays.keys.allSatisfy(
                {
                    (1 ... 7).contains($0)
                })
            else
            {
                throw CocoaError(.coderReadCorrupt)
            }

            guard template.weekdays.values.allSatisfy(
                {
                    id in
                    lists.contains
                    {
                        $0.id == id
                    }
                }) else
            {
                throw CocoaError(.coderReadCorrupt)
            }
        }
    }


    ///
    /// @fcn        PlanningRoutineStore.load(from:)
    /// @brief      Load routines and migrate recognized bundled examples
    /// @details    Validates stored data and updates known unmodified bundled layouts in memory
    ///             while preserving user-customized names and content
    ///
    /// @param[in]  defaults  Preferences store used for this operation
    ///
    /// @return     (PlanningRoutineLibrary) validated routine library with supported
    ///             bundled-example migrations applied in memory
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    static func load(from defaults: UserDefaults = .standard) throws -> PlanningRoutineLibrary
    {
        guard let data = try WorkspacePayload.read(key, in: defaults) else
        {
            return .seeded
        }

        var result =                                                            /* Decoded record value */
            try JSONDecoder().decode(PlanningRoutineLibrary.self, from: data)

        try validate(result)
        // Keep the built-in identity and all personalized content while upgrading its old label.
        for index in result.templates.indices
            where result.templates[index].id == PlanningRoutineLibrary.jmrID && result.templates[index].name == "Jmr"
        {
            result.templates[index].name = "My Week"
            if result.templates[index].collection.title == "Jmr"
            { result.templates[index].collection.title = "My Week" }
        }
        if (result.bundledRoutineRevision ?? 0) == 0
        {
            // Upgrade in memory only. Explicit template saves persist the marker; scheduled weeks are untouched
            if !result.templates.contains(where:
                {
                    $0.id == PlanningRoutineLibrary.jmrID
                })
            {
                result.templates.append(PlanningRoutineLibrary.jmr)
            }

            result.defaultWeekID = PlanningRoutineLibrary.jmrID
            result.bundledRoutineRevision = 1

            try validate(result)
        }

        if (result.bundledRoutineRevision ?? 0) < 2
        {
            // Add tags only to untagged known bundled examples, never to scheduled weeks or user routines
            if let index = result.templates.firstIndex(where:
                {
                    $0.id == PlanningRoutineLibrary.jmrID
                })
            {
                let seeds = Dictionary(         /* Initial demonstration records */
                    grouping: PlanningRoutineLibrary.jmr.collection.lists.flatMap(\.cards), by: \.word)

                for listIndex in result.templates[index].collection.lists.indices
                {
                    for cardIndex in result.templates[index].collection.lists[listIndex].cards.indices
                    {
                        let card =                                                                      /* Card under consideration */
                            result.templates[index].collection.lists[listIndex].cards[cardIndex]

                        if card.labelIDs.isEmpty, let tags = seeds[card.word]?.first?.labelIDs
                        {
                            result.templates[index].collection.lists[listIndex].cards[cardIndex].labelIDs = tags
                        }
                    }
                }
            }

            result.bundledRoutineRevision = 2
        }

        if (result.bundledRoutineRevision ?? 0) < 3
        {
            for example in PlanningRoutineLibrary.sectionExamples
            where !result.templates.contains(where:
                {
                    $0.id == example.id
                })
            {
                result.templates.append(example)
            }

            result.bundledRoutineRevision = 3
        }

        if (result.bundledRoutineRevision ?? 0) < 4
        {
            // Add presentation markers only to recognizable bundled layouts; never rewrite scheduled days
            let seeds = PlanningRoutineLibrary.seeded.templates         /* Initial demonstration records */

            for index in result.templates.indices where result.templates[index].exampleFocus == nil
            {
                let template = result.templates[index]          /* Reusable planning template */

                if let seed = seeds.first(where:
                    {
                        $0.id == template.id && $0.name == template.name
                    }),
                seed.collection.lists.map(
                    {
                        $0.cards.map(\.word)
                    })
                == template.collection.lists.map(
                    {
                        $0.cards.map(\.word)
                    })
                {
                    result.templates[index] = template.demonstratingFocus()
                }
            }

            result.bundledRoutineRevision = 4
        }

        if (result.bundledRoutineRevision ?? 0) < 5
        {
            for index in result.templates.indices
            where result.templates[index].id == PlanningRoutineLibrary.jmrID && result.templates[index].collection.isActive
            {
                result.templates[index].collection.lists = ExampleCardLocations.updating(
                    result.templates[index].collection.lists)
            }

            result.bundledRoutineRevision = 5
        }

        if (result.bundledRoutineRevision ?? 0) < 6
        {
            for index in result.templates.indices
            where result.templates[index].id == PlanningRoutineLibrary.jmrID && result.templates[index].collection.isActive
            {
                result.templates[index].collection.lists = PlanningRoutineLibrary.addingMorningDividers(
                    to: result.templates[index].collection.lists)
            }
            result.bundledRoutineRevision = 6
        }

        if (result.bundledRoutineRevision ?? 0) < 7
        {
            for index in result.templates.indices
            where result.templates[index].id == PlanningRoutineLibrary.jmrID && result.templates[index].collection.isActive
            {
                result.templates[index] = PlanningRoutineLibrary.updateRoutineIconsAndSleep(result.templates[index])
            }
            result.bundledRoutineRevision = 7
        }

        if (result.bundledRoutineRevision ?? 0) < 8
        {
            // Seed-only repair in memory; custom copy and scheduled workspace Cards stay intact
            let seeds = PlanningRoutineLibrary.seeded.templates
            for index in result.templates.indices
            {
                guard let seed = seeds.first(where:
                    { $0.id == result.templates[index].id && $0.name == result.templates[index].name })
                else { continue }
                let subtitles = Dictionary(grouping: seed.collection.lists.flatMap(\.cards), by: \.word)
                for listIndex in result.templates[index].collection.lists.indices
                {
                    for cardIndex in result.templates[index].collection.lists[listIndex].cards.indices
                    {
                        let card = result.templates[index].collection.lists[listIndex].cards[cardIndex]
                        guard !card.isSectionDivider,
                              (card.subtitleOverride ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                                .isEmpty,
                              let subtitle = subtitles[card.word]?.first?.subtitleOverride
                        else { continue }
                        result.templates[index].collection.lists[listIndex]
                            .cards[cardIndex].subtitleOverride = subtitle
                    }
                }
            }
            result.bundledRoutineRevision = 8
        }

        if (result.bundledRoutineRevision ?? 0) < 9
        {
            let seeds = PlanningRoutineLibrary.seeded.templates
            for index in result.templates.indices
            {
                guard seeds.contains(where:
                    { $0.id == result.templates[index].id && $0.name == result.templates[index].name })
                else { continue }
                for list in result.templates[index].collection.lists.indices
                {
                    for item in result.templates[index].collection.lists[list].cards.indices
                    {
                        var card = result.templates[index].collection.lists[list].cards[item]
                        guard card.word == "Morning Starbucks Pow-wow", !card.isEditingLocked,
                              card.locationOptions == nil,
                              card.location == nil || card.location == ExampleCardLocations.starbucks
                        else { continue }
                        card.location = card.location ?? ExampleCardLocations.starbucks
                        card.locationOptions = ExampleCardLocations.morningLocationOptions
                        result.templates[index].collection.lists[list].cards[item] = card
                    }
                }
            }
            result.bundledRoutineRevision = 9
        }

        if (result.bundledRoutineRevision ?? 0) < 10
        {
            // Add headers only to recognized starter activities, never scheduled workspace items
            for index in result.templates.indices
            {
                guard result.templates[index].collection.isActive,
                      let seed = PlanningRoutineLibrary.seeded.templates.first(where: {
                          $0.id == result.templates[index].id && $0.name == result.templates[index].name
                      }) else { continue }
                let cards = seed.collection.lists.flatMap(\.cards)
                for list in result.templates[index].collection.lists.indices
                {
                    for item in result.templates[index].collection.lists[list].cards.indices
                    {
                        var card = result.templates[index].collection.lists[list].cards[item]
                        guard !card.isSectionDivider, card.presentation != .note, !card.isEditingLocked,
                              card.appearance?.headerPhoto == nil,
                              let original = cards.first(where: { $0.word == card.word }),
                              let photo = original.headerAttachment else { continue }
                        card.attachments = (card.attachments ?? []) + [photo]
                        try card.setHeaderPhoto(CardHeaderPhoto(attachmentID: photo.id))
                        result.templates[index].collection.lists[list].cards[item] = card
                    }
                }
            }
            result.bundledRoutineRevision = 10
        }

        if (result.bundledRoutineRevision ?? 0) < 11
        {
            for index in result.templates.indices where result.templates[index].id == PlanningRoutineLibrary.jmrID
                && result.templates[index].name == "My Week" && result.templates[index].collection.isActive
            {
                result.templates[index] = PlanningRoutineLibrary.withJmrInactiveStyle(result.templates[index])
            }
            result.bundledRoutineRevision = 11
        }

        if (result.bundledRoutineRevision ?? 0) < 12
        {
            for routine in PlanningRoutineLibrary.additionalWeekRoutines
                where !result.templates.contains(where: { $0.id == routine.id })
            { result.templates.append(routine) }
            result.bundledRoutineRevision = 12
        }
        if (result.bundledRoutineRevision ?? 0) < 13 {
            if !result.templates.contains(where: { $0.id == PlanningRoutineLibrary.alanID }),
               let routine = PlanningRoutineLibrary.seeded.templates.first(where: { $0.id == PlanningRoutineLibrary.alanID }) {
                let position = result.templates.firstIndex { $0.id == PlanningRoutineLibrary.jmrID }
                    .map { $0 + 1 } ?? result.templates.endIndex
                result.templates.insert(routine, at: position)
            }
            result.bundledRoutineRevision = 13
        }
        return result
    }


    ///
    /// @fcn        PlanningRoutineStore.save(_:baseline:to:restoring:)
    /// @brief      Save the routine library using an expected baseline
    /// @details    Rejects conflicting retained changes or invalid content before encoding the
    ///             replacement library
    ///
    /// @param[in]  value     Value to normalize, encode, or save as described above
    /// @param[in]  baseline  Expected retained value used to detect a conflicting edit
    /// @param[in]  defaults  Preferences store used for this operation
    /// @param[in]  revision  Revision (PlanningTemplateRevision?)
    ///
    /// @return     (PlanningRoutineLibrary) save
    ///
    /// @throws     Explicit failures include `CocoaError(.fileWriteFileExists)`,
    ///             `CocoaError(.fileWriteUnknown)`. Errors from throwing dependencies propagate
    ///             unless handled within this operation
    ///
    @discardableResult
    static func save(
        _ value:     PlanningRoutineLibrary,
        baseline:    PlanningRoutineLibrary,
        to defaults: UserDefaults = .standard,
        restoring revision: PlanningTemplateRevision? = nil
    ) throws -> PlanningRoutineLibrary
    {
        guard try load(from: defaults) == baseline else
        {
            throw CocoaError(.fileWriteFileExists)
        }

        if let revision
        {
            guard baseline.revisions?.contains(revision) == true,
                  value.templates.contains(revision.template)
            else { throw CocoaError(.validationMissingMandatoryProperty) }
        }
        let recorded = value.recordingChanges(from: baseline, at: .now, restoring: revision)
        try validate(recorded)

        let data     = try JSONEncoder().encode(recorded)          /* Encoded record bytes          */
        try WorkspacePayload.write(data, key: key, in: defaults)
        return recorded
    }


    ///
    /// @fcn        PlanningRoutineStore.retainedTemplates(from:)
    /// @brief      Collect the stored routine templates and their revisions
    /// @details    Loads the library and appends the template snapshots from its revision history
    ///
    /// @param[in]  defaults  Preference store to read or update
    ///
    /// @return     ([PlanningRoutineTemplate]) retained templates
    ///
    /// @throws     Propagates errors from the throwing calls in retainedTemplates
    ///
    private static func retainedTemplates(from defaults: UserDefaults) throws -> [PlanningRoutineTemplate]
    {
        let library = try load(from: defaults)
        return library.templates + (library.revisions ?? []).map(\.template)
    }


    ///
    /// @fcn        PlanningRoutineStore.retainedFiles(from:)
    /// @brief      Collect files referenced by retained routine templates
    /// @details    Loads the library through its checked path and returns its attachment file
    ///             references for retention decisions
    ///
    /// @param[in]  defaults  Preferences store used for this operation
    ///
    /// @return     (Set<String>) file names referenced by stored reusable templates
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    static func retainedFiles(from defaults: UserDefaults = .standard) throws -> Set<String>
    {
        Set(
            try retainedTemplates(from: defaults).flatMap
            {
                $0.collection.lists
            } .flatMap(\.allCards)
            .flatMap
            {
                $0.attachments ?? []
            } .flatMap(\.storedFileNames))
    }


    ///
    /// @fcn        PlanningRoutineStore.newWeekImportantIDs(for:calendar:defaults:)
    /// @brief      Compute default-template importance for a fresh week
    /// @details    Uses the same template application identity allocation as newWeek so returned
    ///             IDs refer to the generated week's cards
    ///
    /// @param[in]  date      Represented date for the operation
    /// @param[in]  calendar  Calendar supplying local-day, time-zone, and week-boundary rules
    /// @param[in]  defaults  Preferences store used for this operation
    ///
    /// @return     (Set<Int>) important-card IDs corresponding to the configured newly generated
    ///             week
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    static func newWeekImportantIDs(for date: Date, calendar: Calendar, defaults: UserDefaults = .standard) throws
    -> Set<Int>
    {
        let library = try load(from: defaults)          /* Retained library contents */

        guard let template = library.templates.first(where:
            {
                $0.id == library.defaultWeekID
            }) else
        {
            return []
        }

        return PlanningTemplateApplication.exampleImportantIDs(
            template, in: DatedPlanningWeek.make(for: date, calendar: calendar))
    }


    ///
    /// @fcn        PlanningRoutineStore.newWeek(for:calendar:defaults:)
    /// @brief      Construct a new week using the configured default routine
    /// @details    Applies the selected default template when available and otherwise builds the
    ///             normal empty dated week
    ///
    /// @param[in]  date      Represented date for the operation
    /// @param[in]  calendar  Calendar supplying local-day, time-zone, and week-boundary rules
    /// @param[in]  defaults  Preferences store used for this operation
    ///
    /// @return     (DatedPlanningWeek) new dated week produced by the default routine or the
    ///             standard empty-week fallback
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    static func newWeek(for date: Date, calendar: Calendar, defaults: UserDefaults = .standard) throws
    -> DatedPlanningWeek
    {
        let library = try load(from: defaults)                          /* Retained library contents */
        let blank   =                                                   /* Empty initial value       */
            DatedPlanningWeek.make(for: date, calendar: calendar)

        guard let template = library.templates.first(where:
            {
                $0.id == library.defaultWeekID
            }) else
        {
            return blank
        }

        let source = DevelopmentSavedPlaces.applyingLocations(to: template,
            profile: LocalProfileStore.load(from: defaults))
        return try PlanningTemplateApplication.apply(source, to: blank, date: date, calendar: calendar,
            mode: .add, revisionID: library.history(for: template.id).first?.id)
    }
}


///
/// Builds a proposed calendar Week from a routine
///
/// @section    Purpose
///     Remaps identities and links, shifts relative dates, and maps example focus markers before
///     callers publish a checked result
///
enum PlanningTemplateApplication
{
    ///
    /// Selects additive or replacement template application
    ///
    /// @section    Purpose
    ///     Controls how generated content joins the destination while leaving confirmation and
    ///     persistence with the caller
    ///
    enum Mode: String, CaseIterable
    {
        case add = "Add to existing", replace = "Replace"
    }


    ///
    /// @fcn        PlanningTemplateApplication.exampleImportantIDs(_:in:)
    /// @brief      Map example importance markers into destination-safe card IDs
    /// @details    Predicts the same allocation used by apply, considering active and archived
    ///             destination cards so marker identity stays consistent
    ///
    /// @param[in]  template  Authored routine or capture template to preview, apply, or edit
    /// @param[in]  original  Original dated planning week retained for comparison or transformation
    ///
    /// @return     (Set<Int>) example importance IDs mapped to the allocation used by apply
    ///
    static func exampleImportantIDs(_ template: PlanningRoutineTemplate, in original: DatedPlanningWeek) -> Set<Int>
    {
        let start =                                                                     /* Range start */
            KanbanList.reservedCardMaximum(original.collection.lists) + 1

        return Set(
            template.collection.lists.flatMap(\.cards).enumerated().compactMap
            {
                index, card in
                template.exampleFocus?.important.contains(card.id) == true ? start + index : nil
            })
    }


    ///
    /// @fcn        PlanningTemplateApplication.apply(_:to:date:calendar:mode:revisionID:now:)
    /// @brief      Apply a day or week template to a dated planning week
    /// @details    Validates the routine, allocates fresh identities, shifts applicable dates,
    ///             resets instance state, and maps bookmarks and explicit example Focus metadata
    ///             into the result
    ///
    /// @param[in]  template    Authored routine or capture template to preview, apply, or edit
    /// @param[in]  original    Original dated planning week retained for comparison or
    ///                         transformation
    /// @param[in]  date        Represented date for the operation
    /// @param[in]  calendar    Calendar supplying local-day, time-zone, and week-boundary rules
    /// @param[in]  mode        Mode supplied to this operation
    /// @param[in]  revisionID  Revision ID (UUID?)
    /// @param[in]  now         Reference time used instead of an implicit clock read
    ///
    /// @return     (DatedPlanningWeek) dated week containing the applied fresh routine instances
    ///
    /// @throws     Explicit failures include `CocoaError(.validationMissingMandatoryProperty)`.
    ///             Errors from throwing dependencies propagate unless handled within this operation
    ///
    static func apply(
        _ template:  PlanningRoutineTemplate,
        to original: DatedPlanningWeek,
        date:        Date,
        calendar:    Calendar,
        mode:        Mode,
        revisionID: UUID? = nil,
        now:         Date = .now
    ) throws -> DatedPlanningWeek
    {
        #if DEBUG
        PerformanceStack.sample("routine")
        #endif
        try PlanningRoutineStore.validate(PlanningRoutineLibrary(templates: [template], defaultWeekID: nil))
        guard PlanningDate.weekKey(date, calendar: calendar) == original.startKey else
        {
            throw CocoaError(.validationMissingMandatoryProperty)
        }

        var result              = original                                              /* Accumulated output value         */
        let targetDays          =                                                       /* Target days                      */
            PlanningDate.days(in: original.startKey, calendar: calendar)
        let anchor              =                                                       /* Layout anchor position           */
            PlanningDate.date(template.anchorKey, calendar: template.calendar)!
        let sourceStart         = template.calendar.startOfDay(for: anchor)             /* Source start                     */
        var nextCard            =                                                       /* Next card                        */
            KanbanList.reservedCardMaximum(original.collection.lists) + 1
        let cards               =                                                       /* Card records under consideration */
            template.collection.lists.flatMap(\.cards)
        var mapping: [Int: Int] = [:]                                                   /* Source-to-target identity map    */

        for card in cards
        {
            mapping[card.id] = nextCard;
            nextCard += 1
        }


        ///
        /// @fcn        PlanningTemplateApplication.apply.shifted(_:kind:)
        /// @brief      Shift a template schedule endpoint into its destination
        /// @details    Uses the enclosing application day offset and preserves the precision rules
        ///             for time-only and date-bearing values
        ///
        /// @param[in]  value  Optional schedule value; nil explicitly clears the endpoint
        /// @param[in]  kind   Date, review, or collection kind selecting this operation's behavior
        ///
        /// @return     (Date?) shifted date-bearing endpoint or unchanged time-only value,
        ///             preserving nil
        ///
        func shifted(_ value: Date?, kind: CardDateKind) -> Date?
        {
            guard let value else
            {
                return nil
            }

            if kind == .time
            {
                return value
            }

            let offset =                        /* Current position offset */
            template.calendar.dateComponents(
                [.day], from: sourceStart, to: template.calendar.startOfDay(for: value)
            ).day ?? 0
            let target: Date    /* Target under consideration */

            if template.kind == .day
            {
                target = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: date))!
            }
            else
            {
                let weekday     =                                       /* Calendar weekday number */
                    template.calendar.component(.weekday, from: value)
                let sameWeekday = targetDays.first                      /* Same weekday            */
                {
                    calendar.component(.weekday, from: $0) == weekday
                }!

                target = calendar.date(byAdding: .day, value: Int(floor(Double(offset) / 7)) * 7, to: sameWeekday)!
            }

            if kind == .date
            {
                return calendar.startOfDay(for: target)
            }

            let components =                                                                    /* Parsed value components */
                template.calendar.dateComponents([.hour, .minute, .second], from: value)

            return calendar.date(
                bySettingHour: components.hour ?? 0, minute: components.minute ?? 0, second: components.second ?? 0,
                of: target)
        }


        ///
        /// @fcn        PlanningTemplateApplication.apply.freshChecklist(_:)
        /// @brief      Create a fresh checklist instance for template application
        /// @details    Rebuilds nested checklist content with the enclosing identity mapping and
        ///             resets per-instance completion state
        ///
        /// @param[in]  source  Original content or location supplying the operation
        ///
        /// @return     (KanbanChecklist) fresh checklist instance with reset completion and
        ///             remapped content
        ///
        func freshChecklist(_ source: KanbanChecklist) -> KanbanChecklist
        {
            let items = source.items.map        /* Items being processed */
            {
                item -> KanbanChecklistItem in

                var content = item.content      /* Content being processed */

                switch content
                {
                case .linkedCard(let id):

                    let local =         /* Local workspace representation */
                        item.linkedCollectionID == nil || item.linkedCollectionID == template.collection.id

                    content = local ? (mapping[id].map
                        {
                            .linkedCard(cardID: $0)
                        }
                        ?? .standard) : .standard

                case .actionDetail(let detail):

                    content = .actionDetail(
                        KanbanChecklistActionDetail(
                            description: detail.description, checklists: detail.checklists.map(freshChecklist)))

                default:
                    break
                }

                return KanbanChecklistItem(title: item.title, content: content)
            }

            return KanbanChecklist(title: source.title, subtitle: source.subtitle, style: source.style, showsCompletedCount: source.showsCompletedCount, items: items, completedItemIndices: [])
        }


        ///
        /// @fcn        PlanningTemplateApplication.apply.fresh(_:title:)
        /// @brief      Create one fresh card or note from a template entry
        /// @details    Uses a new card identity and destination list title, resets instance state,
        ///             and applies remapped schedule and content metadata
        ///
        /// @param[in]  card   Card or note being inspected or changed
        /// @param[in]  title  Display title or proposed title text
        ///
        /// @return     (KanbanCard) new card instance with destination identity, list title, and
        ///             template content
        ///
        func fresh(_ card: KanbanCard, title: String) -> KanbanCard
        {
            var cover: UUID?                            /* Selected Card cover      */
            var copiedAppearance = card.appearance
            let attachments = card.attachments?.map     /* Owned attachment records */
            {
                source -> KanbanAttachment in

                var copy = KanbanAttachment(                                                    /* Independent working copy */
                    fileName: source.fileName, url: source.url, mediaKind: source.mediaKind,
                    addedAt: now, exampleImage: source.exampleImage, caption: source.caption)

                copy.drawingFileName = source.drawingFileName

                if source.id == card.appearance?.headerPhoto?.attachmentID
                {
                    copiedAppearance?.headerPhoto?.attachmentID = copy.id
                }
                if source.id == card.coverAttachmentID
                {
                    cover = copy.id
                }

                return copy
            }

            var created = KanbanCard(                                                                   /* Newly created value */
                id: mapping[card.id]!, word: card.word, listTitle: title, isDivider: card.isDivider,
                startDate: shifted(card.startDate, kind: card.startDateKind),
                dueDate: shifted(card.dueDate, kind: card.dueDateKind),
                checklists: card.checklists.map(freshChecklist), members: card.members, labelIDs: card.labelIDs,
                attachments: attachments, coverAttachmentID: cover,
                descriptionOverride: DescriptionLink.remap(card.descriptionOverride, from: template.collection.id,
                                                          to: original.collection.id, ids: mapping),
                subtitleOverride: card.subtitle, todayFocusTitle: card.todayFocusTitle,
                presentation: card.presentation, createdAt: now,
                appearance: copiedAppearance,
                listDisplayFormat: card.listDisplayFormat, sectionLayout: card.sectionLayout,
                showsDueDateInList: card.showsDueDateInList,
                startDateKind: card.startDateKind, dueDateKind: card.dueDateKind,
                showsReactionsInPreviews: card.showsReactionsInPreviews, location: card.location,
                locationOptions: card.locationOptions)

            created.metadata = card.metadata?.copied

            ///
            /// @fcn        PlanningTemplateApplication.apply.fresh.instantiated(_:)
            /// @brief      Resolve instantiated for fresh
            /// @details    Uses `PlanningDate.date`
            ///
            /// @param[in]  original  Original (PlenactSchedule.Intent)
            ///
            /// @return     (PlenactSchedule.Intent) instantiated
            ///
            func instantiated(_ original: PlenactSchedule.Intent) -> PlenactSchedule.Intent {
                var result = original.templateCopy
                if let timing = original.when, let key = timing.anchor,
                   let day = PlanningDate.date(key, calendar: template.calendar),
                   let target = shifted(day, kind: .date) {
                    result.when = .resolve(timing.expression, on: target, calendar: calendar)
                }
                return result
            }


            created.startSchedule.intent = instantiated(card.startSchedule.intent)
            created.finishSchedule.intent = instantiated(card.finishSchedule.intent)
            NewCardAppearanceDefaults.apply(to: &created, origin: .template(template.name))
            return created
        }


        if template.kind == .week && mode == .replace
        {
            for index in result.collection.lists.indices
            where result.dayListIDs.values.contains(result.collection.lists[index].id)
            && !result.collection.lists[index].isArchived
            {
                result.collection.savedCardIDs.subtract(result.collection.lists[index].cards.map(\.id))

                result.collection.lists[index].cards = []
            }
        }

        for source in template.collection.lists
        {
            let weekday = template.weekdays.first       /* Calendar weekday number */
            {
                $0.value == source.id
            }?.key
            let destinationDate =                               /* Destination date */
            template.kind == .day ? date : targetDays.first
            {
                calendar.component(.weekday, from: $0) == weekday
            }

            let index: Int      /* Element position */

            if let destinationDate
            {
                let key =                                                       /* Local calendar-day key */
                    PlanningDate.key(destinationDate, calendar: calendar)

                guard let id = result.dayListIDs[key],
                let found = result.collection.lists.firstIndex(where:
                    {
                        $0.id == id && !$0.isArchived
                    })
                else
                {
                    throw CocoaError(.validationMissingMandatoryProperty)
                }

                index = found
            }
            else
            {
                let id =                                                /* Record or view identity */
                    (result.collection.lists.map(\.id).max() ?? -1) + 1

                result.collection.lists.append(
                    KanbanList(id: id, title: source.title, cards: [], newItemPresentation: source.newItemPresentation))

                index = result.collection.lists.count - 1
            }

            if mode == .replace && template.kind == .day
            {
                result.collection.savedCardIDs.subtract(result.collection.lists[index].cards.map(\.id))

                result.collection.lists[index].cards = []
            }

            if result.collection.lists[index].cards.isEmpty
            {
                result.collection.lists[index].appearance = source.appearance
                result.collection.lists[index].subtitleOverride = source.subtitleOverride
                result.collection.lists[index].newItemPresentation = source.newItemPresentation
            }

            let created = source.cards.map      /* Newly created value */
            {
                card -> KanbanCard in

                var item =                                                      /* Item under consideration */
                    fresh(card, title: result.collection.lists[index].title)

                if template.exampleFocus?.allDay.contains(card.id) == true,
                !item.startSchedule.isSet, !item.finishSchedule.isSet, let destinationDate
                {
                    item.dueDate = calendar.startOfDay(for: destinationDate)
                    item.dueDateKind = .date
                    item.showsDueDateInList = true
                }

                if template.kind == .week, !item.isSectionDivider, let destinationDate {
                    item.routineOrigin = RoutineOrigin(templateID: template.id, activityID: card.id,
                        revisionID: revisionID, routineName: template.name, activityName: card.word,
                        day: PlanningDate.key(destinationDate, calendar: calendar),
                        start: item.startSchedule, finish: item.finishSchedule)
                }
                item.isInactive = item.templateScheduleHasElapsed(at: now, calendar: calendar, on: destinationDate)
                if template.collection.savedCardIDs.contains(card.id)
                || template.exampleFocus?.bookmarked.contains(card.id) == true
                {
                    result.collection.savedCardIDs.insert(item.id)
                }

                return item
            }

            result.collection.lists[index].cards += created
        }

        if !original.hasContent
        {
            result.collection.boardAppearance = template.collection.boardAppearance
        }

        result.explicitlySaved = true

        return result
    }
}


///
/// Offline header artwork for bundled routines; never applied to user-created templates by title
///
/// @section    Purpose
///     Select the built-in header artwork associated with a template
///
enum BuiltInTemplateHeaders
{
    ///
    /// @fcn        BuiltInTemplateHeaders.image(for:)
    /// @brief      Resolve image for BuiltInTemplateHeaders
    /// @details    Uses `title.lowercased` and `title.contains`
    ///
    /// @param[in]  title  Text to display as the title
    ///
    /// @return     (ExampleCoverImage) image
    ///
    static func image(for title: String) -> ExampleCoverImage
    {
        let title = title.lowercased()
        if title.contains("pow-wow") || title.contains("coffee") { return .coffeeBreak }
        if title.contains("sleep") { return .sleepHabit }
        if title.contains("wake") || title.contains("morning") || title.contains("slower start")
            || title.contains("ease into") { return .sunrise }
        if title.contains("car wash") { return .roadTrip }
        if title.contains("church") { return .quietMorning }
        if title.contains("water") || title.contains("refuel") { return .hydrationHabit }
        if title.contains("gym") || title.contains("warm up") || title.contains("move in") { return .strengthSession }
        if title.contains("cool down") || title.contains("movement") { return .morningStretch }
        if title.contains("walk") || title.contains("outdoor") || title.contains("explore") { return .forestPath }
        if title.contains("laundry") || title.contains("linens") { return .laundryDay }
        if title.contains("dinner") || title.contains("meals") || title.contains("lunch") { return .familyDinner }
        if title.contains("grocer") { return .groceryBag }
        if title.contains("tools") || title.contains("first version") || title.contains("adjust") { return .householdTools }
        if title.contains("connect") || title.contains("call") || title.contains("messages") { return .friendshipCall }
        if title.contains("rest") || title.contains("recharge") { return .sleepHabit }
        if title.contains("review") || title.contains("reflect") || title.contains("close the loop") { return .reflectionJournal }
        if title.contains("idea") || title.contains("capture") || title.contains("creativ") { return .writingNotes }
        if title.contains("home") || title.contains("reset") || title.contains("tidy") { return .tidyHome }
        if title.contains("work") || title.contains("focus") || title.contains("task") { return .workspace }
        return .calendarPlan
    }


    ///
    /// @fcn        BuiltInTemplateHeaders.applying(to:)
    /// @brief      Resolve applying for BuiltInTemplateHeaders
    /// @details    Uses `result.collection.lists.indices`, `card.attachments?.first` and
    ///             `card.setHeaderPhoto`
    ///
    /// @param[in]  template  Template (PlanningRoutineTemplate)
    ///
    /// @return     (PlanningRoutineTemplate) applying
    ///
    static func applying(to template: PlanningRoutineTemplate) -> PlanningRoutineTemplate
    {
        var result = template
        for list in result.collection.lists.indices
        {
            for index in result.collection.lists[list].cards.indices
            {
                var card = result.collection.lists[list].cards[index]
                guard !card.isSectionDivider, card.presentation != .note,
                      card.appearance?.headerPhoto == nil else { continue }
                let artwork = image(for: card.word)
                let photo = card.attachments?.first(where: { $0.kind == .photo && $0.exampleImage == artwork })
                    ?? KanbanAttachment(mediaKind: .photo, exampleImage: artwork)
                if !(card.attachments ?? []).contains(where: { $0.id == photo.id })
                {
                    card.attachments = (card.attachments ?? []) + [photo]
                }
                try? card.setHeaderPhoto(CardHeaderPhoto(attachmentID: photo.id))
                result.collection.lists[list].cards[index] = card
            }
        }
        return result
    }
}

extension PlanningRoutineTemplate {
    ///
    /// @fcn        PlanningRoutineTemplate.exampleSubtitle
    /// @brief      Resolve example subtitle for PlanningRoutineTemplate
    /// @details    Selects the explanatory copy by the template's stable identifier
    ///
    /// @return     (String?) example subtitle when available
    ///
    var exampleSubtitle: String? {
        switch id {
        case PlanningRoutineLibrary.jmrID: "Justin's optional example routine"
        case PlanningRoutineLibrary.alanID: "Alan’s routine for patient care, practice growth and personal renewal"
        default: nil
        }
    }
}
