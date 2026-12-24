// -------------------------------------------------------------------------------------------------
// @file       ReviewRhythm.swift
// @brief      Daily and weekly review invitations and optional reminders
// @details    Retains normalized invitation times, dismissal history, and notification choices.
//             Derives prompts from saved review progress, reconciles system reminders, and routes
//             invitations into the existing review workflows without applying task decisions
//             automatically
//
// -------------------------------------------------------------------------------------------------
import SwiftUI
import UserNotifications


///
/// Identifies the kind of review invitation
///
/// @section    Purpose
///     Selects daily or weekly review navigation and leaves all content decisions to the user
///     inside that workflow
///
enum ReviewRhythmKind: String, Codable, CaseIterable
{
    case daily, weekly

    ///
    /// @fcn        ReviewRhythmKind.title
    /// @brief      Resolve title for ReviewRhythmKind
    /// @details    Distinguishes preparation for tomorrow from preparation for the coming week
    ///
    /// @return     (String) title
    ///
    var title: String           /* User-facing title */
    {
        self == .daily ? "Make room for tomorrow" : "Make room for the coming week"
    }

    ///
    /// @fcn        ReviewRhythmKind.message
    /// @brief      Resolve message for ReviewRhythmKind
    /// @details    Selects a review prompt appropriate to the daily or weekly interval
    ///
    /// @return     (String) message
    ///
    var message: String         /* User-facing status message */
    {
        self == .daily
        ? "Ready to decide what stays on the Table, goes into the Queue, or gets a day?"
        : "What in the Queue would you like to bring into the coming week?"
    }

    ///
    /// @fcn        ReviewRhythmKind.notificationID
    /// @brief      Resolve notification ID for ReviewRhythmKind
    /// @details    Namespaces the rhythm's raw value to keep daily and weekly requests distinct
    ///
    /// @return     (String) notification ID
    ///
    var notificationID: String          /* Notification ID */
    {
            "Plenact.ReviewRhythm." + rawValue
    }
}


///
/// Identifies a requested daily or weekly review
///
/// @section    Purpose
///     Pairs review kind with the represented date for sheet and notification navigation
///
struct ReviewRhythmRoute: Identifiable
{
    let id = UUID()                     /* Record UUID                 */
    let kind: ReviewRhythmKind          /* Content kind discriminator  */
    let date: Date                      /* Date used by this operation */
}


///
/// Retains review invitation and notification preferences
///
/// @section    Purpose
///     Stores local minute-of-day and weekday choices separately from in-app invitation and system
///     notification switches
///
struct ReviewRhythmPreferences: Codable, Equatable
{
    var dailyInvitations    = true              /* Daily invitations    */
    var weeklyInvitations   = true              /* Weekly invitations   */
    var dailyMinutes        = 20 * 60 + 30      /* Daily minutes        */
    var weeklyMinutes       = 18 * 60           /* Weekly minutes       */
    var weeklyWeekday       = 1                 // Calendar weekday: Sunday
    var dailyNotifications  = false             /* Daily notifications  */
    var weeklyNotifications = false             /* Weekly notifications */


    ///
    /// @fcn        ReviewRhythmPreferences.normalized
    /// @brief      Clamp review reminder choices to supported ranges
    /// @details    Normalizes day and minute values before they are used for invitations or
    ///             notification scheduling
    ///
    /// @return     (Self) constructed value
    ///
    func normalized() -> Self
    {
        var copy = self         /* Independent working copy */

        if !(0 ..< 1440).contains(copy.dailyMinutes)
        {
            copy.dailyMinutes = 1230
        }

        if !(0 ..< 1440).contains(copy.weeklyMinutes)
        {
            copy.weeklyMinutes = 1080
        }

        if !(1 ... 7).contains(copy.weeklyWeekday)
        {
            copy.weeklyWeekday = 1
        }

        return copy
    }
}


///
/// Persists and evaluates review invitations
///
/// @section    Purpose
///     Loads normalized settings, records dismissals, and determines eligible review prompts
///     against saved review progress
///
enum ReviewRhythmStore
{
    static let key           = "Plenact.ReviewRhythm.v1"                /* Persistence lookup key */
    static let dismissalsKey = "Plenact.ReviewRhythmDismissals.v1"      /* Dismissals key         */


