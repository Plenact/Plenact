// -------------------------------------------------------------------------------------------------
// @file       StarterContent.swift
// @brief      Deterministic Week starters and built-in List guidance
// @details    Provides authored examples and conservative legacy welcome-card recognition without
//             adding persisted guides during ordinary List visits
//
// -------------------------------------------------------------------------------------------------
import Foundation


// -------------------------------------- MARK: - Sample Data ----------------------------------- //


///
/// Provides deterministic sample content used by the board and previews
///
/// @section    Purpose
///     Construct seven weekday lists with realistic planning cards and representative divider rows
///     without requiring persistence
///
enum SampleData
{
    /// Titles assigned to the seven horizontally navigable Board lists
    static let listTitles = [                                                                   /* Weekday list ordering for the starter Board */
            "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"
    ]

    /// Planning-oriented card titles aligned with each weekday list
    static let cardTitlesByDay: [[String]] = [          /* Synthetic activity titles grouped by weekday */
        [
                    "Review the week ahead",
                    "Set three priorities",
                    "Prepare for focused work",
                    "Laundry session",
                    "Take a movement break",
                    "Evening reset"
        ],
        [
                    "Review today's schedule",
                    "Focus session",
                    "Reply to important messages",
                    "Plan groceries",
                    "Capture a new idea",
                    "Prepare for tomorrow"
        ],
        [
                    "Midweek check-in",
                    "Project work session",
                    "Review daily finances",
                    "Reset the home space",
                    "Take a walk",
                    "Review recent notes"
        ],
        [
                    "Choose today's focus",
                    "Deep work block",
                    "Make an important call",
                    "Complete errands",
                    "Make time for creativity",
                    "Evening review"
        ],
        [
                    "Close weekly priorities",
                    "Finish the current task",
                    "Tidy the workspace",
                    "Complete personal admin",
                    "Plan the weekend",
                    "Weekly reflection"
        ],
        [
                    "Plan a slower morning",
                    "Work on a home project",
                    "Laundry and linens",
                    "Spend time outdoors",
                    "Connect with someone",
                    "Prepare for Sunday"
        ],
        [
                    "Weekly reflection",
                    "Review the upcoming calendar",
                    "Plan Monday priorities",
                    "Prepare meals",
                    "Rest and recharge",
                    "Capture notes and ideas"
        ]
    ]


    ///
    /// @fcn        SampleData.actionDetail(title:description:steps:comment:)
    /// @brief      Build one deterministic reduced-detail demonstration
    /// @details    Creates standard nested actions and one respectful sample comment without
    ///             introducing recursive linked or detailed actions
    ///
    /// @param[in]  title        Nested checklist title
    /// @param[in]  description  Supporting Action Detail text
    /// @param[in]  steps        Standard nested action titles
    /// @param[in]  comment      Sample comment body
    ///
    /// @return     (KanbanChecklistActionDetail) configured demonstration detail
    ///
    private static func actionDetail(title: String, description: String, steps: [String], comment: String)
    -> KanbanChecklistActionDetail
    {
        let nestedItems = steps.map     /* Nested items */
        {
            KanbanChecklistItem(title: $0)
        }                                       /* Standard nested actions */

        let checklist  = KanbanChecklist(title: title, items: nestedItems)              /* Nested checklist       */
        let sampleDate = Date(timeIntervalSince1970: 1_790_467_200)                     /* Stable sample date     */
        let comments   = [                                                              /* Stored item discussion */
            KanbanComment(author: "Plenact Demo", body: comment, createdAt: sampleDate)
        ]                                                                               /* Sample discussion       */

        return KanbanChecklistActionDetail(
            description: description,
            checklists: [checklist],
            comments: comments
        )
    }


