// -------------------------------------------------------------------------------------------------
// @file       StrikePlan.swift
// @brief      A daily whiteboard for ordered objectives and linked Cards and Notes
// @details    Keep the live day separate from historical snapshots and preserve original items.
//
// -------------------------------------------------------------------------------------------------
import SwiftUI


///
/// Strike Settings
///
/// @section    Purpose
///     Configure the daily whiteboard independently of Today’s Focus
///
struct StrikeSettings: Codable, Equatable
{
    static let key = "Plenact.StrikeSettings.v1"
    var enabled = false
    var today = true
    var importance = true
    var completed = true
    var post = true
    var ink = ProfileColor(red: 0.06, green: 0.32, blue: 0.64)

    ///
    /// @fcn        StrikeSettings.load(_:)
    /// @brief      Read the last saved whiteboard options
    /// @details    Older installations start with Strike Plan off
    ///
    /// @param[in]  data  Stored draft bytes
    ///
    /// @return     (Self) Display choices
    ///
    static func load(_ data: Data? = UserDefaults.standard.data(forKey: key)) -> Self {
        guard let data, let saved = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return saved
    }


    ///
    /// @fcn        StrikeSettings.selection(name:isNew:draft:)
    /// @brief      Apply the development preset only to a new Alan profile
    /// @details    An explicit settings edit always wins
    ///
    /// @param[in]  name  Profile name
    /// @param[in]  isNew  First profile save
    /// @param[in]  draft  Explicit user choices
    ///
    /// @return     (Self) Options to save
    ///
    static func selection(name: String, isNew: Bool, draft: Self?) -> Self {
        if let draft { return draft }
        #if DEBUG
        var settings = load()
        let normalized = name.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
        if isNew && ["alan", "alan kowaleski"].contains(normalized) { settings.enabled = true }
        return settings
        #else
        return load()
        #endif
    }
}


///
/// Strike Settings Link
///
/// @section    Purpose
///     Edit Strike Plan options within the parent settings draft
///
struct StrikeSettingsLink: View
{
    @Binding var settings: StrikeSettings

    ///
    /// @fcn        StrikeSettingsLink.body
    /// @brief      Present whiteboard options
    /// @details    Use the shared custom marker color picker
    ///
    /// @return     (some View) Settings navigation
    ///
    var body: some View {
        NavigationLink {
            Form {
                Section {
                    Toggle("Strike Plan", isOn: $settings.enabled)
                } footer: {
                    Text("Put your day in order and strike off each objective. Turning this off keeps your boards.")
                }
                if settings.enabled {
                    Section("Whiteboard") {
                        Toggle("Show on Today", isOn: $settings.today)
                        Toggle("Show importance", isOn: $settings.importance)
                        Toggle("Show completed items", isOn: $settings.completed)
                        PlenactColorPicker(title: "Marker color", selection: $settings.ink)
                    }
                    Section {
                        Toggle("Include in Post", isOn: $settings.post)
                    } footer: {
                        Text("Open Strike Plan from the Pre menu at any time. Save your settings to apply changes.")
                    }
                }
            }.navigationTitle("Strike Plan")
        } label: {
            Label("Strike Plan", systemImage: "pencil.and.list.clipboard")
        }
        .accessibilityIdentifier("settings.strikePlan")
    }
}


///
/// Strike Objective
///
/// @section    Purpose
///     Keep daily order, importance and personal context separate from a linked item
///
struct StrikeObjective: Codable, Identifiable, Equatable
{
    var id = UUID()
    var title: String
    var importance = 2
    var origin: UUID?
    var link: DailyPlanPriority?
    var outcome: CardOutcome = .open
    var avoided = false
    var note = ""

    ///
    /// @fcn        StrikeObjective.refreshed(in:)
    /// @brief      Resolve current titles and outcomes for the active day
    /// @details    An unavailable link retains its last snapshot
    ///
    /// @param[in]  sources  Active workspace records
    ///
    /// @return     (Self) Live display value
    ///
    func refreshed(in sources: [PlanningSearchResult]) -> Self {
        guard let card = link?.resolve(in: sources)?.card else { return self }
        var next = self
        next.title = card.word
        if card.outcome != outcome {
            next.outcome = card.outcome
            next.avoided = false
            next.note = ""
        }
        if card.outcome == .missed { next.note = card.missedNote ?? "" }
        return next
    }


    ///
    /// @fcn        StrikeObjective.carried
    /// @brief      Start a fresh objective from unfinished work
    /// @details    Leave the earlier record and its note untouched
    ///
    /// @return     (Self) Fresh daily identity
    ///
    func carried() -> Self {
        Self(title: title, importance: importance, origin: id, link: link)
    }
}


///
/// Strike Book
///
/// @section    Purpose
///     Persist one ordered snapshot per local date
///
struct StrikeBook: Codable, Equatable
{
    static let key = "Plenact.StrikePlans.v1"
    var days: [String: [StrikeObjective]] = [:]