    ///
    /// @fcn        ReviewRhythmStore.load(from:)
    /// @brief      Read review invitation preferences
    /// @details    Decodes the stored value and normalizes it, falling back to defaults when no
    ///             valid value is available
    ///
    /// @param[in]  defaults  Preferences store used for this operation
    ///
    /// @return     (ReviewRhythmPreferences) normalized decoded review timing or default invitation
    ///             preferences
    ///
    static func load(from defaults: UserDefaults = .standard) -> ReviewRhythmPreferences
    {
        guard let data = defaults.data(forKey: key),
        let value = try? JSONDecoder().decode(ReviewRhythmPreferences.self, from: data)
        else
        {
            return ReviewRhythmPreferences()
        }

        return value.normalized()
    }


    ///
    /// @fcn        ReviewRhythmStore.save(_:to:)
    /// @brief      Persist normalized review invitation preferences
    /// @details    Encodes the normalized value before replacing the preferences key
    ///
    /// @param[in]  value     Value to normalize, encode, or save as described above
    /// @param[in]  defaults  Preferences store used for this operation
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Explicit failures include `CocoaError(.fileReadCorruptFile)`. Errors from
    ///             throwing dependencies propagate unless handled within this operation
    ///
    static func save(_ value: ReviewRhythmPreferences, to defaults: UserDefaults = .standard) throws
    {
        if defaults.object(forKey: key) != nil
        {
            guard let data = defaults.data(forKey: key) else
            {
                throw CocoaError(.fileReadCorruptFile)
            }

            _ = try JSONDecoder().decode(ReviewRhythmPreferences.self, from: data)
        }

        defaults.set(try JSONEncoder().encode(value.normalized()), forKey: key)
    }


    ///
    /// @fcn        ReviewRhythmStore.periodID(_:date:calendar:)
    /// @brief      Identify the daily or weekly review period
    /// @details    Uses local calendar-day or week keys so invitation deferrals belong to the
    ///             intended review period
    ///
    /// @param[in]  kind      Date, review, or collection kind selecting this operation's behavior
    /// @param[in]  date      Represented date for the operation
    /// @param[in]  calendar  Calendar supplying local-day, time-zone, and week-boundary rules
    ///
    /// @return     (String) local daily or weekly period key for the requested review kind
    ///
    static func periodID(_ kind: ReviewRhythmKind, date: Date, calendar: Calendar) -> String
    {
        let key =       /* Local Week boundary key */
        kind == .daily ? PlanningDate.key(date, calendar: calendar) : PlanningDate.weekKey(date, calendar: calendar)

        return kind.rawValue + "|" + key + "|" + calendar.timeZone.identifier + "|" + String(calendar.firstWeekday)
    }


    ///
    /// @fcn        ReviewRhythmStore.isDue(_:now:preferences:calendar:completed:deferredUntil:)
    /// @brief      Check whether a review invitation should be shown now
    /// @details    Combines enabled timing, period completion, and an optional deferral rather than
    ///             automatically moving unfinished work
    ///
    /// @param[in]  kind           Date, review, or collection kind selecting this operation's
    ///                            behavior
    /// @param[in]  now            Reference time used instead of an implicit clock read
    /// @param[in]  preferences    User display and creation preferences
    /// @param[in]  calendar       Calendar supplying local-day, time-zone, and week-boundary rules
    /// @param[in]  completed      Whether the represented review period is already complete
    /// @param[in]  deferredUntil  Optional time before which the invitation should remain hidden
    ///
    /// @return     (Bool) true only when the enabled invitation time is reached and neither
    ///             completion nor deferral suppresses it
    ///
    static func isDue(
        _ kind:        ReviewRhythmKind,
        now:           Date,
        preferences:   ReviewRhythmPreferences,
        calendar:      Calendar,
        completed:     Bool,
        deferredUntil: Date?
    ) -> Bool
    {
        guard !completed, deferredUntil.map(
            {
                $0 <= now
            }) ?? true else
        {
            return false
        }

        let value   = preferences.normalized()                                                  /* Value being processed  */
        let minutes =                                                                           /* Minute count or offset */
            calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)