    ///
    /// @fcn        SampleData.enrichedChecklists(for:linkedCard:)
    /// @brief      Add linked-card and Action Detail demonstrations to one starter card
    /// @details    Appends one Board-card link and two reduced details to the first seeded
    ///             checklist while preserving all existing standard actions and checklist groups
    ///
    /// @param[in]  card        Starter card receiving demonstration actions
    /// @param[in]  linkedCard  Existing starter card used as the navigation target
    ///
    /// @return     ([KanbanChecklist]) enriched checklist collection
    ///
    private static func enrichedChecklists(for card: KanbanCard, linkedCard: KanbanCard) -> [KanbanChecklist]
    {
        guard let firstChecklist = card.checklists.first else
        {                                                       /* Initial checklist used to seed example actions */
            return card.checklists
        }


        let linkedAction = KanbanChecklistItem(         /* Existing card link */
            title: "Open \(linkedCard.word) card",
            content: .linkedCard(cardID: linkedCard.id)
        )
        let planningDetail = actionDetail(      /* Planning subcard */
            title: "Prepare",
            description: "Collect the context needed before starting the \(card.word) activity",
            steps: ["Choose the next clear step", "Gather anything needed"],
            comment: "This detail stays with the checklist action"
        )
        let reviewDetail = actionDetail(        /* Review subcard */
            title: "Review",
            description: "Capture what worked and what should happen next for \(card.word)",
            steps: ["Note the result", "Choose a follow-up action"],
            comment: "A short review can make the next session easier"
        )
        let detailActions = [           /* Owned subcard actions */
            KanbanChecklistItem(
                title: "Prepare \(card.word) details",
                content: .actionDetail(planningDetail)
            ),
            KanbanChecklistItem(
                title: "Review \(card.word) outcome",
                content: .actionDetail(reviewDetail)
            )
        ]
        let enrichedFirstChecklist = KanbanChecklist(           /* Demonstration checklist */
            id: firstChecklist.id,
            title: firstChecklist.title, subtitle: firstChecklist.subtitle, style: firstChecklist.style, showsCompletedCount: firstChecklist.showsCompletedCount,
            items: firstChecklist.items + [linkedAction] + detailActions
        )

        return [enrichedFirstChecklist] + card.checklists.dropFirst()
    }