    ///
    /// @fcn        StrikeBook.portablePlans(resolve:)
    /// @brief      Encode the ordered Model 1.2 Strike Plan group without modifying local storage
    /// @details    Resolve links through the workspace identity map and reject unknown references
    ///
    /// @param[in]  resolve  Return portable collection and Card identities for the exact source
    ///
    /// @return     (Data) Encoded array of daily plans
    ///
    /// @throws     Invalid objective, day or unmapped link
    ///
    func portablePlans(resolve: (DailyPlanPriority) -> (collection: UUID, card: UUID)?) throws -> Data {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let date = DateFormatter()
        date.locale = Locale(identifier: "en_US_POSIX")
        date.timeZone = TimeZone(secondsFromGMT: 0)
        date.dateFormat = "yyyy-MM-dd"
        var plans: [[String: Any]] = []
        for day in days.keys.sorted() {
            guard let parsed = date.date(from: day), date.string(from: parsed) == day,
                  let rows = days[day], Set(rows.map(\.id)).count == rows.count else {
                throw CocoaError(.coderInvalidValue)
            }
            var objectives: [[String: Any]] = []
            for row in rows {
                guard (1...3).contains(row.importance),
                      !row.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw CocoaError(.coderInvalidValue)
                }
                var item: [String: Any] = [
                    "id": row.id.uuidString.lowercased(), "title": row.title, "importance": row.importance,
                    "origin_id": row.origin?.uuidString.lowercased() as Any? ?? NSNull(),
                    "link": NSNull(), "outcome": row.outcome.rawValue, "avoided": row.avoided, "note": row.note
                ]
                if let link = row.link {
                    guard let ids = resolve(link) else { throw CocoaError(.coderInvalidValue) }
                    let created = link.sourceCreatedAt.map { formatter.string(from: $0) }
                    item["link"] = [
                        "collection_id": ids.collection.uuidString.lowercased(),
                        "card_id": ids.card.uuidString.lowercased(), "title": link.title,
                        "location": link.location, "source_created_at_utc": created as Any? ?? NSNull()
                    ] as [String: Any]
                }
                objectives.append(item)
            }
            plans.append(["day": day, "objectives": objectives])
        }
        return try JSONSerialization.data(withJSONObject: plans, options: [.sortedKeys])
    }


    ///
    /// @fcn        StrikeBook.load(from:)
    /// @brief      Read boards without overwriting damaged data
    /// @details    Resolve large workspace payloads before decoding
    ///
    /// @param[in]  defaults  Local preference domain
    ///
    /// @return     (Self) Saved daily boards
    ///
    /// @throws     Unreadable or invalid saved data
    ///
    static func load(from defaults: UserDefaults = .standard) throws -> Self {
        guard defaults.object(forKey: key) != nil else { return Self() }
        guard let data = try WorkspacePayload.read(key, in: defaults) else { throw CocoaError(.fileReadCorruptFile) }
        let book = try JSONDecoder().decode(Self.self, from: data)
        for rows in book.days.values {
            let links = rows.compactMap(\.link)
            guard Set(rows.map(\.id)).count == rows.count, Set(links.map(\.id)).count == links.count,
                  rows.allSatisfy({ (1...3).contains($0.importance) }) else { throw CocoaError(.fileReadCorruptFile) }
        }
        return book
    }


    ///
    /// @fcn        StrikeBook.save(_:day:replacing:to:)
    /// @brief      Verify the previous snapshot before saving a day
    /// @details    Never write through a stale editor or duplicate a linked source
    ///
    /// @param[in]  rows  Ordered objectives
    /// @param[in]  day  Local date key
    /// @param[in]  baseline  Expected existing rows
    /// @param[in]  defaults  Preference domain
    ///
    /// @return     (Void) Writes a verified snapshot
    ///
    /// @throws     Conflict or persistence failure
    ///
    @MainActor
    static func save(_ rows: [StrikeObjective], day: String, replacing baseline: [StrikeObjective],
                     to defaults: UserDefaults = .standard) throws {
        var book = try load(from: defaults)
        if book.days[day] == rows { return }
        let links = rows.compactMap(\.link)
        guard (book.days[day] ?? []) == baseline, Set(rows.map(\.id)).count == rows.count,
              Set(links.map(\.id)).count == links.count, rows.allSatisfy({ (1...3).contains($0.importance) })
        else { throw CocoaError(.fileWriteUnknown) }
        book.days[day] = rows
        try WorkspacePayload.write(JSONEncoder().encode(book), key: key, in: defaults)
    }


    ///
    /// @fcn        StrikeBook.apply(_:note:source:access:)
    /// @brief      Change only the exact unlocked source in its latest owner
    /// @details    A rejected write or a stale identity leaves the board unchanged
    ///
    /// @param[in]  outcome  Requested resolution
    /// @param[in]  note  Missed context
    /// @param[in]  source  Original item
    /// @param[in]  access  Live calendar and library callbacks
    ///
    /// @return     (Bool) The workspace accepted the edit
    ///
    @MainActor
    static func apply(_ outcome: CardOutcome, note: String, source: PlanningSearchResult,
                      access: PlanningCalendarAccess) -> Bool {
        let owner = source.collectionID
        let week = access.resolveWeek.map { $0(owner) } ?? access.document.weeks.first { $0.id == owner }
        let collection = week?.collection ?? (access.resolveStepLibrary.map { $0(owner) } ?? access.library.first { $0.id == owner })
        guard var current = collection, current.isActive,
              let list = current.lists.firstIndex(where: { $0.id == source.listID && !$0.isArchived }),
              let index = current.lists[list].cards.firstIndex(where: {
                  $0.id == source.card.id && $0.createdAt == source.card.createdAt
              }) else { return false }
        let before = current.lists[list].cards[index]
        guard !before.isEditingLocked, !before.isInactive, !before.isSectionDivider,
              before.outcome == source.card.outcome, before.missedNote == source.card.missedNote else { return false }
        var card = before
        card.setOutcome(outcome, note: note)
        current.lists[list].cards[index] = card.recordingEdits(from: before)
        if var week {
            week.collection = current
            return access.saveWeek(week)
        }
        return access.saveLibrary(current)
    }
}