        switch kind
        {
        case .daily:
            return value.dailyInvitations && minutes >= value.dailyMinutes
        case .weekly:
            return value.weeklyInvitations && calendar.component(.weekday, from: now) == value.weeklyWeekday
            && minutes >= value.weeklyMinutes
        }
    }


    ///
    /// @fcn        ReviewRhythmStore.deferInvitation(_:date:calendar:until:defaults:)
    /// @brief      Record a review invitation deferral for its period
    /// @details    Stores the period identifier and requested future invitation time in the
    ///             supplied preferences store
    ///
    /// @param[in]  kind      Date, review, or collection kind selecting this operation's behavior
    /// @param[in]  date      Represented date for the operation
    /// @param[in]  calendar  Calendar supplying local-day, time-zone, and week-boundary rules
    /// @param[in]  until     Time at which the review invitation becomes eligible again
    /// @param[in]  defaults  Preferences store used for this operation
    ///
    /// @return     (Void) no return value
    ///
    static func deferInvitation(
        _ kind:   ReviewRhythmKind,
        date:     Date,
        calendar: Calendar,
        until:    Date,
        defaults: UserDefaults = .standard
    )
    {
        var values =                                    /* Values being processed */
        (defaults.data(forKey: dismissalsKey).flatMap
            {
                try? JSONDecoder().decode([String: Date].self, from: $0)
            })
        ?? [:]

        values[periodID(kind, date: date, calendar: calendar)] = until

        if values.count > 64
        {
            // The date component in each key retains recent periods, including permanent skips
            let keys = values.keys.sorted       /* Keys used by this operation */
            {
                ($0.split(separator: "|").dropFirst().first ?? "") > ($1.split(separator: "|").dropFirst().first ??
                    ""
                )
            } .prefix(64)

            values = values.filter
            {
                keys.contains($0.key)
            }
        }

        if let data = try? JSONEncoder().encode(values)
        {
            defaults.set(data, forKey: dismissalsKey)
        }
    }


    ///
    /// @fcn        ReviewRhythmStore.notificationRequests(_:)
    /// @brief      Build enabled daily and weekly notification requests
    /// @details    Uses normalized review timing and stable identifiers to produce repeating
    ///             calendar notifications without requesting permission itself
    ///
    /// @param[in]  value  Value to normalize, encode, or save as described above
    ///
    /// @return     ([UNNotificationRequest]) repeating requests for the enabled daily and weekly
    ///             reminders
    ///
    static func notificationRequests(_ value: ReviewRhythmPreferences) -> [UNNotificationRequest]
    {
        let value = value.normalized()          /* Value being processed */

        return ReviewRhythmKind.allCases.compactMap
        {
            kind in
            guard kind == .daily ? value.dailyNotifications : value.weeklyNotifications else
            {
                return nil
            }

            let minutes    =                                                    /* Minute count or offset  */
                kind == .daily ? value.dailyMinutes : value.weeklyMinutes
            var components = DateComponents()                                   /* Parsed value components */

            components.hour = minutes / 60;
            components.minute = minutes % 60

            if kind == .weekly
            {
                components.weekday = value.weeklyWeekday
            }

            // No explicit time zone: these reminders follow local wall-clock time
            let content = UNMutableNotificationContent()        /* Content being processed */

            content.title = kind.title
            content.body = kind.message
            content.sound = .default
            content.userInfo = ["plenactReview": kind.rawValue]

            return UNNotificationRequest(
                identifier: kind.notificationID, content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: true))
        }
    }
}


///
/// Coordinates review reminder notifications
///
/// @section    Purpose
///     Installs notification handling, reconciles requested reminders, and publishes a pending
///     review route without making review decisions automatically
///
@MainActor
final class ReviewRhythmNotifications: NSObject, ObservableObject, UNUserNotificationCenterDelegate
{
    static let shared = ReviewRhythmNotifications()     /* Shared operation value        */
    @Published var opensInspiration = false
    @Published var pending: ReviewRhythmRoute?          /* Operation awaiting completion */

    ///
    /// @fcn        ReviewRhythmNotifications.prepareForRemoval
    /// @brief      Prepare for removal
    /// @details    Uses `Task.sleep`
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Propagates errors from the throwing calls in prepareForRemoval
    ///
    func prepareForRemoval() async throws {
        while isReconciling { try await Task.sleep(for: .milliseconds(20)) }
        pending = nil
        opensInspiration = false
    }