    /// Complete starter Board generated from weekday lists and planning cards
    static let lists: [KanbanList] =    /* Ordered List records                  */
    {                                   /* Deterministic seven-day starter Board */
        var globalIndex = 0     /* Board-wide list/card seed identity counter */

        var initializedLists = listTitles.enumerated().map      /* Initialized lists */
        {
        listIndex, title in     /* Seed one list per weekday */

            let cards = cardTitlesByDay[listIndex].map          /* Card records under consideration */
            {
            cardTitle -> KanbanCard in          /* Seed the day's activities */

                var card = KanbanCard(          /* Construct one synthetic starter card */
                    id: globalIndex,
                    word: cardTitle,
                    listTitle: title,
                    isTitleChecked: globalIndex % 3 == 0,
                    members: ["Justin Reina"],
                    labelIDs: [LabelLibrary.starterLabelIDs[globalIndex % LabelLibrary.starterLabelIDs.count]]
                )

                if listIndex < 3 && cardTitle == cardTitlesByDay[listIndex].first
                {
                    let illustration =                  /* Illustration operation value */
                        ExampleCoverImage.allCases[
                    listIndex]                                          /* Bundled cover selected for this example list */
                    let attachment = KanbanAttachment(                  /* Owned attachment content                     */
                        mediaKind: .photo, exampleImage: illustration)          /* Photo record referencing the bundled cover   */

                    card.attachments = [attachment]
                    card.coverAttachmentID = attachment.id
                }


                let gallery: [(ExampleCoverImage, String?)]     /* Gallery presentation state */

                switch cardTitle
                {
                case "Review the week ahead":

                    gallery = [
                        (.calendarPlan, "Make room for what matters"),
                        (.projectPlanning, "A few clear priorities"),
                        (.workspace, "A calm place to begin")
                    ]

                case "Plan the weekend":

                    gallery = [
                        (.camping, "A little adventure together"),
                        (.travelBag, "Bring only what we need"),
                        (.picnic, "Time to pause and enjoy")
                    ]

                case "Spend time outdoors":

                    gallery = [
                        (.forestPath, "Follow a quieter path"),
                        (.coastalWalk, "Room to breathe"),
                        (.mountains, nil)
                    ]

                default:

                    gallery = []
                }

                if !gallery.isEmpty
                {
                    card.attachments =
                    (card.attachments ?? [])
                    + gallery.map
                    {
                        image, caption in
                        KanbanAttachment(mediaKind: .photo, exampleImage: image, caption: caption)
                    }
                }


                // A few local Picture rows demonstrate mixed Lists without replacing activity content
                let picture: ExampleCoverImage?         /* Picture operation value */

                switch (listIndex, cardTitle)
                {
                case (1, "Capture a new idea"):

                    picture = .writingNotes

                case (2, "Take a walk"):

                    picture = .forestPath

                case (6, "Capture notes and ideas"):

                    picture = .flowerBouquet

                default:

                    picture = nil
                }

                if let picture
                {
                    let photo =                                                         /* Photo selection or source */
                        KanbanAttachment(mediaKind: .photo, exampleImage: picture)

                    card.attachments = (card.attachments ?? []) + [photo]
                    card.coverAttachmentID = photo.id
                    card.displayFormat = .picture
                }


                globalIndex += 1

                return card
            }


            return KanbanList(id: listIndex, title: title, cards: cards)
        }


        // Positions at which divider rows should be inserted for each list
        let dividerPositionsByList = Array(repeating: [3], count: listTitles.count)     /* Daily focus divider */

        // Insert divider rows into the initialized lists at the specified positions
        for listIndex in dividerPositionsByList.indices
        {
            // Insert dividers for the current list
            for (dividerOffset, cardPosition) in dividerPositionsByList[listIndex].enumerated()
            {
                // Insert a divider card at the calculated position within the current list
                initializedLists[listIndex].cards.insert(
                    KanbanCard(
                        id: globalIndex,
                        word: "---",
                        listTitle: initializedLists[listIndex].title,
                        isDivider: true
                    ),
                    at: cardPosition + dividerOffset
                )

                globalIndex += 1
            }
        }


        let baseLists = initializedLists        /* Unmodified link-target snapshot */

        for listIndex in initializedLists.indices
        {
            let targetListIndex = (listIndex + 1) % initializedLists.count      /* Next Board list */
            let targetCards     = baseLists[targetListIndex].cards.filter       /* Target cards    */
            {
                !$0.isSectionDivider
            }                           /* Link targets    */


            for cardIndex in initializedLists[listIndex].cards.indices
            {
                let sourceCard = initializedLists[listIndex].cards[cardIndex]           /* Card being enriched */

                guard !sourceCard.isSectionDivider, !targetCards.isEmpty else
                {
                    continue
                }


                let linkedCard = targetCards[sourceCard.id % targetCards.count]         /* Stable target card */

                initializedLists[listIndex].cards[cardIndex].checklists = enrichedChecklists(
                    for: sourceCard,
                    linkedCard: linkedCard
                )
            }
        }


        return BuiltInCardLabels.lists(BuiltInCardSubtitles.lists(initializedLists))
    }()
}


///
/// Provides built-in List starter and session guidance content
///
/// @section    Purpose
///     Creates empty Lists by default, supplies read-only session guide snapshots, and
///     conservatively removes untouched legacy welcome Cards
///
enum DefaultListTutorial
{
    ///
    /// @fcn        DefaultListTutorial.guidance(for:)
    /// @brief      Build transient read-only guidance for a built-in List
    /// @details    Returns no record for ordinary Lists. The caller presents this value outside
    ///             stored content, counts, search, and progress
    ///
    /// @param[in]  title  Built-in List title
    ///
    /// @return     (KanbanCard?) read-only guidance snapshot
    ///
    static func guidance(for title: String) -> KanbanCard?
    {
        guard var card = makeStarter(title: title, includesWelcomeCard: true).lists.first?.cards.first else
        {
            return nil
        }

        card.descriptionOverride = card.descriptionOverride?.replacingOccurrences(
            of:
                                """
                                This welcome card is yours to edit, archive, or delete. It will \
                                not return when the List becomes empty
                                """,
            with:
                """
                This guide stays here for this visit. Your Cards and Notes are separate from this \
                guidance
                """
            )
        card.presentation = .note
        card.isEditingLocked = true

        return card
    }