///
/// Marker Line
///
/// @section    Purpose
///     Draw a hand-marked line across a completed objective
///
private struct MarkerLine: Shape
{
    ///
    /// @fcn        MarkerLine.path(in:)
    /// @brief      Sweep the marker across a title
    /// @details    Allow the stroke to lift slightly at its tip
    ///
    /// @param[in]  rect  Available title bounds
    ///
    /// @return     (Path) Marker stroke
    ///
    func path(in rect: CGRect) -> Path {
        var line = Path()
        line.move(to: CGPoint(x: 0, y: rect.midY + 1))
        line.addQuadCurve(to: CGPoint(x: rect.width, y: rect.midY - 2),
                          control: CGPoint(x: rect.midX, y: rect.midY + 3))
        return line
    }
}


///
/// Strike Title
///
/// @section    Purpose
///     Render a scalable handwritten title with an animated marker stroke
///
private struct StrikeTitle: View
{
    let row: StrikeObjective
    let marker: Color
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.dynamicTypeSize) private var size

    ///
    /// @fcn        StrikeTitle.body
    /// @brief      Show the title in its original position
    /// @details    Use the system face at accessibility sizes and avoid motion on request
    ///
    /// @return     (some View) Marked title
    ///
    var body: some View {
        let struck = row.outcome == .completed
        let text = Text(row.title.isEmpty ? "Untitled" : row.title)
        ViewThatFits(in: .horizontal) {
            text.fixedSize(horizontal: true, vertical: false)
                .overlay {
                    MarkerLine().trim(from: 0, to: struck ? 1 : 0)
                        .stroke(marker, style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
                        .animation(reduced ? nil : .easeOut(duration: 0.32), value: struck)
                        .allowsHitTesting(false)
                }
            text.strikethrough(struck, color: marker)
        }
        .font(size.isAccessibilitySize ? .body : .custom("Noteworthy-Bold", size: 18, relativeTo: .body))
        .multilineTextAlignment(.leading)
        .foregroundStyle(Color.black.opacity(struck ? 0.62 : 0.89))
    }
}


///
/// Strike Tray
///
/// @section    Purpose
///     Keep the whiteboard tray and dry erase marker consistent on both surfaces
///
private struct StrikeTray: View
{
    let color: Color
    var finished = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    ///
    /// @fcn        StrikeTray.body
    /// @brief      Rest a capped marker on a silver tray
    /// @details    Slide it slightly on the last checkmark unless motion is reduced
    ///
    /// @return     (some View) Decorative tray
    ///
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Capsule().fill(color).frame(width: 17)
                Capsule().fill(.white).frame(width: 50).overlay(Capsule().stroke(.gray.opacity(0.36)))
                Capsule().fill(color).frame(width: 6)
            }
            .frame(height: 8)
            .offset(x: finished && !reduced ? 16 : -10)
            .animation(reduced ? nil : .easeOut(duration: 0.55), value: finished)
            Capsule().fill(LinearGradient(colors: [.white, .gray], startPoint: .top, endPoint: .bottom))
                .frame(width: 128, height: 6)
        }
        .shadow(color: .black.opacity(0.2), radius: 2, y: 2)
        .accessibilityHidden(true)
    }
}


///
/// Strike Plan Tile
///
/// @section    Purpose
///     Present a small whiteboard between capture and Focus
///
struct StrikePlanTile: View
{
    @AppStorage(StrikeSettings.key) private var options = Data()
    @AppStorage(StrikeBook.key) private var stored = Data()
    @Environment(\.planningCalendarAccess) private var access
    @Environment(\.dynamicTypeSize) private var readingSize
    @Environment(\.controlSize) private var controls
    @SceneStorage("today.strikePlan.expandedDay") private var expandedDay = ""
    @SceneStorage("today.strikePlan.rolledUp") private var rolledUp = false
    @State private var presented = false