    private var isReconciling  = false                  /* Reconciling state             */
    private var needsReconcile = false                  /* Needs reconcile               */


    ///
    /// @fcn        ReviewRhythmNotifications.install
    /// @brief      Install the review notification-center delegate
    /// @details    Makes this notification handler the delegate for the current notification center
    ///
    /// @return     (Void) no return value
    ///
    func install()
    {
        UNUserNotificationCenter.current().delegate = self
        PlanReminderNotifications.shared.install()
    }


    ///
    /// @fcn        ReviewRhythmNotifications.synchronize(requestPermission:)
    /// @brief      Reconcile enabled review reminders with notification permission
    /// @details    Requests authorization only for an explicit permitted action, serializes
    ///             overlapping reconciliation passes, rereads preferences, and replaces the stable
    ///             daily and weekly requests when authorized
    ///
    /// @param[in]  requestPermission  Whether this explicit user action may request notification
    ///                                authorization
    ///
    /// @return     (Bool) true when reminder synchronization succeeds under the current
    ///             authorization state
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    /// @note       Permission is requested only after an explicit Save with a reminder switch
    ///             enabled
    ///
    func synchronize(requestPermission: Bool = false) async throws -> Bool
    {
        let center             = UNUserNotificationCenter.current()             /* Layout center point          */
        let preferences        = ReviewRhythmStore.load()                       /* Planning and display choices */
        let wantsNotifications =                                                /* Wants notifications          */
            preferences.dailyNotifications || preferences.weeklyNotifications
        var status             =                                                /* Current operation status     */
            await center.notificationSettings().authorizationStatus

        if wantsNotifications && requestPermission && status == .notDetermined
        {
            _ = try await center.requestAuthorization(options: [.alert, .sound])
            status = await center.notificationSettings().authorizationStatus
        }

        // Serialize reconciliation, then read the latest saved choices again on a queued pass
        if isReconciling
        {
            needsReconcile = true;

            return status == .authorized || status == .provisional
        }

        isReconciling = true

        defer
        {
            isReconciling = false
        }

        repeat
        {
            needsReconcile = false

            center.removePendingNotificationRequests(withIdentifiers: ReviewRhythmKind.allCases.map(\.notificationID))

            let latest = ReviewRhythmStore.load()       /* Most recent retained value */

            if status == .authorized || status == .provisional || status == .ephemeral
            {
                for request in ReviewRhythmStore.notificationRequests(latest)
                {
                    try await center.add(request)
                }
            }
        }
        while needsReconcile
        return !wantsNotifications || status == .authorized || status == .provisional || status == .ephemeral
    }


    ///
    /// @fcn        ReviewRhythmNotifications.userNotificationCenter(_:didReceive:withCompletionHandler:)
    /// @brief      Handle a review notification-center callback
    /// @details    Routes notification responses to the matching review or supplies foreground
    ///             presentation options, and completes the system callback
    ///
    /// @param[in]  center             Notification center delivering the delegate callback
    /// @param[in]  response           User response to a delivered review notification
    /// @param[in]  completionHandler  System callback that must be completed after notification
    ///                                handling
    ///
    /// @return     (Void) no return value
    ///
    nonisolated func userNotificationCenter(
        _ center:                                UNUserNotificationCenter,
        didReceive response:                     UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    )
    {
        if response.notification.request.identifier == InspirationRhythm.identifier {
            Task { @MainActor in
                self.opensInspiration = true
                completionHandler()
            }
            return
        }
        if PlanReminderNotifications.event(from: response.notification.request.content.userInfo) != nil
        {
            Task { @MainActor in
                await PlanReminderNotifications.shared.handle(
                    info: response.notification.request.content.userInfo, action: response.actionIdentifier)
                completionHandler()
            }
            return
        }
        if let raw = response.notification.request.content.userInfo["plenactReview"] as? String,
        let kind = ReviewRhythmKind(rawValue: raw)
        {
            let date = response.notification.date       /* Date used by this operation */

            Task
            {
                @MainActor in

                self.pending = ReviewRhythmRoute(kind: kind, date: date)
            }
        }

        completionHandler()
    }