    ///
    /// @fcn        DefaultListTutorial.removingUntouchedWelcomeCards(from:)
    /// @brief      Replace pristine legacy welcome records with session guidance
    /// @details    Requires an exact original snapshot apart from generated checklist identities.
    ///             Edited, completed, archived, copied, or otherwise customized records are
    ///             retained
    ///
    /// @param[in]  collection  Saved owner being loaded
    ///
    /// @return     (PersonalCollection) owner preserving all user-created or changed content
    ///
    static func removingUntouchedWelcomeCards(from collection: PersonalCollection) -> PersonalCollection
    {
        guard collection.kind == .list else
        {
            return collection
        }

        var result = collection         /* Accumulated output value */

        for index in result.lists.indices
        {
            let list = result.lists[index]      /* List under consideration */

            guard !list.isArchived,
            let template = makeStarter(title: list.title, includesWelcomeCard: true).lists.first?.cards.first
            else
            {
                continue
            }

            result.lists[index].cards.removeAll
            {
                card in
                guard card.id == template.id, card.checklists.count == 1,
                let checklist = card.checklists.first, let expected = template.checklists.first,
                checklist.title == expected.title, checklist.completed == expected.completed,
                checklist.items.count == expected.items.count,
                zip(checklist.items, expected.items).allSatisfy(
                    {
                        actual, expected in
                        actual.title == expected.title && actual.isCompleted == expected.isCompleted
                        && actual.content == expected.content
                    })
                else
                {
                    return false
                }

                var comparable = template       /* Comparable operation value */

                comparable.checklists = card.checklists

                return card == comparable && !collection.savedCardIDs.contains(card.id)
            }
        }

        return result
    }


    ///
    /// @fcn        DefaultListTutorial.defaultBanner(for:)
    /// @brief      Choose the tutorial banner accent for a special list
    /// @details    Recognizes the built-in list names and returns nil for titles without a tutorial
    ///             accent
    ///
    /// @param[in]  title  Display title or proposed title text
    ///
    /// @return     (ItemAccent?) tutorial accent for a recognized special list, or nil for other
    ///             titles
    ///
    static func defaultBanner(for title: String) -> ItemAccent?
    {
        switch title
        {
        case "On the Table":
            .coral
        case "In the Queue":
            .teal
        case BrewSpace.title:
            .orange
        case "Scheduled":
            .graphite
        default:
            nil
        }
    }