    ///
    /// @fcn        StrikePlanTile.body
    /// @brief      Show a live preview only when enabled
    /// @details    Refresh linked snapshots for the current day without rewriting earlier days
    ///
    /// @return     (some View) Optional Today entry
    ///
    var body: some View {
        let settings = StrikeSettings.load(options)
        if settings.enabled {
            TimelineView(.everyMinute) { context in
                let key = PlanningDate.key(context.date)
                let book = stored.isEmpty && UserDefaults.standard.object(forKey: StrikeBook.key) == nil ? StrikeBook() : try? StrikeBook.load()
                let rows = book?.days[key] ?? []
                let sources = rows.contains { $0.link != nil } ? access?.searchableItems ?? [] : []
                let live = rows.map { $0.refreshed(in: sources) }
                Group {
                    if settings.today {
                        StrikePreview(settings: settings, rows: live, unreadable: book == nil,
                                      rolledUp: $rolledUp,
                                      expanded: Binding(get: { expandedDay == key },
                                                        set: { expandedDay = $0 ? key : "" })) { presented = true }
                    } else { Color.clear.frame(height: 0) }
                }
                .onChange(of: live, initial: true) { _, next in
                    guard !presented, next != rows, key == PlanningDate.key(.now) else { return }
                    do { try StrikeBook.save(next, day: key, replacing: rows) }
                    catch { DatabaseActivity.shared.report("Couldn’t update the Strike Plan snapshot.") }
                }
            }
            .sheet(isPresented: $presented) {
                StrikeBoard(settings: settings)
                    .environment(\.dynamicTypeSize, readingSize)
                    .environment(\.controlSize, controls)
            }
        }
    }
}


///
/// Strike Roll
///
/// @section    Purpose
///     Map vertical travel on the marker tray to the visible part of the objectives
///
enum StrikeRoll
{
    static let previewCount = 4

    ///
    /// @fcn        StrikeRoll.height(full:rolledUp:travel:)
    /// @brief      Clamp the reveal to the measured content
    /// @details    Keep the heading and tray visible at both limits
    ///
    /// @param[in]  full        Natural body height
    /// @param[in]  rolledUp    Starting position
    /// @param[in]  travel      Vertical displacement in points
    ///
    /// @return     (CGFloat) Visible objective height
    ///
    static func height(full: CGFloat, rolledUp: Bool, travel: CGFloat) -> CGFloat {
        min(full, max(0, (rolledUp ? 0 : full) + travel))
    }


    ///
    /// @fcn        StrikeRoll.destination(full:rolledUp:travel:projected:)
    /// @brief      Choose the resting position on release
    /// @details    Permit short flicks while limiting travel for large text
    ///
    /// @param[in]  full        Natural body height
    /// @param[in]  rolledUp    Starting position
    /// @param[in]  travel      Vertical displacement in points
    /// @param[in]  projected   Predicted final displacement
    ///
    /// @return     (Bool) Whether to roll up
    ///
    static func destination(full: CGFloat, rolledUp: Bool, travel: CGFloat, projected: CGFloat) -> Bool {
        let direction: CGFloat = rolledUp ? 1 : -1
        let threshold = min(64, max(16, full / 2))
        guard travel * direction >= 6 else { return rolledUp }
        return max(travel * direction, projected * direction) >= threshold ? !rolledUp : rolledUp
    }
}


///
/// Strike Preview
///
/// @section    Purpose
///     Reveal all visible objectives in the user's original order
///
struct StrikePreview: View
{
    let settings: StrikeSettings
    let rows: [StrikeObjective]
    let unreadable: Bool
    @Binding var rolledUp: Bool
    @Binding var expanded: Bool
    let open: () -> Void
    @GestureState private var travel: CGFloat = 0
    @State private var fullHeight: CGFloat = 0
    @State private var extraHeight: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduced

    ///
    /// @fcn        StrikePreview.objective(_:)
    /// @brief      Display a single objective on the whiteboard
    /// @details    Keep outcome and importance styling consistent across the entire plan
    ///
    /// @param[in]  row         Objective to display
    ///
    /// @return     (some View) Objective row
    ///
    private func objective(_ row: StrikeObjective) -> some View {
        HStack(spacing: 8) {
            Image(systemName: row.avoided ? "arrow.uturn.right.circle" : row.outcome.symbol)
                .foregroundStyle(settings.ink.color)
                .accessibilityLabel(row.avoided ? "Avoided" : row.outcome.title)
            StrikeTitle(row: row, marker: settings.ink.color).lineLimit(1)
            Spacer(minLength: 0)
            if settings.importance {
                Text(String(repeating: "★", count: row.importance)).font(.caption)
                    .foregroundStyle(Color(red: 0.57, green: 0.35, blue: 0.03))
                    .accessibilityLabel("Importance \(row.importance) of 3")
            }
        }
    }