    ///
    /// @fcn        ReviewRhythmNotifications.userNotificationCenter(_:willPresent:withCompletionHandler:)
    /// @brief      Handle a review notification-center callback
    /// @details    Routes notification responses to the matching review or supplies foreground
    ///             presentation options, and completes the system callback
    ///
    /// @param[in]  center             Notification center delivering the delegate callback
    /// @param[in]  notification       Review notification delivered while the application is active
    /// @param[in]  completionHandler  System callback that must be completed after notification
    ///                                handling
    ///
    /// @return     (Void) no return value
    ///
    nonisolated func userNotificationCenter(
        _ center:                                UNUserNotificationCenter,
        willPresent notification:                UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    )
    {
        completionHandler([.banner, .sound])
    }
}


///
/// Presents eligible review invitations in Today
///
/// @section    Purpose
///     Combines retained settings, dismissal history, and daily or weekly progress, then delegates
///     opening and settings navigation
///
struct ReviewRhythmPanel: View
{
    let onOpen:      (ReviewRhythmRoute) -> Void                                        /* Open the selected destination */
    let onSettings:  ()                  -> Void                                        /* Settings callback             */
    var defaults:    UserDefaults = .standard                                           /* Preference storage domain     */
    var nowOverride: Date?        = nil                                                 /* Now override                  */
    @State private var showsAllClear = false
    @Environment(\.planningCalendarAccess) private var access                           /* Checked calendar operations   */
    @AppStorage(ReviewRhythmStore.key) private var preferencesData          =           /* Preferences data              */
        Data()
    @AppStorage(ReviewRhythmStore.dismissalsKey) private var dismissalsData =           /* Dismissals data               */
        Data()
    @AppStorage(DailyPlanStore.key) private var dailyData                   =           /* Daily data                    */
        Data()
    @AppStorage(WeeklyReviewStore.key) private var weeklyData               =           /* Weekly data                   */
        Data()

    ///
    /// @fcn        ReviewRhythmPanel.calendar
    /// @brief      Resolve calendar for ReviewRhythmPanel
    /// @details    Returns `access?.document.calendar ?? .current`
    ///
    /// @return     (Calendar) calendar
    ///
    private var calendar: Calendar      /* Date calculation calendar */
    {
        access?.document.calendar ?? .current
    }


    ///
    /// @fcn        ReviewRhythmPanel.due(_:at:)
    /// @brief      Determine whether this panel should invite a review
    /// @details    Combines the current period's saved completion and deferral state with the
    ///             shared review-rhythm timing rules
    ///
    /// @param[in]  kind  Date, review, or collection kind selecting this operation's behavior
    /// @param[in]  now   Reference time used instead of an implicit clock read
    ///
    /// @return     (Bool) true if the current review period is eligible for an invitation
    ///
    private func due(_ kind: ReviewRhythmKind, at now: Date) -> Bool
    {
        let completed: Bool     /* Completion state */

        if kind == .daily
        {
            completed =
            (try? DailyPlanStore.load(from: defaults).plans[PlanningDate.key(now, calendar: calendar)]?
                .eveningReview?.completedAt) != nil
        }
        else
        {
            let id =                                                    /* Record or view identity */
                WeeklyReviewRecord(date: now, calendar: calendar).id

            completed = (try? WeeklyReviewStore.load(from: defaults).records[id]?.completedAt) != nil
        }

        let deferred =                  /* Work postponed until dismissal */
        (try? JSONDecoder().decode(
            [String: Date].self, from: defaults.data(forKey: ReviewRhythmStore.dismissalsKey) ?? Data()))? [
        ReviewRhythmStore.periodID(kind, date: now, calendar: calendar)]

        return ReviewRhythmStore.isDue(
            kind, now: now, preferences: ReviewRhythmStore.load(from: defaults), calendar: calendar,
            completed: completed, deferredUntil: deferred)
    }