    ///
    /// @fcn        DefaultListTutorial.makeStarter(title:includesWelcomeCard:)
    /// @brief      Create the initial special-list tutorial collection
    /// @details    Builds the welcome content and default appearance for the requested list;
    ///             callers control when a starter is installed
    ///
    /// @param[in]  title                Display title or proposed title text
    /// @param[in]  includesWelcomeCard  Internal legacy fixture generation; new Lists start empty
    ///
    /// @return     (PersonalCollection) fresh special-list collection with default appearance
    ///
    static func makeStarter(title: String, includesWelcomeCard: Bool = false) -> PersonalCollection
    {
        let icon: PersonalCollectionIcon        /* Selected display icon */
        let color: ProfileColor                 /* Resolved color value  */

        switch title
        {
        case "On the Table":

            icon = .tasks;
            color = .coral

        case "In the Queue":

            icon = .project;
            color = .teal

        case BrewSpace.title:
            icon = .brew
            color = BrewSpace.caramel

        case "Scheduled":

            icon = .upcoming;
            color = .graphite

        case "Shopping":

            icon = .shopping;
            color = .teal

        case "Reminders":

            icon = .reminders;
            color = .teal

        default:

            icon = .tasks;
            color = .teal
        }

        var collection =                                                                /* Personal collection record */
            PersonalCollection(title: title, kind: .list, icon: icon, color: color)

        if KanbanList.defaultHeaderIcon(for: title) != nil
        {
            collection.lists[0].appearance = ItemAppearance(showsIconInHeader: true)
        }

        switch title
        {
        case "On the Table":

            collection.boardAppearance = BoardAppearance(bannerBackground: .coral, addItemTextColor: .white)

        case "In the Queue":

            collection.boardAppearance = BoardAppearance(bannerBackground: .teal, addItemTextColor: .white)

        case BrewSpace.title:
            collection.boardAppearance = BoardAppearance(bannerBackground: .orange, addItemTextColor: .white)

        case "Scheduled":

            collection.boardAppearance = BoardAppearance(bannerBackground: .graphite, addItemTextColor: .white)

        default:
            break
        }

        let heading: String     /* Section heading text     */
        let body: String        /* Note or description text */
        let steps: [String]     /* Ordered review steps     */

        switch title
        {
        case "On the Table":

            heading = "Make room for today"
            body =
                                """
                                This is a place for things you hope to accomplish today, time \
                                permitting. Choose what matters most, work through what you can, \
                                and let the rest wait without pressure.

                                Add a Card for something to do or a Note for something to \
                                remember. Move an item here from In the Queue when you are ready \
                                to give it attention. Mark tasks complete as you go; move anything \
                                that can wait back to In the Queue.

                                This welcome card is yours to edit, archive, or delete. It will \
                                not return when the List becomes empty.
                                """
            steps = [
                                "Add one thing you hope to accomplish today",
                                    "Move an item here from In the Queue",
                                "Mark a task complete when it is finished"
            ]

        case "In the Queue":

            heading = "Keep it for another day"
            body =
                                """
                                Keep ideas, unfinished tasks, and backburner items here, including \
                                things that keep getting delayed. They still matter, even when \
                                today has no room for them.

                                Add a Card or Note whenever something is worth keeping. Review \
                                this List when planning your day, then move an item to On the \
                                Table when you are ready to give it attention. If it needs a \
                                particular date or time, move it to Scheduled or to a day in your \
                                calendar.

                                This welcome card is yours to edit, archive, or delete. It will \
                                not return when the List becomes empty
                                """
            steps = [
                                "Capture one idea or backburner task",
                                    "Move a ready item to On the Table",
                                "Mark a task complete when it is finished"
            ]

        case BrewSpace.title:
            heading = "Let it brew"
            body = """
                Something can still matter to you, even when it isn’t time for it yet.

                Keep an idea, a wish or a project here until you’re ready. Dates stay with it. Reminders and alarms pause while it’s here and can resume when it moves out.

                Use Labels to describe what’s brewing. Move it to the Table, the Queue or a Day whenever it feels right. There’s no need to clear this List.
                """
            steps = ["Save a possibility", "Add an optional label", "Rediscover something in Weekly Review"]

        case "Scheduled":

            heading = "Give it a place in time"
            body =
                                """
                                Keep commitments and tasks with a planned date or time here. Use \
                                this List for things you want to return to at the right moment.

                                Add a Card, open it, and set its Start date or Due date in \
                                Details. Include a time when it matters. You can also move the \
                                item to a specific day in your calendar. Adding an item to this \
                                List alone does not assign a date or create a notification.

                                When the time comes, work on the item here or move it to On the \
                                Table. Mark it complete when it is finished.

                                This welcome card is yours to edit, archive, or delete. It will \
                                not return when the List becomes empty
                                """
            steps = [
                                "Add a task and set its Start date or Due date",
                                    "Try moving a planned item to a day in your calendar",
                                "Mark a task complete when it is finished"
            ]

        default:
            return collection
        }

        let list = collection.lists[0]                          /* List under consideration */
        let card = KanbanCard(                                  /* Card under consideration */
            id: 0, word: heading, listTitle: list.title,
            checklists: [KanbanChecklist(title: "Try it", items: steps.map
                    {
                        KanbanChecklistItem(title: $0)
                    })],
            comments: [], members: [], labelIDs: [LabelLibraryStore.load().referenceLabelID], attachments: [],
            descriptionOverride: body,
            subtitleOverride: "'\(title)', A quick guide to this List", presentation: .card)

        if includesWelcomeCard
        {
            collection.lists[0].cards = [card]
        }

        return collection
    }
}