    ///
    /// @fcn        StrikePreview.body
    /// @brief      Show progress and the day's objectives on a framed white surface
    /// @details    Distinguish a first visit from a failed read and a completed board
    ///
    /// @return     (some View) Today preview
    ///
    var body: some View {
        let done = rows.filter { $0.outcome == .completed }.count
        let visible = rows.filter { settings.completed || $0.outcome != .completed }
        let hasMore = visible.count > StrikeRoll.previewCount
        let preview = hasMore && !expanded && !rolledUp
        let canExpand = rolledUp || preview
        let toggle = {
            if canExpand { expanded = true }
            rolledUp = !canExpand
        }
        let height = StrikeRoll.height(full: fullHeight, rolledUp: rolledUp, travel: travel)
        VStack(spacing: 0) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("Strike Plan").font(.headline)
                        Spacer()
                        if !rows.isEmpty { Text("\(done) of \(rows.count)").font(.subheadline.monospacedDigit()) }
                        Image(systemName: "arrow.up.right").font(.caption).accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    VStack(alignment: .leading, spacing: 0) {
                        VStack(alignment: .leading, spacing: 9) {
                            Divider()
                            if unreadable { Text("Couldn’t read today’s board.") }
                            else if rows.isEmpty {
                                Label("Write your first objective", systemImage: "pencil").font(.body)
                            }
                            ForEach(visible.prefix(StrikeRoll.previewCount)) { row in
                                objective(row)
                            }
                        }
                        if hasMore {
                            VStack(alignment: .leading, spacing: 9) {
                                ForEach(visible.dropFirst(StrikeRoll.previewCount)) { row in
                                    objective(row)
                                }
                            }
                            .padding(.top, 9)
                            .fixedSize(horizontal: false, vertical: true)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { extraHeight = $0 }
                            .frame(height: preview ? min(extraHeight, max(0, travel)) : nil, alignment: .top)
                            .clipped()
                            .accessibilityHidden(preview)
                            .animation(reduced || travel != 0 ? nil : .snappy(duration: 0.26), value: preview)
                        }
                        if !rows.isEmpty && done == rows.count { Text("Well done!").font(.headline).padding(.top, 9) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fullHeight = $0 }
                    .frame(height: !rolledUp && travel >= 0 ? nil : height, alignment: .top)
                    .clipped()
                    .accessibilityHidden(rolledUp)
                    .animation(reduced || travel != 0 ? nil : .snappy(duration: 0.26), value: height)
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("today.strikePlan")
            .accessibilityHint("Open Strike Plan")

            Color.clear.frame(height: 44)
                .overlay(alignment: .bottom) {
                    StrikeTray(color: settings.ink.color, finished: !rows.isEmpty && done == rows.count)
                }
                .overlay(alignment: .trailing) {
                    Image(systemName: canExpand ? "chevron.down" : "chevron.up")
                        .font(.system(size: 14, weight: .semibold))
                        .padding(.trailing, 16)
                }
                .contentShape(Rectangle())
                .highPriorityGesture(
                    DragGesture(minimumDistance: 6, coordinateSpace: .global)
                        .updating($travel) { value, state, _ in
                            state = value.translation.height
                        }
                        .onEnded { value in
                            let pullingMore = preview && value.translation.height > 0
                            let startClosed = rolledUp || pullingMore
                            let endClosed = StrikeRoll.destination(full: pullingMore ? extraHeight : fullHeight,
                                                                   rolledUp: startClosed,
                                                                   travel: value.translation.height,
                                                                   projected: value.predictedEndTranslation.height)
                            if startClosed != endClosed {
                                if !endClosed { expanded = true }
                                rolledUp = endClosed
                            }
                        }
                        .exclusively(before: TapGesture().onEnded { toggle() })
                )
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(canExpand ? "Roll out Strike Plan" : "Roll up Strike Plan")
                .accessibilityIdentifier("today.strikePlan.tray")
                .accessibilityAction { toggle() }
        }
        .foregroundStyle(Color.black.opacity(0.85))
        .background(Color(red: 1, green: 0.998, blue: 0.976), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(
            LinearGradient(colors: [.gray, .white, .gray], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 3)
            .allowsHitTesting(false))
        .shadow(color: .black.opacity(0.10), radius: 3, y: 3)
    }
}


///
/// Strike Board
///
/// @section    Purpose
///     Work through the ordered board and review earlier snapshots
///
struct StrikeBoard: View
{
    var defaults: UserDefaults = .standard
    let settings: StrikeSettings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.planningCalendarAccess) private var access
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var reading
    @Environment(\.controlSize) private var controls
    @State private var book = StrikeBook()
    @State private var day = PlanningDate.key(.now)
    @State private var today = PlanningDate.key(.now)
    @State private var ready = false
    @State private var editing: StrikeObjective?
    @State private var choosing = false
    @State private var opened: PlanningSearchResult?
    @State private var problem: String?
    @State private var showingDone = true
    @State private var mode = EditMode.inactive
    @State private var celebration = false
    @State private var noteTarget: StrikeObjective?
    @State private var note = ""

    ///
    /// @fcn        StrikeBoard.reload
    /// @brief      Refresh the board after navigation or a date change
    /// @details    Keep yesterday read-only if midnight passes during an edit
    ///
    /// @return     (Void) Reloads verified records
    ///
    private func reload() {
        today = PlanningDate.key(.now)
        do {
            book = try StrikeBook.load(from: defaults)
            ready = true
        } catch {
            ready = false
            problem = "Couldn’t read Strike Plan. Your saved boards were left alone."
        }
    }