    ///
    /// @fcn        ReviewRhythmPanel.body
    /// @brief      Build the review rhythm panel interface
    /// @details    Includes “Close the loop”, “Review now” and “Remind me here in one hour” in the
    ///             rendered content
    ///
    /// @return     (some View) review rhythm panel content
    ///
    var body: some View         /* Review Rhythm Panel layout */
    {
        TimelineView(.everyMinute)
        {
            timeline in

            let now = nowOverride ?? timeline.date      /* Current reference instant */

            let dueKinds = ReviewRhythmKind.allCases.filter { due($0, at: now) }

            VStack(alignment: .leading, spacing: 12)
            {
                Button
                {
                    if let kind = dueKinds.first
                    {
                        onOpen(ReviewRhythmRoute(kind: kind, date: now))
                    }
                    else
                    {
                        showsAllClear = true
                    }
                }
                label:
                {
                    VStack(alignment: .leading, spacing: 10)
                    {
                        Label("Close the loop", systemImage: "arrow.triangle.2.circlepath")
                        .font(.headline)
                        Text("Plans can change. Give unfinished things a next step when you’re ready")
                        .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(dueKinds.isEmpty ? "Check your review status" : "Open the next review")

                ForEach(dueKinds, id: \.self)
                {
                    kind in
                    VStack(alignment: .leading, spacing: 8)
                    {
                        Text(kind.title).font(.headline)
                        Text(kind.message).font(.subheadline).foregroundStyle(.secondary)
                        HStack
                        {
                            Button("Review now")
                            {
                                onOpen(ReviewRhythmRoute(kind: kind, date: now))
                            }
                            .buttonStyle(.borderedProminent)
                            Spacer()
                            Menu("Later", systemImage: "ellipsis")
                            {
                                Button("Remind me here in one hour")
                                {
                                    ReviewRhythmStore.deferInvitation(
                                        kind, date: now, calendar: calendar,
                                        until: now.addingTimeInterval(3600), defaults: defaults)
                                }

                                Button(kind == .daily ? "Skip today" : "Skip this week")
                                {
                                    ReviewRhythmStore.deferInvitation(
                                        kind, date: now, calendar: calendar, until: .distantFuture, defaults: defaults)
                                }
                            }
                        }
                    } .padding(14).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                }

                HStack
                {
                    Menu("Planning rhythm", systemImage: "arrow.triangle.2.circlepath")
                    {
                        Button("Review On the Table now")
                        {
                            onOpen(ReviewRhythmRoute(kind: .daily, date: now))
                        }

                        Button("Review In the Queue now")
                        {
                            onOpen(ReviewRhythmRoute(kind: .weekly, date: now))
                        }

                        Button("Review invitations & reminders", action: onSettings)
                    } .frame(minHeight: 44)
                    Spacer()
                } .font(.subheadline)
            }
        }
        .alert("You’re all clear", isPresented: $showsAllClear)
        {
            Button("Got it", role: .cancel) { }
        }
        message:
        {
            Text("No review invitations are waiting right now. You can still start a review from Planning rhythm whenever you’re ready")
        }
    }
}


///
/// Resolves a review invitation to its editor
///
/// @section    Purpose
///     Opens daily evening review or weekly review with the route's date and the workspace calendar
///     context
///
struct ReviewRhythmDestination: View
{
    let route: ReviewRhythmRoute                                        /* Requested navigation destination */
    @Environment(\.planningCalendarAccess) private var access           /* Checked calendar operations      */

    ///
    /// @fcn        ReviewRhythmDestination.body
    /// @brief      Build the review rhythm destination interface
    /// @details    Composes `TodayPlanView` and `WeeklyReviewView` for ReviewRhythmDestination
    ///
    /// @return     (some View) review rhythm destination content
    ///
    var body: some View         /* Review Rhythm Destination layout */
    {
        if route.kind == .daily
        {
            TodayPlanView(date: route.date, calendar: access?.document.calendar ?? .current, opensEveningReview: true)
        }
        else
        {
            WeeklyReviewView(date: route.date, calendar: access?.document.calendar ?? .current)
        }
    }
}


///
/// Edits review invitation and reminder settings
///
/// @section    Purpose
///     Retains a local preferences draft, requests notification reconciliation on save, and keeps
///     failures visible for retry
///
struct ReviewRhythmSettingsView: View
{
    @Environment(\.dismiss) private var dismiss                         /* Close the current presentation */
    @State private var preferences = ReviewRhythmStore.load()           /* Planning and display choices   */
    @State private var saving      = false                              /* Save operation in progress     */
    @State private var error: String?                                   /* Reported operation failure     */


    ///
    /// @fcn        ReviewRhythmSettingsView.time(_:)
    /// @brief      Expose a stored minute-of-day setting as a date binding
    /// @details    Converts between the selected time and the review preference key path for the
    ///             settings time picker
    ///
    /// @param[in]  key  Key path selecting the editable preference or optional contextual callback
    ///
    /// @return     (Binding<Date>) date binding converting the stored review minute-of-day value
    ///             for the time picker
    ///
    private func time(_ key: WritableKeyPath<ReviewRhythmPreferences, Int>) -> Binding<Date>
    {
        Binding(
            get:
            {
                Calendar.current.date(
                    bySettingHour: preferences[keyPath: key] / 60,
                    minute: preferences[keyPath: key] % 60, second: 0, of: .now) ?? .now
            },
            set:
            {
                date in

                preferences[keyPath: key] =
                Calendar.current.component(.hour, from: date) * 60 + Calendar.current.component(.minute, from: date)
            })
    }


    ///
    /// @fcn        ReviewRhythmSettingsView.body
    /// @brief      Build the review rhythm settings view interface
    /// @details    Includes “Daily · On the Table”, “Offer an evening review on Today” and “Send an
    ///             evening notification” in the rendered content
    ///
    /// @return     (some View) review rhythm settings view content
    ///
    var body: some View         /* Review reminder controls */
    {
        NavigationStack
        {
            Form
            {
                Section("Daily · On the Table")
                {
                    Toggle("Offer an evening review on Today", isOn: $preferences.dailyInvitations)
                    PlenactScheduleValueField(title: "Evening time", date: time(\.dailyMinutes),
                        kind: .constant(.time), allowsPrecisionSelection: false)
                    Toggle("Send an evening notification", isOn: $preferences.dailyNotifications)
                }

                Section("Weekly · In the Queue")
                {
                    Toggle("Offer a weekly review on Today", isOn: $preferences.weeklyInvitations)
                    Picker("Review day", selection: $preferences.weeklyWeekday)
                    {
                        ForEach(1 ... 7, id: \.self)
                        {
                            Text(Calendar.current.weekdaySymbols[$0 - 1]).tag($0)
                        }
                    }

                    PlenactScheduleValueField(title: "Weekly time", date: time(\.weeklyMinutes),
                        kind: .constant(.time), allowsPrecisionSelection: false)
                    Toggle("Send a weekly notification", isOn: $preferences.weeklyNotifications)
                }

                Section
                {
                    Text(
                        """
                        Invitations help you decide; they never move or complete an item. Keep \
                        work, choose another day, return it to the Queue, or let it go. Neither \
                        list has to be empty.
                        """
                    )
                    Text(
                        """
                        Notifications are optional and use local time. They repeat at your chosen \
                        times, even if you already reviewed or skipped the in-app invitation. \
                        Later postpones only the invitation on Today. Nothing is sent to another \
                        person
                        """
                    )
                    .foregroundStyle(.secondary)
                }

                if let error
                {
                    Section
                    {
                        Text(error).foregroundStyle(.secondary)
                        Button("Open iOS notification settings")
                        {
                            if let url = URL(string: UIApplication.openSettingsURLString)
                            {
                                UIApplication.shared.open(url)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Review rhythm").navigationBarTitleDisplayMode(.inline)
            .disabled(saving)
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction)
                {
                    Button("Cancel")
                    {
                        dismiss()
                    } .disabled(saving)
                }

                ToolbarItem(placement: .confirmationAction)
                {
                    Button("Save")
                    {
                        saving = true

                        Task
                        {
                            @MainActor in
                            defer
                            {
                                saving = false
                            }

                            do
                            {
                                try ReviewRhythmStore.save(preferences)
                                if try await ReviewRhythmNotifications.shared.synchronize(requestPermission: true)
                                {
                                    dismiss()
                                }
                                else
                                {
                                    error =

                                            """
                                            Your choices are saved. iOS notifications are not \
                                            allowed; invitations on Today still work. You can \
                                            allow notifications in iOS Settings or turn the \
                                            notification switches off
                                            """
                                }
                            }
                            catch
                            {
                                self.error =

                                        """
                                        Could not finish saving reminders: \
                                        \(error.localizedDescription). Your Cards and Notes are \
                                        unchanged
                                        """
                            }
                        }
                    } .disabled(saving)
                }
            }
            .interactiveDismissDisabled(saving)
        }
    }
}