///
/// Built in card subtitles
///
/// @section    Purpose
///     Authored seed-only copy. Never used by ordinary Card creation or saved workspace loading
///
enum BuiltInCardSubtitles
{
    static let authored: [String: String] = [
        "Wake": "A gentle start to a fresh day",
        "Morning Starbucks Pow-wow": "Coffee, conversation, and a little direction",
        "Gym": "Move your body, clear your mind",
        "Work": "Bring your attention to what matters",
        "Church": "Make room for faith and community",
        "Car Wash": "A fresh start for the road ahead",
        "Sleep": "Wind down and give yourself time to recharge",
        "Review the week ahead": "See the bigger picture before you begin",
        "Set three priorities": "Choose a few things worth your attention",
        "Prepare for focused work": "Clear a little space for your next task",
        "Laundry session": "A small reset for the clothes you live in",
        "Take a movement break": "Step away, stretch, and return refreshed",
        "Evening reset": "Close the day with a little breathing room",
        "Review today's schedule": "Find a rhythm that leaves room for you",
        "Focus session": "One task, a clear intention, fewer distractions",
        "Reply to important messages": "Give the conversations that matter a little care",
        "Plan groceries": "A thoughtful list for the meals ahead",
        "Capture a new idea": "Give a passing thought a place to grow",
        "Prepare for tomorrow": "Make the next morning a little easier",
        "Midweek check-in": "Notice what is working and adjust with care",
        "Project work session": "Move one meaningful piece forward",
        "Review daily finances": "A little clarity for everyday decisions",
        "Reset the home space": "Make your surroundings feel a little lighter",
        "Take a walk": "Fresh air and a change of perspective",
        "Review recent notes": "Reconnect with the ideas you have collected",
        "Choose today's focus": "Start with the thing that matters most",
        "Deep work block": "Protect a little uninterrupted thinking time",
        "Make an important call": "Make space for a useful conversation",
        "Complete errands": "Gather the small stops into one simple plan",
        "Make time for creativity": "Follow an idea without rushing the result",
        "Evening review": "Notice the progress, then let the day rest",
        "Close weekly priorities": "Bring a few important things to a good stopping point",
        "Finish the current task": "A little follow-through before the next beginning",
        "Tidy the workspace": "Leave a clear place for your next idea",
        "Complete personal admin": "Give life's practical details a little attention",
        "Plan the weekend": "Leave room for both plans and possibility",
        "Weekly reflection": "Keep what helped and learn from what changed",
        "Plan a slower morning": "Begin with a little less hurry",
        "Work on a home project": "Make one corner of everyday life a little better",
        "Laundry and linens": "Fresh essentials for the week ahead",
        "Spend time outdoors": "Step outside and let your perspective widen",
        "Connect with someone": "A small moment of attention can mean a lot",
        "Prepare for Sunday": "Make a little room for a quieter day",
        "Review the upcoming calendar": "Look ahead with curiosity and a little intention",
        "Plan Monday priorities": "Give the new week a clear starting point",
        "Prepare meals": "A little care now for easier days ahead",
        "Rest and recharge": "Time to recover is part of making progress",
        "Capture notes and ideas": "Keep the thoughts you want to return to",
        "Enjoy a slower start": "Let the morning unfold at your own pace",
        "Explore something new": "Follow your curiosity a little further",
        "Make room to rest": "You do not have to fill every moment"
    ]

    ///
    /// @fcn        BuiltInCardSubtitles.lists(_:)
    /// @brief      Enrich active seed Cards with subtitles without rewriting existing meaningful
    ///             captions
    /// @details    Uses `source.map` and `list.cards.map`
    ///
    /// @param[in]  source  Source seed content or Week snapshot
    ///
    /// @return     ([KanbanList]) List copies with the requested seed subtitles or count defaults
    ///
    static func lists(_ source: [KanbanList]) -> [KanbanList]
    {
        source.map
        {
            source in
            var list = source
            list.cards = list.cards.map { enriched($0) }
            return list
        }
    }


    ///
    /// @fcn        BuiltInCardSubtitles.collection(_:)
    /// @brief      Return a seed collection whose active Cards carry authored or derived subtitles
    /// @details    Sets `result` and `result.lists` before returning
    ///
    /// @param[in]  source  Source seed content or Week snapshot
    ///
    /// @return     (PersonalCollection) Seed collection enriched with Card subtitles
    ///
    static func collection(_ source: PersonalCollection) -> PersonalCollection
    {
        var result = source
        result.lists = lists(result.lists)
        return result
    }