    ///
    /// @fcn        StrikeBoard.commit(_:)
    /// @brief      Save only the active date and reject stale editors
    /// @details    Re-read storage after conflicts and preserve a successfully changed linked item
    ///
    /// @param[in]  next  Ordered objectives
    ///
    /// @return     (Void) Refreshes display state
    ///
    private func commit(_ next: [StrikeObjective]) {
        guard ready, day == PlanningDate.key(.now) else { reload(); return }
        do {
            try StrikeBook.save(next, day: day, replacing: book.days[day] ?? [], to: defaults)
            book.days[day] = next
        } catch {
            reload()
            problem = "Couldn’t save this board change. Please review the latest items and try again."
        }
    }


    ///
    /// @fcn        StrikeBoard.resolve(_:as:avoided:reason:)
    /// @brief      Commit a chosen outcome to the live item or local objective
    /// @details    Avoidance is daily context and never closes a linked item
    ///
    /// @param[in]  row  Visible objective
    /// @param[in]  value  Chosen outcome
    /// @param[in]  avoided  Local avoidance decision
    /// @param[in]  reason  Optional explanation
    ///
    /// @return     (Void) Saves the resulting snapshot
    ///
    private func resolve(_ row: StrikeObjective, as value: CardOutcome, avoided: Bool = false, reason: String = "") {
        guard ready, day == PlanningDate.key(.now), var rows = book.days[day],
              let index = rows.firstIndex(where: { $0.id == row.id }) else { reload(); return }
        var updated = row
        if let link = row.link, value != row.outcome {
            guard let access, let source = link.resolve(in: access.searchableItems),
                  source.card.outcome == row.outcome,
                  StrikeBook.apply(value, note: reason, source: source, access: access) else {
                problem = "The linked item changed, is locked or is unavailable. Check the original and try again."
                return
            }
        }
        updated.outcome = value
        updated.avoided = avoided
        updated.note = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        rows[index] = updated
        commit(rows)
        if book.days[day] == rows && value == .completed && rows.allSatisfy({ $0.outcome == .completed }) {
            celebration.toggle()
        }
    }


    ///
    /// @fcn        StrikeBoard.actions(_:)
    /// @brief      Offer familiar checkbox outcomes
    /// @details    Ask for optional context on Missed and Avoided
    ///
    /// @param[in]  row  Current objective
    ///
    /// @return     (some View) Outcome actions
    ///
    @ViewBuilder
    private func actions(_ row: StrikeObjective) -> some View {
        ForEach(CardOutcome.allCases, id: \.self) { outcome in
            Button(outcome == .completed ? "Strike complete" : outcome.title, systemImage: outcome.symbol) {
                if outcome == .missed {
                    note = row.outcome == .missed ? row.note : ""
                    var target = row
                    target.avoided = false
                    noteTarget = target
                } else { resolve(row, as: outcome) }
            }
            .disabled(outcome == row.outcome && !row.avoided && row.link != nil)
        }
        if row.outcome == .open {
            Button("Avoided", systemImage: "arrow.uturn.right.circle") {
                note = row.note
                var target = row
                target.avoided = true
                noteTarget = target
            }
        }
    }


    ///
    /// @fcn        StrikeBoard.line(_:sources:)
    /// @brief      Build one whiteboard line
    /// @details    Separate source navigation from the outcome menu and importance editing
    ///
    /// @param[in]  row  Visible entry
    /// @param[in]  sources  Eligible workspace items
    ///
    /// @return     (some View) Objective controls
    ///
    private func line(_ row: StrikeObjective, sources: [PlanningSearchResult]) -> some View {
        let current = day == today
        let source = row.link?.resolve(in: sources)
        let available = row.link == nil || source != nil
        let editable = current && available && source?.card.isEditingLocked != true && source?.card.isInactive != true
        let done = row.outcome == .completed
        let status = row.avoided ? "Avoided" : row.outcome.title
        return HStack(spacing: 6) {
            Button { resolve(row, as: done ? .open : .completed) } label: {
                Image(systemName: row.avoided ? "arrow.uturn.right.circle" : row.outcome.symbol)
                    .font(.title2).foregroundStyle(settings.ink.color)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(row.title), \(status)")
            .accessibilityHint("Tap to toggle completion. Hold for outcomes.")
            .contextMenu { if editable { actions(row) } }
            .accessibilityActions { if editable { actions(row) } }
            .disabled(!editable)
            Button {
                if let source { opened = source } else if row.link == nil { editing = row }
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    StrikeTitle(row: row, marker: settings.ink.color)
                    if row.avoided || (!done && row.outcome != .open) {
                        Text(status).font(.caption.bold())
                    }
                    if !row.note.isEmpty { Text(row.note).font(.footnote) }
                    if current && !available { Text("Original unavailable").font(.caption) }
                    if current && source?.card.isEditingLocked == true { Text("Locked").font(.caption) }
                }
                .foregroundStyle(.black.opacity(0.76))
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(!current || !available)
            if current {
                Menu {
                    Button("Edit objective", systemImage: "pencil") { editing = row }
                    if editable { Section("Outcome") { actions(row) } }
                    Button("Remove from Strike Plan", systemImage: "minus.circle", role: .destructive) {
                        commit((book.days[day] ?? []).filter { $0.id != row.id })
                    }
                } label: {
                    VStack(spacing: 3) {
                        if settings.importance { Text(String(repeating: "★", count: row.importance)).font(.caption) }
                        Image(systemName: "ellipsis")
                    }
                    .frame(minWidth: 44, minHeight: 44)
                    .foregroundStyle(Color(red: 0.46, green: 0.31, blue: 0.08))
                }
                .accessibilityLabel("Objective options, importance \(row.importance) of 3")
            } else if settings.importance {
                Text(String(repeating: "★", count: row.importance)).foregroundStyle(.brown).font(.caption)
            }
        }
        .listRowInsets(EdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 10))
        .listRowBackground(Color(red: 1, green: 0.998, blue: 0.976))
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            if editable {
                Button(done ? "Reopen" : "Strike", systemImage: done ? "arrow.uturn.backward" : "checkmark") {
                    resolve(row, as: done ? .open : .completed)
                }.tint(settings.ink.color)
            }
        }
    }


    ///
    /// @fcn        StrikeBoard.content(_:sources:)
    /// @brief      Lay out progress, objectives and navigation
    /// @details    Keep all entries visible while reordering and freeze historical dates
    ///
    /// @param[in]  rows  Resolved objectives
    /// @param[in]  sources  Live workspace items
    ///
    /// @return     (some View) Daily board
    ///
    private func content(_ rows: [StrikeObjective], sources: [PlanningSearchResult]) -> some View {
        let current = today == day
        let completed = rows.filter { $0.outcome == .completed }.count
        let finished = !rows.isEmpty && completed == rows.count
        let visible = rows.filter { !current || mode.isEditing || showingDone || $0.outcome != .completed }
        let name = finished ? LocalProfileStore.load(from: defaults)?.displayName.split(separator: " ").first.map(String.init) : nil
        return List {
            Section {
                ForEach(visible) { row in line(row, sources: sources) }
                    .onMove { indices, destination in
                        guard current, visible.count == rows.count else { return }
                        var next = rows
                        next.move(fromOffsets: indices, toOffset: destination)
                        commit(next)
                    }
                    .moveDisabled(!current || visible.count != rows.count)
                if rows.isEmpty {
                    Text(current ? "What would you like to accomplish today?" : "No objectives for this day.")
                        .foregroundStyle(.secondary)
                }
            } header: {
                VStack(alignment: .leading, spacing: 8) {
                    Text((PlanningDate.date(day) ?? .now).formatted(date: .complete, time: .omitted))
                    Text(finished ? "Well done\(name.map { ", " + $0 } ?? "")!" : "\(completed) of \(rows.count) accomplished")
                        .font(.headline).foregroundStyle(.primary)
                    ProgressView(value: Double(completed), total: Double(max(rows.count, 1))).tint(settings.ink.color)
                }.textCase(nil).padding(.bottom, 6)
            } footer: {
                StrikeTray(color: settings.ink.color, finished: finished).frame(maxWidth: .infinity)
            }
            if current {
                Section {
                    Button("Add objective", systemImage: "pencil") { editing = StrikeObjective(title: "") }
                    Button("Choose from your plans", systemImage: "link") { choosing = true }
                    if let date = PlanningDate.date(today), let prior = Calendar.current.date(byAdding: .day, value: -1, to: date) {
                        let earlier = book.days[PlanningDate.key(prior)] ?? []
                        let pending = earlier.filter { item in
                            item.outcome == .open && !rows.contains { $0.id == item.id || $0.origin == item.id ||
                                (item.link != nil && $0.link?.id == item.link?.id) }
                        }
                        if !pending.isEmpty {
                            DisclosureGroup("Bring forward from yesterday") {
                                ForEach(pending) { item in
                                    Button(item.title) { commit(rows + [item.carried()]) }
                                        .disabled(item.link != nil && item.link?.resolve(in: sources)?.card.outcome != .open)
                                }
                            }
                        }
                    }
                } footer: {
                    Text("Swipe right to strike. Hold the circle for outcomes. Edit to reorder. Linked outcomes update the original, except Avoided. Removing a link leaves the original in place.")
                }
            } else {
                Button("Return to today", systemImage: "sun.max") { day = today }
            }
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
            ToolbarItemGroup(placement: .primaryAction) {
                if current && rows.count > 1 {
                    Button(mode.isEditing ? "Finish" : "Edit") {
                        mode = mode.isEditing ? .inactive : .active
                    }
                }
                Menu {
                    if current {
                        Button(showingDone ? "Hide completed" : "Show completed") { showingDone.toggle() }
                    }
                    Button("Today", systemImage: "sun.max") { day = today }
                    Section("Earlier boards") {
                        ForEach(book.days.keys.filter { $0 < today }.sorted(by: >), id: \.self) { key in
                            Button(PlanningDate.date(key)?.formatted(date: .abbreviated, time: .omitted) ?? key) {
                                mode = .inactive
                                day = key
                            }
                        }
                    }
                } label: { Image(systemName: "ellipsis.circle") }
                .accessibilityLabel("Board options and history")
            }
        }
        .environment(\.editMode, $mode)
        .sensoryFeedback(.success, trigger: celebration)
    }


    ///
    /// @fcn        StrikeBoard.body
    /// @brief      Present the daily board with scoped editing sheets
    /// @details    Protect stale days and link to existing Card and Note destinations
    ///
    /// @return     (some View) Strike Plan navigation
    ///
    var body: some View {
        let sources = access?.searchableItems ?? []
        let saved = book.days[day] ?? []
        let rows = day == today ? saved.map { $0.refreshed(in: sources) } : saved
        NavigationStack {
            content(rows, sources: sources)
                .navigationTitle("Strike Plan")
                .navigationBarTitleDisplayMode(.inline)
                .disabled(!ready)
        }
        .onAppear { showingDone = settings.completed; reload() }
        .onChange(of: phase) { _, value in if value == .active { reload() } }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in reload() }
        .onChange(of: rows) { _, latest in
            if ready && day == today && latest != (book.days[day] ?? []) { commit(latest) }
        }
        .sheet(item: $editing) { item in
            StrikeObjectiveEditor(draft: item) { updated in
                var next = rows
                if let index = next.firstIndex(where: { $0.id == updated.id }) { next[index] = updated }
                else { next.append(updated) }
                commit(next)
            }
        }
        .sheet(isPresented: $choosing) {
            StrikeSourcePicker(sources: sources, selected: Set(rows.compactMap { $0.link?.id })) { source in
                commit(rows + [StrikeObjective(title: source.card.word, link: DailyPlanPriority(source), outcome: source.card.outcome)])
            }
        }
        .fullScreenCover(item: $opened, onDismiss: reload) { item in
            PlanReminderDestination(item: item) { opened = nil }
                .environment(\.dynamicTypeSize, reading)
                .environment(\.controlSize, controls)
        }
        .alert(noteTarget?.avoided == true ? "Avoided today" : "Missed today", isPresented: Binding(
            get: { noteTarget != nil }, set: { if !$0 { noteTarget = nil } }), presenting: noteTarget) { target in
            TextField("Optional note", text: $note)
            Button("Save") {
                resolve(target, as: target.avoided ? .open : .missed, avoided: target.avoided, reason: note)
            }
            Button("Cancel", role: .cancel) {}
        } message: { target in
            Text(target.avoided ? "This stays on today’s board. A linked item remains open." : "What got in the way?")
        }
        .alert("Strike Plan", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK") { problem = nil }
        } message: { Text(problem ?? "") }
    }
}