    ///
    /// @fcn        BuiltInCardSubtitles.enriched(_:)
    /// @brief      Fill a missing seed subtitle while preserving dividers and authored user-facing
    ///             captions
    /// @details    Requires `!source.isSectionDivider` before continuing
    ///
    /// @param[in]  source  Source seed content or Week snapshot
    ///
    /// @return     (KanbanCard) Seed Card preserving an existing caption or receiving a new
    ///             subtitle
    ///
    static func enriched(_ source: KanbanCard) -> KanbanCard
    {
        guard !source.isSectionDivider else { return source }
        let existing = source.subtitleOverride?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard existing.isEmpty || existing == "Example" else { return source }
        var card = source
        if let subtitle = authored[card.word]
        {
            card.subtitleOverride = subtitle
        }
        else
        {
            let body = card.descriptionOverride?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let sentence = String(body.split(separator: "\n").first ?? "")
                .components(separatedBy: ". ").first ?? ""
            if !sentence.isEmpty && sentence.count <= 100 && !sentence.hasPrefix("An example")
            {
                card.subtitleOverride = sentence
            }
            else
            {
                card.subtitleOverride = card.listTitle + " · Make this idea your own"
            }
        }
        return card
    }
}


///
/// Supply useful labels only while constructing built-in demonstration content Existing assignments
/// and divider rows remain untouched
///
/// @section    Purpose
///     Supply the standard labels available to Cards
///
enum BuiltInCardLabels
{
    ///
    /// @fcn        BuiltInCardLabels.enriched(_:)
    /// @brief      Resolve enriched for BuiltInCardLabels
    /// @details    Requires `!source.isSectionDivider, source.labelIDs.isEmpty` before continuing
    ///
    /// @param[in]  source  Source (KanbanCard)
    ///
    /// @return     (KanbanCard) enriched
    ///
    static func enriched(_ source: KanbanCard) -> KanbanCard
    {
        guard !source.isSectionDivider, source.labelIDs.isEmpty else { return source }
        var result = source
        let groups: [(String, [String])] = [
            ("day-spirit", ["church", "prayer", "worship"]),
            ("finance-budget", ["budget", "bill", "bank", "finance"]),
            ("day-health", ["wake", "sleep", "gym", "walk", "stretch", "health", "rest", "recharge", "fitness"]),
            ("leisure-travel", ["travel", "trip", "vacation", "explore", "pack"]),
            ("day-home", ["home", "meal*", "grocer*", "laundry", "tidy", "garden*", "errand*", "shopping", "clean*"]),
            ("casual-social", ["friend", "family", "connect", "coffee", "pow-wow", "conversation"]),
            ("leisure-hobby", ["creativ*", "hobby", "sketch*", "read*", "idea*"]),
            ("day-work", ["work", "meeting", "project", "client", "study", "deadline", "task", "priorit*"])
        ]

        ///
        /// @fcn        BuiltInCardLabels.enriched.match(_:)
        /// @brief      Resolve match for enriched
        /// @details    Uses `text.lowercased`, `groups.first` and `group.1.contains`
        ///
        /// @param[in]  text  Text to process
        ///
        /// @return     (String?) match when available
        ///
        func match(_ text: String) -> String?
        {
            let words = text.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted)
            return groups.first { group in group.1.contains { keyword in
                words.contains { word in
                    keyword.hasSuffix("*") ? word.hasPrefix(String(keyword.dropLast())) : word == keyword
                }
            } }?.0
        }


        result.labelIDs = [match(source.word) ?? match(source.listTitle) ?? "day-personal"]
        return result
    }


    ///
    /// @fcn        BuiltInCardLabels.lists(_:)
    /// @brief      Resolve lists for BuiltInCardLabels
    /// @details    Uses `source.map`, `list.cards.map` and `list.archivedCards.map`
    ///
    /// @param[in]  source  Source ([KanbanList])
    ///
    /// @return     ([KanbanList]) lists
    ///
    static func lists(_ source: [KanbanList]) -> [KanbanList]
    {
        source.map
        {
            var list = $0
            list.cards = list.cards.map(enriched)
            list.archivedCards = list.archivedCards.map(enriched)
            return list
        }
    }


    ///
    /// @fcn        BuiltInCardLabels.collection(_:)
    /// @brief      Resolve collection for BuiltInCardLabels
    /// @details    Sets `result` and `result.lists` before returning
    ///
    /// @param[in]  source  Source (PersonalCollection)
    ///
    /// @return     (PersonalCollection) collection
    ///
    static func collection(_ source: PersonalCollection) -> PersonalCollection
    {
        var result = source
        result.lists = lists(result.lists)
        return result
    }
}