///
/// Strike Objective Editor
///
/// @section    Purpose
///     Edit one local title and its independent importance rating
///
private struct StrikeObjectiveEditor: View
{
    @State var draft: StrikeObjective
    let save: (StrikeObjective) -> Void
    @Environment(\.dismiss) private var dismiss

    ///
    /// @fcn        StrikeObjectiveEditor.body
    /// @brief      Capture an objective or adjust its stars
    /// @details    Linked titles remain owned by their original item
    ///
    /// @return     (some View) Objective form
    ///
    var body: some View {
        NavigationStack {
            Form {
                if draft.link == nil { TextField("Objective", text: $draft.title, axis: .vertical) }
                else { Text(draft.title) }
                Section("Importance") {
                    Picker("Importance", selection: $draft.importance) {
                        ForEach(1...3, id: \.self) { level in
                            Text(String(repeating: "★", count: level)).tag(level)
                                .accessibilityLabel("\(level) of 3")
                        }
                    }.pickerStyle(.segmented)
                }
            }
            .navigationTitle("Objective").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        draft.title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
                        save(draft)
                        dismiss()
                    }.disabled(draft.link == nil && draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }.presentationDetents([.medium, .large])
    }
}


///
/// Strike Source Picker
///
/// @section    Purpose
///     Choose an existing Card or Note without moving or duplicating it
///
private struct StrikeSourcePicker: View
{
    let sources: [PlanningSearchResult]
    let selected: Set<String>
    let add: (PlanningSearchResult) -> Void
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    ///
    /// @fcn        StrikeSourcePicker.body
    /// @brief      Search available open items
    /// @details    Disable already linked sources and show the original list for context
    ///
    /// @return     (some View) Searchable items
    ///
    var body: some View {
        let available = sources.filter {
            !$0.card.isOutsideActivePlan && !$0.card.isTitleChecked &&
            (query.isEmpty || $0.card.word.localizedCaseInsensitiveContains(query) || $0.listTitle.localizedCaseInsensitiveContains(query))
        }
        NavigationStack {
            List(available) { source in
                let linked = selected.contains(DailyPlanPriority(source).id)
                Button {
                    add(source)
                    dismiss()
                } label: {
                    HStack {
                        Image(systemName: linked ? "checkmark.circle" : source.card.presentation == .note ? "note.text" : "rectangle")
                        VStack(alignment: .leading) {
                            Text(source.card.word).foregroundStyle(.primary)
                            Text(DailyPlanPriority(source).location).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }.disabled(linked)
            }
            .overlay { if available.isEmpty { ContentUnavailableView("No open items", systemImage: "rectangle.stack") } }
            .searchable(text: $query, prompt: "Find a Card, Note or list")
            .navigationTitle("Choose an item").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}
