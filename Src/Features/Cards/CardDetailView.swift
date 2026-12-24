// -------------------------------------------------------------------------------------------------
// @file       CardDetailView.swift
// @brief      Card and Note detail composition and retained editor state
// @details    Owns the working presentation and synchronization context; focused extensions provide
//             mutation and section rendering behavior
//
// -------------------------------------------------------------------------------------------------
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers


///
/// Identifies a checklist's requested position within its card
///
/// @section    Purpose
///     Represent adjacent and absolute checklist move operations
///
/// @note       Boundary actions are disabled in ChecklistBlock when no movement is possible
///
enum ChecklistMoveDirection
{
    case top
    case up
    case down
    case bottom
}


// -------------------------------------- MARK: - Card Detail View ------------------------------ //


///
/// Defines checklist link candidates in the environment
///
/// @section    Purpose
///     Defaults to an empty set of Cards until the owning workspace injects eligible canonical link
///     destinations
///
struct ChecklistCandidatesKey: EnvironmentKey
{
    static let defaultValue: [KanbanCard] = []          /* Fallback environment value */
}


///
/// Supplies checklist link candidates to Card editors
///
/// @section    Purpose
///     Injects the currently eligible canonical Cards without coupling checklist controls to a
///     particular owner store
///
extension EnvironmentValues
{
    ///
    /// @fcn        EnvironmentValues.checklistLinkCandidates
    /// @brief      Resolve checklist link candidates for EnvironmentValues
    /// @details    Uses `ChecklistCandidatesKey` as the environment key for reading and writing
    ///             this value
    ///
    /// @return     ([KanbanCard]) checklist link candidates
    ///
    var checklistLinkCandidates: [KanbanCard]           /* Checklist link candidates */
    {
        get
        {
            self[ChecklistCandidatesKey.self]
        }

        set
        {
            self[ChecklistCandidatesKey.self] = newValue
        }
    }
}


///
/// Presents and edits the complete Card or Note record
///
/// @section    Purpose
///     Coordinates writing, checklists, dates, attachments, appearance, reactions, and importance
///     through owner callbacks; locked content uses a read-only presentation
///
struct CardDetailView: View
{
    @Environment(\.inheritedSubtitleItalic) private var inheritedSubtitleItalic     /* Inherited subtitle styling     */


    @Environment(\.cardKeyboardNavigation) var keyboardNavigation                   /* Keyboard navigation            */
    @State var keyboardContextID = UUID()                                           /* Keyboard context ID            */
    @Environment(\.workspaceItemToolbarVisibility) private var workspaceItemToolbarVisibility
    @Environment(\.detailUndoContext) private var detailUndoContext
    @Environment(\.accessibilityReduceMotion) private var reduceToolbarMotion
    @State private var itemToolbar = ItemToolbarVisibility()

    ///
    /// @fcn        CardDetailView.toolbarPresentation
    /// @brief      Resolve toolbar presentation for CardDetailView
    /// @details    Returns `displayFormat == .divider ? nil : presentation`
    ///
    /// @return     (ItemPresentation?) toolbar presentation when available
    ///
    private var toolbarPresentation: ItemPresentation?
    {
        displayFormat == .divider ? nil : presentation
    }

    @Environment(\.planningCalendarAccess)  var checklistTypePlanningAccess         /* Checklist type planning access */
    @Environment(\.checklistLinkCandidates) var checklistLinkCandidates             /* Checklist link candidates      */
    @Environment(\.cardMovementSource)      var checklistCollectionID               /* Checklist collection ID        */
    @Environment(\.libraryItemOpened)       var libraryItemOpened                   /* Library item opened            */
    @Environment(\.libraryImportance)       var libraryImportance                   /* Library importance             */

    @State var completedEditingSession = CompletedItemEditingSession()

    ///
    /// @fcn        CardDetailView.completedEditApproved
    /// @brief      Check the completed edit approved condition for CardDetailView
    /// @details    Sets `completedEditingSession.approved` before returning
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var completedEditApproved: Bool
    {
        get { completedEditingSession.approved }
        nonmutating set { completedEditingSession.approved = newValue }
    }

    @State var showsCompletedEditConfirmation = false
    @State var pendingCompletedEdit: (() -> Void)?

    ///
    /// @fcn        CardDetailView.requiresCompletedEditConfirmation
    /// @brief      Check the requires completed edit confirmation condition for CardDetailView
    /// @details    Uses `CompletedItemEditingPolicy.requiresConfirmation`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var requiresCompletedEditConfirmation: Bool
    {
        CompletedItemEditingPolicy.requiresConfirmation(completed: titleChecked,
            approved: completedEditApproved, locked: isEditingLocked, divider: displayFormat == .divider)
    }

    ///
    /// @fcn        CardDetailView.requestCompletedEdit(_:)
    /// @brief      Handle request completed edit for CardDetailView
    /// @details    Sets `pendingCompletedEdit` and `showsCompletedEditConfirmation` before
    ///             returning
    ///
    /// @param[in]  action  Callback for action
    ///
    /// @return     (Void) No return value
    ///
    func requestCompletedEdit(_ action: @escaping () -> Void = {})
    {
        if requiresCompletedEditConfirmation
        {
            pendingCompletedEdit = action
            showsCompletedEditConfirmation = true
        }
        else { action() }
    }


    @State var showsActivitySaveFailure = false
    @State var isActivityCollapsed      = false                                 /* Activity Collapsed state       */
    @State var startIntent:        PlenactSchedule.Intent
    @State var finishIntent:       PlenactSchedule.Intent
    @State var startDateKind:      CardDateKind                                 /* Start date kind                */
    @State var dueDateKind:        CardDateKind                                 /* Due date kind                  */
    @State var showsDueDateInList: Bool                                         /* Due Date In List visibility    */
    @State var sectionLayout:      CardSectionLayout                            /* Section layout                 */
    @AppStorage(CompletedCardSectionPolicy.key) private var hidesEmptyCompletedSections = true
    @AppStorage(CardContentExpansionPolicy.key) var expandsSectionsOnAdd = true
    @State var sectionExpansionRequests: [CardSection: Int] = [:]
    @State var showsLayoutEditor = false                                        /* Layout Editor visibility       */
    @Environment(\.workspaceBottomBarHeight) var workspaceBottomBarHeight       /* Workspace bottom bar height    */
    @Environment(\.workspaceBottomBarTopInset) private var workspaceBottomBarTopInset


    // ----------------------------------- MARK: - Date Field Enum ------------------------------ //

    ///
    /// Identifies the date field currently edited by the date picker
    ///
    /// @section    Purpose
    ///     Distinguish a card's start date from its due date
    ///
    enum DateField: String, Identifiable, Equatable
    {
        case start      /* Start date field for the card */
        case due        /* Due date field for the card   */

        ///
        /// @fcn        CardDetailView.DateField.id
        /// @brief      Identify the date field being edited
        /// @details    Uses the raw enum value for stable date-sheet identity
        ///
        /// @return     (String) start or due field identity
        ///
        /// @post       Date state remains unchanged
        ///
        var id: String      /* Record or view identity    */
        {
            rawValue
        }                   /* Stable date-field identity */


        ///
        /// @fcn        CardDetailView.DateField.title
        /// @brief      Resolve the date field's display label
        /// @details    Supplies the heading used by date rows and picker sheets
        ///
        /// @return     (String) Start date or Due date label
        ///
        /// @post       No date or presentation state changes
        ///
        var title: String       /* User-facing title            */
        {                       /* User-facing date-field label */
            switch self
            {
                case .start:
                    return "Start date"
                case .due:
                    return "Due date"
            }
        }
    }


    ///
    /// Identifies the modal sheet currently presented by the card detail view
    ///
    /// @section    Purpose
    ///     Distinguish date-picker presentation from the card-member management sheet
    ///
    /// @note       The date case carries the specific start or due date field to edit
    ///
    enum ActiveSheet: Identifiable
    {
        case expectedWindow
        case date(DateField)                 /* Date picker sheet for editing a specific date field */
        case location
        case editHistory
        case completionReflection
        case planReminder
        case reactions
        case members                                    /* Card member management sheet             */
        case labels                                     /* Card label library and assignment picker */
        case attachmentSources                          /* Attachment source chooser                */
        case noteAttachments
        case appearance
        case cover
        case addDrawing(DrawingCaptureDraft)            /* New drawing attached only after Done      */
        case addLink                                    /* Manual web-link entry sheet               */
        case attachmentPreview(KanbanAttachment)        /* Preview of an attached photo              */
        case actionDetail(UUID, UUID)                   /* Checklist and item IDs for reduced detail */


        ///
        /// @fcn        CardDetailView.ActiveSheet.id
        /// @brief      Identify a card-detail modal and its associated destination
        /// @details    Combines the presentation kind with date, attachment, or checklist/item
        ///             identity where needed so distinct destinations remain distinguishable
        ///
        /// @return     (String) stable sheet-destination identity
        ///
        /// @post       No sheet is presented or dismissed by this lookup
        ///
        var id: String                  /* Record or view identity              */
        {                               /* Stable identity for the active sheet */
            switch self
            {
            case .expectedWindow:
                            "expected-window"
            case .date(let field):
                            "date-\(field.id)"          /* Selected date field  */
            case .location:
                            "location"
            case .planReminder:
                            "planReminder"
            case .completionReflection:
                            "completionReflection"
            case .editHistory:
                            "editHistory"
            case .reactions:
                            "reactions"
            case .members:
                            "members"
            case .labels:
                            "labels"
            case .attachmentSources:
                            "attachment-sources"
            case .noteAttachments:
                            "note-attachments"
            case .cover:
                            "cover"
            case .appearance:
                            "appearance"
            case .addLink:
                            "add-link"
            case .addDrawing(let draft):
                            "add-drawing-\(draft.id.uuidString)"
            case .attachmentPreview(let attachment):
                                    "attachment-\(attachment.id.uuidString)"    /* Previewed attachment            */
            case .actionDetail(let checklistID, let itemID):                                            /* Owning checklist and action IDs */
                                    "action-detail-\(checklistID.uuidString)-\(itemID.uuidString)"
            }
        }
    }


    ///
    /// Stable identifiers and display copy for the card's generated activity entries
    ///
    /// @section    Purpose
    ///     Keep generated activity text identifiable so a user's deletion remains associated with
    ///     the card
    ///
    enum GeneratedActivity: String, CaseIterable, Identifiable
    {
        case addedCard          /* Card was added to the board           */
        case createdCard        /* Card was created on the board         */
        case initialComment     /* Initial comment was added to the card */

        ///
        /// @fcn        CardDetailView.GeneratedActivity.id
        /// @brief      Identify a generated activity entry for dismissal
        /// @details    Uses the raw case value stored in the card's dismissed-activity set
        ///
        /// @return     (String) generated-entry identity
        ///
        /// @post       No activity dismissal is recorded
        ///
        var id: String      /* Record or view identity            */
        {
            rawValue
        }                   /* Stable generated-activity identity */


        ///
        /// @fcn        CardDetailView.GeneratedActivity.text(for:actorName:)
        /// @brief      Generate the display text for an activity entry
        /// @details    Resolves this activity type into user-visible copy using the selected card's
        ///             title and list
        ///
        /// @param[in]  card       Card whose activity feed is being rendered
        /// @param[in]  actorName  Current user name shown as the activity actor
        ///
        /// @return     (String) display text for this generated activity entry
        ///
        /// @pre        card contains the identity and list details used by the activity message
        /// @post       No card or activity state is modified
        ///
        func text(for card: KanbanCard, actorName: String) -> String
        {
            switch self
            {
                case .addedCard:
                    return "\(actorName) added \(card.word) to this card"
                case .createdCard:
                    return "\(actorName) created this card in \(card.listTitle)"
                case .initialComment:
                    return "\(actorName): \"This is going to be surprisingly useful.\""
            }
        }
    }


    ///
    /// Selection modes available for the card's Activity feed
    ///
    /// @section    Purpose
    ///     Control whether the feed displays all entries, comments, or generated card activity
    ///
    /// @note       This filter is presentation state and is not persisted with the card
    ///
    enum ActivityFilter: String, CaseIterable, Identifiable
    {
        case all                /* All activity entries for the card       */
        case comments           /* User-added comments for the card        */
        case cardActivity       /* Generated activity entries for the card */

        ///
        /// @fcn        CardDetailView.ActivityFilter.id
        /// @brief      Identify an activity display filter
        /// @details    Uses the enum raw value for picker identity
        ///
        /// @return     (String) stable filter identity
        ///
        /// @post       The selected filter remains unchanged
        ///
        var id: String      /* Record or view identity         */
        {
            rawValue
        }                   /* Stable activity-filter identity */


        ///
        /// @fcn        CardDetailView.ActivityFilter.title
        /// @brief      Name the selected activity scope
        /// @details    Supplies readable labels for all entries, comments, or generated card
        ///             activity
        ///
        /// @return     (String) filter display title
        ///
        /// @post       No activity records are filtered or modified by this lookup
        ///
        var title: String       /* User-facing title                 */
        {                       /* User-facing activity-filter label */
            switch self
            {
            case .all:
                            "All Activity"
            case .comments:
                            "Comments"
            case .cardActivity:
                            "Card Activity"
            }
        }
    }


    ///
    /// Identifies which editable card field currently has focus
    ///
    /// @section    Purpose
    ///     Keep text-field focus state explicit across title, subtitle, description, and comment
    ///     entry
    ///
    enum EditableField: Hashable
    {
        case title              /* The title field is being edited       */
        case subtitle           /* The subtitle field is being edited    */
        case description        /* The description field is being edited */
        case comment            /* The comment field is being edited     */
    }


    @State var lastSavedHistoryCard: KanbanCard                                 /* Accepted local snapshot for history and save grouping    */

    let card:                  KanbanCard                                       /* The kanban card being displayed in detail                */
    let listedOnDate:          Date?                                            /* Listed on date                                           */

    @Binding var labelLibrary: LabelLibrary                                     /* Shared label catalog available to every card             */

    let availableLists:        [KanbanList]                                     /* Other lists that can receive this card                   */
    let memberColors:          [String: Color]                                  /* Shared icon colors keyed by normalized member name       */
    let currentUserName:       String                                           /* Current actor name shown in card activity                */

    @Binding var savedCardIDs: Set<Int>                                         /* Local identities saved for quick access                  */

    let onSaveChecked:       ((KanbanCard) -> Bool)?
    let onReturnChecked:     ((KanbanCard, UUID?, Bool) -> Bool)?
    let focusesNewNoteTitle: Bool

    @State private var didFocusNewNoteTitle = false

    let onTitleToggle:         ((KanbanCard) -> Void)?                          /* Callback invoked when the card title checkbox is toggled */
    let onMoveToList:          ((Int)        -> Void)?                          /* Callback invoked to move the card to a selected list     */
    let personalCollectionID:  UUID?                                            /* Original personal collection owning this detail session  */

    @Environment(\.studioCardSurface) private var inheritedStudioSurface        /* List or Board artwork                                    */
    @Environment(\.cardMovementAccess) var cardMovementAccess                   /* Card movement access                                     */

    let availablePersonalLists: [PersonalCollection]                            /* Personal Lists offered as Note movement destinations     */
    let onMoveNoteToPersonalList:                                               /* Move note to personal list callback                      */
    ((KanbanCard, UUID, UUID)                  -> KanbanCard?)?                 /* Moves the Note and returns its destination-local record  */
    let onUpdateMovedNote: ((UUID, KanbanCard) -> Bool)?                        /* Persists edits after the Note changes collections        */
    let onArchiveMovedNote:                                                     /* Archive moved note callback                              */
    ((UUID, KanbanCard)                        -> Bool)?                        /* Archives the Note in its current collection              */
    let onDeleteMovedNote: ((UUID, KanbanCard) -> Bool)?                        /* Permanently removes the Note from its current collection */
    let onToggleMovedNoteBookmark:                                              /* Toggle moved note bookmark callback                      */
    ((UUID, Int, Bool) -> Bool)?                                                /* Persists the relocated Note's saved state                */
    /// Optional callback that archives the latest synchronized card snapshot
    let onArchive: (() -> Bool)?        /* Archives the record through its original owner */
    /// Optional callback permanently deleting this card and its caller-owned content
    let onDelete: (() -> Bool)?         /* Save-first removal; false keeps the editor and drafts open */

    @Environment(\.dismiss) var dismiss                 /* Dismiss action for the card detail view                    */
    @State var richTextFocusedField: EditableField?     // UIKit editors retain focus independently of SwiftUI text fields
    @State var completionSuggestion: CompletionReflectionRequest?
    @State var pastDayCompletion:    PastDayCompletionRequest?
    @State var editingHeaderField:   EditableField?     /* Editing header field                                       */
    @FocusState var focusedField:    EditableField?     /* current focused editable field within the card detail view */

    @State var checklists:               [KanbanChecklist]                              /* The checklist groups associated with the selected card       */
    @State var checklistToFocus:         UUID?                                          /* Newly added checklist whose first item should be focused     */
    @State var titleChecked:             Bool                                           /* Whether the card title itself is checked                     */
    @State var showsReactionsInPreviews: Bool?                                          /* Reactions In Previews visibility                             */
    @State var reactions:                [ItemEmojiReaction]?                           /* Stored item reactions                                        */
    @State var reactionAuthorID              = LocalReactionIdentity.current()          /* Reaction author ID                                           */
    @State private var showsFocusTitleEditor = false
    @State private var showsMissedEditor = false
    @State private var missedDraft = ""
    @State private var focusTitleDraft       = ""
    @StateObject var textSaves               = TextEditSaveScheduler()
    @State var titleText:  String                                                       /* Editable card title displayed in the detail header           */
    @State var appearance: ItemAppearance?                                              /* Resolved appearance choices                                  */
    @State var showsAppearanceCover = false                                             /* Appearance Cover visibility                                  */
    @State var subtitleText:       String                                               /* Editable card subtitle displayed in the detail header        */
    @State var proposedStartDestination: Date?
    @State private var manuallyMovedNewNote = false
    @State var showsStartDestinationChoice = false
    @State var startDate:          Date?                                                /* Optional start date for the selected card                    */
    @State var locationOptions:    [String]
    @State var location:           String?                                              /* Editable optional place name or address                      */
    @State var dueDate:            Date?                                                /* Optional due date for the selected card                      */
    @State var editingLink:        DescriptionLink?
    @State var linkedDestination:  DescriptionLinkDestination?
    @State var missingLink = false
    @State var descriptionText:    String                                               /* Editable description shown on this card                      */
    @State var activeSheet:        ActiveSheet?                                         /* The date picker or member editor currently presented         */
    @State var comments:           [KanbanComment]                                      /* Comments saved to this card's activity                       */
    @State var members:            [CardAssignee]                                       /* Registered and manual card assignments                       */
    @State var selectedLabelIDs:   [String]                                             /* Stable IDs of labels assigned to this card                   */
    @State var attachments:        [KanbanAttachment]                                   /* Photo attachments currently assigned to the card             */
    @State var isEditingLocked:    Bool                                                 /* Editing Locked state                                         */
    @State var lockedSnapshot:     KanbanCard?                                          /* Locked snapshot                                              */
    @State var planReminder:       PlanItemReminder?
    @State var coverAttachmentID:  UUID?                                                /* Explicit cover selection; nil means disabled                 */
    @State private var headerRaised = false
    @State private var showsSectionColor = false
    @State private var showsSectionMove = false
    @State var showsHeaderLibrary = false
    @State var showsHeaderCrop    = false

    @State var selectedCoverPhoto: PhotosPickerItem?                                    /* One photo explicitly selected for a cover                    */
    @State var coverImportID:      UUID?                                                /* Superseded requests cannot enable an old cover               */
    @State var showsCoverPicker                       = false                           /* Visual chooser for already attached photos                   */
    @State var showsCoverLibrary                      = false                           /* Offline category-based illustration chooser                  */
    @State var selectedPhotoItems: [PhotosPickerItem] =                                 /* Selected photo items                                         */
    []                                                                                  /* Photos selected from the system photo library                */
    @State var commentDraft = ""                                                        /* Text currently entered in the comment composer               */
    @State var dismissedActivityIDs: Set<String>                                        /* IDs of activity entries that have been dismissed by the user */
    @State var activityFilter:       ActivityFilter = .all                              /* The currently selected activity filter for the card          */
    @State var showingAttachmentNotice              = false                             /* Whether an attachment notice is presented                    */
    @State var attachmentNoticeMessage              = ""                                /* Explanation shown for failed or unavailable sources          */
    @State var showingDeleteConfirmation            = false                             /* Whether permanent card deletion awaits confirmation          */
    @AppStorage(LibraryImportanceSelection.key) var movedImportanceData = Data()        /* Destination importance values                                */
    @State var relocatedCard: CardMoveResult?                                           /* Saved destination for this open editor                       */
    @State var hasMovedCard                         = false                             /* Stops editor callbacks from writing back to the old owner    */
    @State var hasDeletedCard                       = false                             /* Prevents stale snapshots after confirmed deletion            */
    @State var displayFormat: ItemDisplayFormat                                         /* Display format                                               */
    @State var presentation:  ItemPresentation                                          /* Current Card or Note rendering mode                          */
    @State var showsNoteDetails     = false                                             /* Visibility of supplementary Note fields                      */
    @State var hasEditedDescription = false                                             /* Whether the body draft should replace the stored value       */
    @State var recordID:                    Int                                         /* Current identity after any collection-local reassignment     */
    @State var currentListTitle:            String                                      /* Owning list name updated after Note movement                 */
    @State var currentPersonalCollectionID: UUID?                                       /* Current personal collection after Note movement              */
    @State var movedNoteIsSaved:            Bool?                                       /* Saved-state override for a relocated Note                    */


    ///
    /// @fcn        CardDetailView.linkedCardsByID
    /// @brief      Index cards available as checklist-link destinations
    /// @details    Flattens other Board lists into a stable-ID lookup used by linked checklist rows
    ///
    /// @return     ([Int: KanbanCard]) available cards keyed by stable card ID
    ///
    /// @pre        Cards across availableLists have unique IDs; duplicate keys are not accepted
    /// @post       No Board or card state is modified
    ///
    var linkedCardsByID: [Int: KanbanCard]      /* Linked cards by ID */
    {
        Dictionary(
            (availableLists.flatMap(\.cards) + checklistLinkCandidates).map
            {
                ($0.id, $0)
            },
            uniquingKeysWith:
            {
                _, latest in
                latest
            })
    }


    ///
    /// @fcn        CardDetailView.init(card:labelLibrary:availableLists:memberColors:currentUserName:savedCardIDs:onTitleToggle:onMoveToList:personalCollectionID:availablePersonalLists:onMoveNoteToPersonalList:onUpdateMovedNote:onArchiveMovedNote:onDeleteMovedNote:onToggleMovedNoteBookmark:onArchive:onDelete:listedOnDate:onSaveChecked:onReturnChecked:focusesNewNoteTitle:)
    /// @brief      Initialize the card detail state
    /// @details    Seeds all working fields from the supplied card, including stored checklists,
    ///             assignments, attachments, and dismissed activity IDs
    ///
    /// @param[in]  card                       Complete card snapshot being edited
    /// @param[in]  labelLibrary               Shared reusable label catalog binding
    /// @param[in]  availableLists             Other active lists used for movement and linked-card
    ///                                        lookup
    /// @param[in]  memberColors               Icon colors keyed by normalized display name
    /// @param[in]  currentUserName            Actor name used by generated activity and Action
    ///                                        Detail comments
    /// @param[in]  savedCardIDs               Binding to this Board's device-local bookmarks
    /// @param[in]  onTitleToggle              Optional callback receiving every complete edited
    ///                                        card snapshot
    /// @param[in]  onMoveToList               Optional callback receiving a destination list ID
    /// @param[in]  personalCollectionID       Current local collection for cross-collection Note
    ///                                        moves
    /// @param[in]  availablePersonalLists     Active personal Lists offered as Note destinations
    /// @param[in]  onMoveNoteToPersonalList   Save-first Note movement callback
    /// @param[in]  onUpdateMovedNote          Optional checked callback saving further edits after
    ///                                        a Note moves to another owner
    /// @param[in]  onArchiveMovedNote         Optional owner callback archiving a Note after it
    ///                                        moves
    /// @param[in]  onDeleteMovedNote          Optional checked callback deleting a Note after it
    ///                                        moves
    /// @param[in]  onToggleMovedNoteBookmark  Optional callback changing a moved Note's personal
    ///                                        bookmark
    /// @param[in]  onArchive                  Optional callback archiving the latest synchronized
    ///                                        card
    /// @param[in]  onDelete                   Optional save-first deletion callback; false retains
    ///                                        the editor and drafts
    /// @param[in]  listedOnDate               Optional represented Day date supplying context for
    ///                                        the detail presentation
    /// @param[in]  onSaveChecked              Callback for on save checked
    /// @param[in]  onReturnChecked            Callback for on return checked
    /// @param[in]  focusesNewNoteTitle        Focuses new note title (Bool)
    ///
    /// @return     (CardDetailView) configured card detail presentation
    ///
    /// @post       Initialization does not submit edits or mutate caller-owned bindings
    ///
    /// @note       Without onTitleToggle, main-card edits remain local to this detail instance
    ///
    init(
        card:                      KanbanCard,
        labelLibrary:              Binding<LabelLibrary>   = .constant(.starter),
        availableLists:            [KanbanList]            = [],            /* Other lists available as move destinations               */
        memberColors:              [String: Color]         = [:],           /* Shared member icon colors                                */
        currentUserName:           String                  = "Justin Reina",
        savedCardIDs:              Binding<Set<Int>>       = .constant([]),
        onTitleToggle:             ((KanbanCard) -> Void)? = nil,           /* Callback invoked when the card title checkbox is toggled */
        onMoveToList:              ((Int)        -> Void)? = nil,           /* Callback invoked when the card is moved                  */
        personalCollectionID:      UUID?                   = nil,
        availablePersonalLists:    [PersonalCollection]    = [],
        onMoveNoteToPersonalList:  ((KanbanCard, UUID, UUID) -> KanbanCard?)? = nil,
        onUpdateMovedNote:         ((UUID, KanbanCard)       -> Bool)?        = nil,
        onArchiveMovedNote:        ((UUID, KanbanCard)       -> Bool)?        = nil,
        onDeleteMovedNote:         ((UUID, KanbanCard)       -> Bool)?        = nil,
        onToggleMovedNoteBookmark: ((UUID, Int, Bool)        -> Bool)?        = nil,
        onArchive:                 (()                       -> Bool)?        = nil,
        onDelete:                  (()                       -> Bool)?        = nil,
        listedOnDate:              Date? = nil,
        onSaveChecked: ((KanbanCard) -> Bool)? = nil,
        onReturnChecked: ((KanbanCard, UUID?, Bool) -> Bool)? = nil,
        focusesNewNoteTitle: Bool = false
    )
    {
        self.onSaveChecked             = onSaveChecked
        self.onReturnChecked           = onReturnChecked
        self.focusesNewNoteTitle       = focusesNewNoteTitle
        self.card                      = card                       /* The kanban card being displayed in detail                           */
        self.listedOnDate              = listedOnDate
        self._labelLibrary             = labelLibrary               /* Shared catalog used by all card label assignments                   */
        self.availableLists            = availableLists             /* Other lists available as move destinations                          */
        self.memberColors              = memberColors               /* Shared member icon colors                                           */
        self.currentUserName           = currentUserName            /* Current actor name shown in card activity                           */
        self._savedCardIDs             = savedCardIDs               /* Local saved-card identities                                         */
        self.onTitleToggle             = onTitleToggle              /* Callback invoked when the card title checkbox is toggled            */
        self.onMoveToList              = onMoveToList               /* Callback invoked when the card is moved                             */
        self.personalCollectionID      = personalCollectionID
        self.availablePersonalLists    = availablePersonalLists
        self.onMoveNoteToPersonalList  = onMoveNoteToPersonalList
        self.onUpdateMovedNote         = onUpdateMovedNote
        self.onArchiveMovedNote        = onArchiveMovedNote
        self.onDeleteMovedNote         = onDeleteMovedNote
        self.onToggleMovedNoteBookmark = onToggleMovedNoteBookmark
        self.onArchive                 = onArchive
        self.onDelete                  = onDelete

        _titleChecked                = State(initialValue: card.isTitleChecked)                                                /* Initialize the title checked state based on the card's current value */
        _lastSavedHistoryCard        = State(initialValue: card)
        _showsReactionsInPreviews    = State(initialValue: card.showsReactionsInPreviews)
        _reactions                   = State(initialValue: card.reactions)
        _titleText                   = State(initialValue: card.isSectionDivider ? (card.sectionHeading ?? "") : card.word)     /* Initialize the editable title from the card    */
        _appearance                  = State(initialValue: card.appearance)
        _subtitleText                = State(initialValue: card.subtitle)                                                       /* Initialize the editable subtitle from the card */
        _startDate                   = State(initialValue: card.startDate)                                                      /* Initialize the start date from the card state  */
        _location                    = State(initialValue: card.location)
        _locationOptions             = State(initialValue: card.locationOptions ?? [])
        _dueDate                     = State(initialValue: card.dueDate)                                                        /* Initialize the due date from the card state    */
        _sectionLayout               = State(initialValue: card.sectionLayout ?? CardSectionLayout())
        _showsDueDateInList          = State(initialValue: card.showsDueDateInList)
        _startIntent                 = State(initialValue: card.startSchedule.intent)
        _finishIntent                = State(initialValue: card.finishSchedule.intent)
        _startDateKind               = State(initialValue: card.startDateKind)
        _dueDateKind                 = State(initialValue: card.dueDateKind)
        _descriptionText             = State(initialValue: card.descriptionText)
        _presentation                = State(initialValue: [.note, .title, .text].contains(card.displayFormat) ? .note : .card)
        _displayFormat               = State(initialValue: card.displayFormat)
        _recordID                    = State(initialValue: card.id)
        _currentListTitle            = State(initialValue: card.listTitle)
        _currentPersonalCollectionID = State(initialValue: personalCollectionID)
        _comments                    = State(initialValue: card.comments)                                                       /* Initialize comments from the selected card         */
        _members                     = State(initialValue: card.members)                                                        /* Initialize assigned members from the selected card */
        _selectedLabelIDs            = State(initialValue: card.labelIDs)                                                       /* Initialize selected labels from the card           */
        _attachments                 = State(
            initialValue: card.attachments ?? [])                                                                               /* Initialize photo attachments from the card         */
        _lockedSnapshot              = State(initialValue: card.isEditingLocked ? card : nil)
        _isEditingLocked             = State(initialValue: card.isEditingLocked)
        _completedEditingSession     = State(initialValue: CompletedItemEditingSession(approved: !card.isTitleChecked))
        _coverAttachmentID           = State(initialValue: card.coverAttachmentID)
        _planReminder                = State(initialValue: card.planReminder)
        _dismissedActivityIDs        = State(initialValue: card.dismissedActivityIDs)                                           /* Initialize dismissed activity IDs from the card state    */

        _checklists                  = State(initialValue: card.checklists)                                                     /* Initialize checklist state from the card's stored values */
    }


    ///
    /// @fcn        CardDetailView.headerPhotoBackground(tracksBounds:)
    /// @brief      Resolve header photo background for CardDetailView
    /// @details    Sets `headerRaised` before returning
    ///
    /// @param[in]  tracksBounds  Tracks bounds (Bool)
    ///
    /// @return     (CardHeaderPhotoBackground) header photo background
    ///
    private func headerPhotoBackground(tracksBounds: Bool = true) -> CardHeaderPhotoBackground
    {
        CardHeaderPhotoBackground(photo: workingCardSnapshot.headerAttachment,
                                  tracksBounds: tracksBounds, raised: headerRaised)
        {
            headerRaised = true
        }
    }


    ///
    /// @fcn        CardDetailView.headerPhotoControls
    /// @brief      Manage independent header placement using the shared attached originals
    /// @details    Includes “View full image”, “Adjust header crop” and “Use header for both” in
    ///             the rendered content
    ///
    /// @return     (some View) header photo controls view
    ///
    var headerPhotoControls: some View
    {
        VStack(alignment: .leading, spacing: 16)
        {
            DetailSection(title: "Header image")
            {
                if let photo = workingCardSnapshot.headerAttachment,
                   let placement = appearance?.headerPhoto
                {
                    CardHeaderPhotoSurface(attachment: photo, placement: placement)
                        .frame(height: 140).clipped()
                    Button("View full image", systemImage: "arrow.up.left.and.arrow.down.right")
                    {
                        activeSheet = .attachmentPreview(photo)
                    }
                    Button("Adjust header crop", systemImage: "crop") { showsHeaderCrop = true }
                    Button("Use header for both", systemImage: "photo.on.rectangle")
                    {
                        _ = saveHeaderPhoto(placement, useAsCover: true)
                    }
                    Button("Remove header image", systemImage: "photo.badge.minus")
                    {
                        _ = saveHeaderPhoto(nil)
                    }
                }
                Button("Browse header image library", systemImage: "photo")
                {
                    showsHeaderLibrary = true
                }
                Text("Choose any attached photo below as your header, cover, or both")
                    .font(.caption).foregroundStyle(.secondary)
                Text("Removing a placement keeps the original photo attached")
                    .font(.caption).foregroundStyle(.secondary)
            }
            DetailSection(title: "Attached photos")
            {
                PhotosPicker(selection: $selectedPhotoItems, matching: .images)
                {
                    Label("Add photos", systemImage: "photo.badge.plus")
                }
                ForEach(attachments.filter { $0.kind == .photo }) { photo in
                    CardCoverPreview(attachment: photo, height: 100)
                    HStack
                    {
                        Button("Header")
                        {
                            _ = saveHeaderPhoto(CardHeaderPhoto(attachmentID: photo.id))
                        }
                        Button("Cover") { setCover(photo.id) }
                        Button("Both")
                        {
                            _ = saveHeaderPhoto(
                                CardHeaderPhoto(attachmentID: photo.id), useAsCover: true)
                        }
                        Spacer()
                        Menu
                        {
                            Button("View original") { activeSheet = .attachmentPreview(photo) }
                            Button("Remove photo", role: .destructive) { removeAttachment(photo) }
                        }
                        label: { Image(systemName: "ellipsis.circle") }
                        .accessibilityLabel("Photo actions")
                    }
                    .buttonStyle(.borderless)
                    Divider()
                }
            }
        }
        .sheet(isPresented: $showsHeaderLibrary)
        {
            CardHeaderImageLibrary(
                selectedImage: workingCardSnapshot.headerAttachment?.exampleImage,
                onSelect: useLibraryHeader, onImport: importHeaderPhoto)
        }
        .sheet(isPresented: $showsHeaderCrop)
        {
            if let photo = workingCardSnapshot.headerAttachment,
               let placement = appearance?.headerPhoto
            {
                CardHeaderCropEditor(attachment: photo, placement: placement)
                {
                    saveHeaderPhoto($0)
                }
            }
        }
    }

    ///
    /// @fcn        CardDetailView.coverControls
    /// @brief      Offer explicit photo selection, replacement, and non-destructive cover removal
    /// @details    Photo-library selection attaches one new photo; existing photos reuse their IDs.
    ///             Removing a cover preserves all attachments and never auto-selects another image
    ///
    /// @return     (some View) cover settings shown only on explicit request
    ///
    var coverControls: some View                /* Cover controls                                */
    {                                           /* Featured-media selection and removal controls */
        DetailSection(title: "Cover image")
        {
            Button("Browse Cover Library", systemImage: "photo.on.rectangle.angled")
            {
                showsCoverLibrary = true
            }

            .frame(minHeight: 44)

            if let cover = attachments.first(where:
                {                                                       /* Attachment currently selected as the cover */
                    $0.id == coverAttachmentID && $0.kind == .photo
                })
            {
                CardCoverPreview(attachment: cover)
            }


            Button(coverAttachmentID == nil ? "Choose Attached Photo" : "Change Cover", systemImage:
                "photo"
            )
            {
                showsCoverPicker = true
            }

            .disabled(!attachments.contains
                {
                    $0.kind == .photo
                })
            .frame(minHeight: 44)

            PhotosPicker(selection: $selectedCoverPhoto, matching: .images)
            {
                Label("Add Photo as Cover", systemImage: "photo.badge.plus")
                .frame(minHeight: 44)
            }


            if coverAttachmentID != nil || coverImportID != nil
            {
                Button("Remove Cover", systemImage: "photo.badge.minus")
                {
                    setCover(nil)
                }

                .frame(minHeight: 44)
                .accessibilityHint("Keeps the photo attached to this card")
            }


            Text(
                """
                Covers are optional. Removing a cover keeps its photo attached. Choose an attached \
                photo here or use Set as Cover on a photo's menu
                """
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        }

        .sheet(isPresented: $showsCoverPicker)
        {
            CardCoverPicker(
                photos: attachments.filter
                {
                    $0.kind == .photo
                },
                selectedID: coverAttachmentID,
                onSelect:
                {
                    setCover($0)
                }
            )
        }

        .sheet(isPresented: $showsCoverLibrary)
        {
            CardCoverLibrary(
                selectedImage: attachments.first
                {
                    $0.id == coverAttachmentID
                }?.exampleImage,
                onSelect: useLibraryCover
            )
        }
    }


    ///
    /// @fcn        CardDetailView.visibleGalleryAttachments
    /// @brief      Select attachments for the Card gallery
    /// @details    Excludes the cover and files already embedded in the rich description
    ///
    /// @return     ([KanbanAttachment]) visible gallery attachments
    ///
    var visibleGalleryAttachments: [KanbanAttachment]
    {
        let files = Set((PlanRichText.runs(descriptionText) ?? []).compactMap(\.imageFileName))
        return workingCardSnapshot.attachmentsExcludingCover.filter {
            !files.contains($0.fileName ?? "")
        }
    }

    ///
    /// @fcn        CardDetailView.attachmentGallery
    /// @brief      Present gallery photos separately from the cover and other attachments
    /// @details    Keeps the gallery's view-builder expression separate from the full card editor
    ///
    /// @return     (some View) horizontal photo gallery and remaining media
    ///
    var attachmentGallery: some View                                            /* Attachment gallery                            */
    {                                                                           /* Attached media displayed with editing actions */
        attachmentGallery(visibleGalleryAttachments)
    }


    ///
    /// @fcn        CardDetailView.selectedLabels
    /// @brief      Resolve assigned label IDs into display definitions
    /// @details    Preserves selection order and omits identities missing from the shared catalog
    ///
    /// @return     ([KanbanLabel]) resolved label definitions
    ///
    /// @post       Missing definitions do not remove IDs from the card's selection
    ///
    var selectedLabels: [KanbanLabel]           /* Selected labels                     */
    {                                           /* Resolved selected label definitions */
        selectedLabelIDs.compactMap
        {
            labelID in
            labelLibrary.labels.first(where:
                {
                    $0.id == labelID
                })
        }
    }


    ///
    /// @fcn        CardDetailView.editMissedNote
    /// @brief      Handle edit missed note for CardDetailView
    /// @details    Sets `missedDraft` and `showsMissedEditor` before returning
    ///
    /// @return     (Void) No return value
    ///
    private func editMissedNote()
    {
        dismissEditing()
        missedDraft = lastSavedHistoryCard.missedNote ?? ""
        showsMissedEditor = true
    }


    ///
    /// @fcn        CardDetailView.headerLabels
    /// @brief      Present header labels in CardDetailView
    /// @details    Includes “Missed”, “Edit note” and “Undo” in the rendered content
    ///
    /// @return     (some View) header labels view
    ///
    var headerLabels: some View
    {
        AnyView(VStack(alignment: .leading, spacing: 8)
        {
            if let note = workingCardSnapshot.missedNote
            {
                HStack
                {
                    Label("Missed", systemImage: "calendar.badge.minus").foregroundStyle(.secondary)
                    Spacer()
                    if !isEditingLocked
                    {
                        Button("Edit note", action: editMissedNote)
                        Button("Undo") { saveMissedNote(nil) }
                            .accessibilityLabel("Undo missed")
                    }
                }
                .font(.subheadline)
                .buttonStyle(.borderless)
                if !note.isEmpty { Text(note).font(.subheadline).foregroundStyle(.secondary) }
            }
            else if let decision = workingCardSnapshot.decision
            {
                HStack
                {
                    Label(decision.title, systemImage: decision.symbol).foregroundStyle(.secondary)
                    Spacer()
                    Button("Still open") { saveOutcome(.open, note: nil) }
                        .disabled(isEditingLocked)
                }.font(.subheadline)
            }
            else if workingCardSnapshot.isInactive
            {
                HStack
                {
                    Label("Inactive", systemImage: "pause.circle").foregroundStyle(.secondary)
                    Spacer()
                    Button("Activate") { setInactive(false) }
                        .disabled(isEditingLocked)
                        .accessibilityHint("Include this item in Focus, Coming Soon, reminders, and planned time")
                        .accessibilityIdentifier("card.activate")
                }
                .font(.subheadline)
            }
            CardHeaderLabels(labels: selectedLabels, canEdit: !isEditingLocked)
            {
                dismissEditing()
                activeSheet = .labels
            }
        })
    }

    ///
    /// @fcn        CardDetailView.reactionStrip
    /// @brief      Present reaction strip in CardDetailView
    /// @details    Composes `ItemReactionStrip` for CardDetailView
    ///
    /// @return     (some View) reaction strip view
    ///
    var reactionStrip: some View        /* Reaction strip */
    {
        ItemReactionStrip(
            reactions: reactions ?? [], authorID: reactionAuthorID,
            onToggle: toggleReaction,
            onAdd:
            {
                dismissEditing();

                activeSheet = .reactions
            })
    }


    ///
    /// @fcn        CardDetailView.workingCardSnapshot
    /// @brief      Overlay working fields on the original record without losing hidden content
    /// @details    Keeps nil body/attachment values until edited and preserves future model fields
    ///
    /// @return     (KanbanCard) complete current record without submitting or saving it
    ///
    var workingCardSnapshot: KanbanCard         /* Working card snapshot                                   */
    {                                           /* Original record overlaid with all current editor fields */
        if isEditingLocked, let lockedSnapshot
        {
            return lockedSnapshot
        }

        var updated = (relocatedCard?.card ?? card).replacingLocation(id: recordID, listTitle: currentListTitle)
            /* Complete record assembled from working editor state */

        updated.isInactive = lastSavedHistoryCard.isInactive
        updated.isEditingLocked = isEditingLocked
        updated.showsReactionsInPreviews = showsReactionsInPreviews
        updated.reactions = reactions
        updated.todayFocusTitle = lastSavedHistoryCard.todayFocusTitle
        updated.word = titleText
        updated.appearance = appearance
        updated.subtitleOverride = lastSavedHistoryCard.subtitleOverride == nil
            && subtitleText == lastSavedHistoryCard.subtitle ? nil : subtitleText
        updated.isTitleChecked = lastSavedHistoryCard.isTitleChecked
        updated.completionEvents = lastSavedHistoryCard.completionEvents
        updated.copyResolution(from: lastSavedHistoryCard)
        updated.isTitleChecked = titleChecked
        if titleChecked == lastSavedHistoryCard.isTitleChecked
        {
            updated.completionEvents = lastSavedHistoryCard.completionEvents
        }
        updated.startDate = startDate
        updated.dueDate = dueDate
        updated.location = CardLocation.normalized(location)
        let choices = CardLocationChoices.values(active: location, alternatives: locationOptions)
        updated.locationOptions = choices.count > 1 ? choices : nil
        updated.showsDueDateInList = showsDueDateInList
        updated.startSchedule.intent = startIntent
        updated.finishSchedule.intent = finishIntent
        updated.startDateKind = startDateKind
        updated.dueDateKind = dueDateKind
        updated.members = members
        updated.labelIDs = selectedLabelIDs
        updated.attachments = attachments.isEmpty && card.attachments == nil ? nil : attachments
        updated.coverAttachmentID = coverAttachmentID
        updated.planReminder = planReminder
        updated.sectionLayout = sectionLayout == CardSectionLayout() ? nil : sectionLayout
        updated.checklists = checklists
        updated.comments = comments
        updated.dismissedActivityIDs = dismissedActivityIDs
        updated.descriptionOverride = hasEditedDescription ? descriptionText : lastSavedHistoryCard.descriptionOverride
        updated.metadata = lastSavedHistoryCard.metadata
        updated.editHistory = lastSavedHistoryCard.editHistory

        if displayFormat == .card || displayFormat == .note
        {
            updated.presentation = presentation
        }

        if displayFormat == .divider || displayFormat != card.displayFormat || card.listDisplayFormat != nil
        {
            updated.displayFormat = displayFormat
        }

        return updated
    }


    ///
    /// @fcn        CardDetailView.noteLocationLabel
    /// @brief      Present note location label in CardDetailView
    /// @details    Composes `SlideableHeaderText` for CardDetailView
    ///
    /// @return     (some View) note location label view
    ///
    var noteLocationLabel: some View                    /* Note location label                                */
    {                                                   /* Current personal List displayed in the Note header */
        SlideableHeaderText(text: currentListTitle)
        .font(.caption)
        .foregroundStyle(Color.primary.opacity(0.8))
        .italic()
    }


    ///
    /// @fcn        CardDetailView.isCurrentRecordSaved
    /// @brief      Check whether CardDetailView is current record saved
    /// @details    Evaluates `movedNoteIsSaved ?? savedCardIDs.contains(recordID)`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var isCurrentRecordSaved: Bool                              /* Current Record Saved state                             */
    {                                                           /* Bookmark state resolved for the record's current owner */
        movedNoteIsSaved ?? savedCardIDs.contains(recordID)
    }


    // Resolve only the active destination menu instead of a nested conditional opaque type

    ///
    /// @fcn        CardDetailView.locationControl
    /// @brief      Resolve location control for CardDetailView
    /// @details    Uses `displayFormat.title.lowercased`
    ///
    /// @return     (AnyView) location control
    ///
    var locationControl: AnyView              /* Location control                                      */
    {                                           /* List-location picker adapted to Card or Note movement */
        if requiresCompletedEditConfirmation
        {
            return AnyView(Button(currentListTitle) { requestCompletedEdit() }
                .font(.caption).foregroundStyle(.secondary).italic()
                .accessibilityLabel("Edit completed item location"))
        }
        if cardMovementAccess.move != nil
        {
            return AnyView(CardDestinationMenu(
                card: workingCardSnapshot,
                onMoved:
                {
                    hasMovedCard = true;

                    closeDetail()
                }, onCardMoved: followManualMove, sourceOverride: relocatedCard?.ownerID,
                sourceListID: relocatedCard?.listID, beforeMove: flushTextEdits,
                locationTitle: currentListTitle, usesPrimaryLocationColor: presentation == .note))
        }
        else if presentation == .note, onMoveNoteToPersonalList != nil
        {
            return AnyView(personalListMenu
            {
                noteLocationLabel
            }
            .accessibilityLabel("Move Note from \(currentListTitle)"))
        }
        else
        {
            return AnyView(moveCardMenu
            {
                noteLocationLabel
            }
            .accessibilityLabel("Move \(displayFormat.title.lowercased()) from \(currentListTitle)"))
        }
    }


    ///
    /// @fcn        CardDetailView.descriptionEditingBinding
    /// @brief      Distinguish user-written text from generated Card display copy
    /// @details    Interface changes do not mark the body as edited
    ///
    /// @return     (Binding<String>) body editor binding
    ///
    var descriptionEditingBinding: Binding<String>      /* Description editing binding                    */
    {                                                   /* Body draft binding that records explicit edits */
        Binding(
            get:
            {
                descriptionText
            },
            set:
            {
                hasEditedDescription = true
                descriptionText = $0
            }
        )
    }


    ///
    /// @fcn        CardDetailView.noteBodyMinimumHeight
    /// @brief      Reserve a generous writing area before separate photos, without a
    ///             first-keystroke jump
    /// @details    Returns `workingCardSnapshot.coverAttachment != nil ||
    ///             !visibleGalleryAttachments.isEmpty ? 450 : 280`
    ///
    /// @return     (CGFloat) note body minimum height
    ///
    private var noteBodyMinimumHeight: CGFloat
    {
        workingCardSnapshot.coverAttachment != nil || !visibleGalleryAttachments.isEmpty ? 450 : 280
    }


    ///
    /// @fcn        CardDetailView.noteEditor
    /// @brief      Present a roomy writing-first interface for the same Card record
    /// @details    Keeps title/body editing immediate and exposes retained metadata through Details
    ///
    /// @return     (some View) accessible Note editor without a task-completion checkbox
    ///
    var noteEditor: some View                           /* Note editor                       */
    {                                                   /* Inline Note title and body editor */
        VStack(alignment: .leading, spacing: 18)
        {
            #if DEBUG
            let _ = PerformanceStack.sample("note")
            #endif
            CardDetailComponent { noteEditorHeader }

            if reactions?.isEmpty == false
            {
                reactionStrip
            }


            CardDetailComponent { noteEditorBody }
            if focusesNewNoteTitle && !isEditingLocked && !requiresCompletedEditConfirmation {
                CardDetailComponent {
                    AnyView(CaptureMetadataControl(value: lastSavedHistoryCard.metadata, save: saveMetadata)
                        .background {
                            CapturePlaceReader { place in
                                var value = lastSavedHistoryCard.metadata ?? CardMetadata()
                                value.creationPlace = place
                                _ = saveMetadata(value)
                            }
                        })
                }
            }


            if let cover = workingCardSnapshot.coverAttachment
            {
                selectedCoverPreview(cover)
                .accessibilityIdentifier("note.selectedCoverPreview")
            }

            if !visibleGalleryAttachments.isEmpty || workingCardSnapshot.headerAttachment != nil
            {
                attachmentGallery
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .id("plenact.noteEditor")
        .accessibilityIdentifier("plenact.noteEditor")
    }


    ///
    /// @fcn        CardDetailView.noteEditorHeader
    /// @brief      Present the Note title, location, actions, and header artwork. Bound generic
    ///             metadata depth before the enclosing editor resolves its view type on device
    /// @details    Uses `card.createdAt` and `workingCardSnapshot.isOutsideActivePlan`
    ///
    /// @return     (AnyView) note editor header
    ///
    private var noteEditorHeader: AnyView
    {
        AnyView(
            VStack(alignment: .leading, spacing: 18)
            {
                HStack(alignment: .top, spacing: 8)
                {
                    CardDetailComponent { noteTitleAndLocation }
                    CardDetailComponent { noteHeaderActions }
                }


                if let createdAt = card.createdAt
                {                                               /* Original Note creation timestamp displayed below its body */
                    NoteCreationDateLabel(createdAt: createdAt)
                    .accessibilityIdentifier("note.creationDate")
                    .onTapGesture { hideNoteDetailsForWriting(.subtitle) }
                }
                if !selectedLabels.isEmpty || workingCardSnapshot.isOutsideActivePlan
                {
                    CardDetailComponent { AnyView(headerLabels) }
                }
            }
            .modifier(headerPhotoBackground())
        )
    }



    ///
    /// @fcn        CardDetailView.noteTitleAndLocation
    /// @brief      Compose the Note location and title behind a concrete type boundary
    /// @details    Uses `Color.primary.opacity`
    ///
    /// @return     (AnyView) note title and location
    ///
    private var noteTitleAndLocation: AnyView
    {
        AnyView(
            VStack(alignment: .leading, spacing: 18)
            {
                AnyView(locationControl)
                .tint(Color.primary.opacity(0.8))
                .accessibilityIdentifier("note.locationPicker")

                CardDetailComponent { noteTitleInput }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        )
    }


    ///
    /// @fcn        CardDetailView.noteTitleInput
    /// @brief      Preserve Note title focus and autosave without nesting its type in the header
    /// @details    Uses `AnyView`, `HStack` and `ItemAppearanceMark`
    ///
    /// @return     (AnyView) note title input
    ///
    private var noteTitleInput: AnyView
    {
        AnyView(
            HStack(alignment: .firstTextBaseline, spacing: 8)
            {
                ItemAppearanceMark(appearance: appearance, isCompleted: titleChecked)
                TextField("Note title", text: $titleText, axis: .vertical)
                .textInputAutocapitalization(.sentences)
                .completedItemTitle(titleChecked, font: .largeTitle.weight(.bold), color: appearance?.bannerTitleColor ?? .primary)
                .itemTitleBanner(appearance)
                .focused($focusedField, equals: .title)
                .accessibilityLabel("Note title")
                .simultaneousGesture(TapGesture().onEnded { hideNoteDetailsForWriting(.title) })
                .onChange(of: titleText)
                {
                    _, newValue in
                    splitNewNoteWriting(newValue, fromTitle: true)
                    scheduleTextSave()
                }
            }
        )
    }


    ///
    /// @fcn        CardDetailView.noteHeaderActions
    /// @brief      Isolate Note header actions from title and artwork type resolution
    /// @details    Uses `AnyView`, `HStack` and `ImportantItemIndicator`
    ///
    /// @return     (AnyView) note header actions
    ///
    private var noteHeaderActions: AnyView
    {
        AnyView(
            HStack(spacing: 0)
            {
                ImportantItemIndicator(
                    cardID: recordID, ownerID: currentPersonalCollectionID ?? checklistCollectionID)
                recordBookmarkButton
                AnyView(recordActionsMenu)
            }
        )
    }

    ///
    /// @fcn        CardDetailView.noteEditorBody
    /// @brief      Keep the rich text editor and its save callbacks in a bounded view type. Erase
    ///             the component type before composing the enclosing Note editor
    /// @details    Uses `AnyView`, `RichTextEditor` and `richTextFocusBinding`
    ///
    /// @return     (AnyView) note editor body
    ///
    private var noteEditorBody: AnyView
    {
        AnyView(
            RichTextEditor(
                placeholder: "Start writing...", text: descriptionEditingBinding,
                focus: richTextFocusBinding(for: .description), minimumHeight: noteBodyMinimumHeight,
                onPasteImages: isEditingLocked ? nil : insertInlineImages,
                onCommitEdit: { _ = flushTextEdits() }, onLink: presentDescriptionLink
            )
            .accessibilityLabel("Note body")
            .simultaneousGesture(TapGesture().onEnded { hideNoteDetailsForWriting(.description) })
            .onChange(of: descriptionText)
            {
                splitNewNoteWriting(descriptionText, fromTitle: false)
                scheduleTextSave()
            }
        )
    }


    ///
    /// @fcn        CardDetailView.noteAttachmentsSheet
    /// @brief      Present note attachments sheet in CardDetailView
    /// @details    Includes “Add attachment”, “Note attachments” and “Done” in the rendered content
    ///
    /// @return     (some View) note attachments sheet view
    ///
    var noteAttachmentsSheet: some View         /* Note attachments sheet                      */
    {                                           /* Note attachment browser and import controls */
        NavigationStack
        {
            ScrollView
            {
                VStack(alignment: .leading, spacing: 16)
                {
                    if attachments.isEmpty
                    {
                        ContentUnavailableView("No attachments", systemImage: "paperclip")
                    }
                    else
                    {
                        if let cover = workingCardSnapshot.coverAttachment
                        {
                            selectedCoverPreview(cover)
                        }

                        attachmentGallery
                    }


                    Button("Add attachment", systemImage: "plus")
                    {
                        activeSheet = .attachmentSources
                    }
                    .frame(minHeight: 44)
                }
                .padding(16)
            }
            .navigationTitle("Note attachments")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .confirmationAction)
                {
                    Button("Done")
                    {
                        activeSheet = nil
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }


    ///
    /// @fcn        CardDetailView.openLabelsFromBookmark
    /// @brief      Open labels from bookmark
    /// @details    Requires `!isEditingLocked` before continuing
    ///
    /// @return     (Void) No return value
    ///
    private func openLabelsFromBookmark()
    {
        guard !isEditingLocked else { return }
        requestCompletedEdit {
            dismissEditing()
            activeSheet = .labels
        }
    }


    ///
    /// @fcn        CardDetailView.recordBookmarkButton
    /// @brief      Present record bookmark button in CardDetailView
    /// @details    Includes “Edit labels” in the rendered content
    ///
    /// @return     (some View) record bookmark button view
    ///
    private var recordBookmarkButton: some View
    {
        Button(action: toggleSavedCard)
        {
            Image(systemName: isCurrentRecordSaved ? "bookmark.fill" : "bookmark")
                .font(.title2)
                .foregroundStyle(isCurrentRecordSaved ? .orange : .primary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .highPriorityGesture(
            LongPressGesture(minimumDuration: 0.55, maximumDistance: 12)
                .exclusively(before: TapGesture())
                .onEnded { result in
                    switch result
                    {
                    case .first(let held):
                        if held { openLabelsFromBookmark() }
                    case .second:
                        toggleSavedCard()
                    }
                }
        )
        .accessibilityLabel(
            isCurrentRecordSaved ? "Remove from Saved" : "Save \(displayFormat.title.lowercased())")
        .accessibilityHint(isEditingLocked ? "" : "Touch and hold to edit labels")
        .accessibilityActions {
            if !isEditingLocked
            {
                Button("Edit labels", action: openLabelsFromBookmark)
            }
        }
    }


    ///
    /// @fcn        CardDetailView.recordActionsMenu
    /// @brief      Present record actions menu in CardDetailView
    /// @details    Includes “Edit completed item” and “Info & History” in the rendered content
    ///
    /// @return     (some View) record actions menu view
    ///
    private var recordActionsMenu: some View
    {
        CardDetailComponent
        {
            AnyView(
                Menu
                {
                    Menu("Status & history", systemImage: "clock.arrow.circlepath")
                    {
                        if requiresCompletedEditConfirmation
                        {
                            Button("Edit completed item", systemImage: "pencil") { requestCompletedEdit() }
                            Button("Info & History", systemImage: "clock.arrow.circlepath") { activeSheet = .editHistory }
                        }
                        else { CardDetailComponent { recordHistoryActions } }
                    }
                    if !isEditingLocked && !requiresCompletedEditConfirmation
                    {
                        if displayFormat == .divider
                        {
                            CardDetailComponent { AnyView(dividerActions) }
                        }
                        Menu("Personalize", systemImage: "slider.horizontal.3")
                        { CardDetailComponent { recordEditableActions } }
                        CardDetailComponent { recordContentActions }
                    }
                    if onArchive != nil || onDelete != nil
                    {
                        Section
                        {
                            if displayFormat != .divider && onArchive != nil && onDelete != nil
                            {
                                ControlGroup {
                                    CardDetailComponent { recordLifecycleActions }
                                }
                                .controlGroupStyle(.compactMenu)
                            }
                            else { CardDetailComponent { recordLifecycleActions } }
                        }
                        .disabled(isEditingLocked)
                    }
                }
                label:
                {
                    Image(systemName: "ellipsis")
                    .font(.title2)
                    .foregroundStyle(presentation == .note ? Color.primary.opacity(0.8) : Color.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                }

                .menuOrder(.fixed)
                .tint(presentation == .note ? Color.primary.opacity(0.8) : Color.accentColor)
                .accessibilityLabel("\(displayFormat.title) actions")
            )
        }
    }

    ///
    /// @fcn        CardDetailView.recordHistoryActions
    /// @brief      Bound action construction without changing menu order or checked callbacks
    /// @details    Uses `lastSavedHistoryCard.isMissed`
    ///
    /// @return     (AnyView) record history actions
    ///
    private var recordHistoryActions: AnyView
    {
        AnyView(Group
        {
            if displayFormat != .divider && !isEditingLocked
            {
                if lastSavedHistoryCard.decision != nil
                {
                    Button("Still open", systemImage: "circle") { saveOutcome(.open, note: nil) }
                }
                else if lastSavedHistoryCard.isMissed
                {
                    Button("Undo missed", systemImage: "arrow.uturn.backward") { saveMissedNote(nil) }
                }
                else
                {
                    if !titleChecked
                    {
                        Button("Mark missed", systemImage: "calendar.badge.minus", action: editMissedNote)
                            .accessibilityIdentifier("card.markMissed")
                    }
                    Button(lastSavedHistoryCard.isInactive ? "Activate" : "Mark inactive",
                           systemImage: lastSavedHistoryCard.isInactive ? "play.circle" : "pause.circle")
                    { setInactive(!lastSavedHistoryCard.isInactive) }
                    .accessibilityIdentifier("card.activeStatus")
                }
                Button("Reminder & Alarm", systemImage: "bell.badge")
                {
                    dismissEditing()
                    activeSheet = .planReminder
                }
            }
            Button("Info & History", systemImage: "clock.arrow.circlepath")
            {
                activeSheet = .editHistory
            }
            .accessibilityIdentifier("card.editHistory")

            if displayFormat != .divider,
               titleChecked || lastSavedHistoryCard.completionEvents?.isEmpty == false
            {
                Button(titleChecked ? "How did it go?" : "Completion reflections",
                       systemImage: "text.bubble")
                {
                    dismissEditing()
                    activeSheet = .completionReflection
                }
                .accessibilityIdentifier("card.completionReflection")
            }


            if displayFormat != .divider
            {
                Button
                {
                    showsNoteDetails = true
                    activityFilter = .all
                }
                label:
                {
                    Label("Show all activity", systemImage: "clock.arrow.circlepath")
                }
            }

            if displayFormat != .divider
            {
                Button(
                    isEditingLocked ? "Unlock editing" : "Lock editing",
                    systemImage: isEditingLocked ? "lock.open" : "lock"
                )
                {
                    setEditingLocked(!isEditingLocked)
                }
                .disabled(onTitleToggle == nil && onUpdateMovedNote == nil)
                .accessibilityIdentifier("card.editingLockAction")
            }

        })
    }

    ///
    /// @fcn        CardDetailView.recordEditableActions
    /// @brief      Bound action construction without changing menu order or checked callbacks
    /// @details    Uses `appearance?.hidesSubtitle`
    ///
    /// @return     (AnyView) record editable actions
    ///
    private var recordEditableActions: AnyView
    {
        AnyView(Group
        {
            Button("Appearance", systemImage: "paintpalette")
            {
                dismissEditing()

                activeSheet = .appearance
            }
            .disabled(onTitleToggle == nil)

            if displayFormat != .divider
            {
                Button("Add reaction", systemImage: "face.smiling")
                {
                    dismissEditing();

                    activeSheet = .reactions
                }

                if relocatedCard != nil || libraryImportance != nil
                {
                    Button(
                        currentImportanceLevel > 0
                        ? "Increase importance" : "Mark important", systemImage: "star.fill"
                    )
                    {
                        adjustCurrentImportance(by: 1)
                    }
                    .disabled(currentImportanceLevel >= 5)
                    if currentImportanceLevel > 0
                    {
                        Button("Decrease importance", systemImage: "star")
                        {
                            adjustCurrentImportance(by: -1)
                        }
                    }
                }

                Toggle(
                    "Show reactions in previews",
                    isOn: Binding(
                        get:
                        {
                            showsReactionsInPreviews != false
                        },
                        set:
                        {
                            visible in

                            let previous =                  /* Previous value for comparison */
                                showsReactionsInPreviews

                            showsReactionsInPreviews = visible

                            if !syncCardState()
                            {
                                showsReactionsInPreviews = previous
                            }
                        }))
                Toggle(
                    "Show due date in lists",
                    isOn: Binding(
                        get:
                        {
                            showsDueDateInList
                        },
                        set:
                        {
                            visible in

                            let previous =          /* Previous value for comparison */
                                showsDueDateInList

                            showsDueDateInList = visible

                            if !syncCardState()
                            {
                                showsDueDateInList = previous
                            }
                        }))
            }

            if displayFormat == .card, appearance?.hidesSubtitle(subtitleText) == true
            {
                Button("Add subtitle", systemImage: "text.badge.plus")
                {
                    editingHeaderField = .subtitle
                }
            }

            Button("Today’s Focus title", systemImage: "textformat")
            {
                dismissEditing()
                focusTitleDraft = lastSavedHistoryCard.todayFocusTitle ?? ""
                showsFocusTitleEditor = true
            }
            .disabled(onTitleToggle == nil && onUpdateMovedNote == nil && relocatedCard == nil)

        })
    }

    ///
    /// @fcn        CardDetailView.recordMoveTitle
    /// @brief      Record move title
    /// @details    Uses `displayFormat.title.lowercased`
    ///
    /// @return     (String) record move title
    ///
    private var recordMoveTitle: String {
        presentation == .note ? "Move" : "Move \(displayFormat.title.lowercased())"
    }

    ///
    /// @fcn        CardDetailView.recordContentActions
    /// @brief      Bound action construction without changing menu order or checked callbacks
    /// @details    Sets `richTextFocusedField` and `hasMovedCard` before returning
    ///
    /// @return     (AnyView) record content actions
    ///
    private var recordContentActions: AnyView
    {
        AnyView(Group
        {
            if displayFormat != .divider
            {
                Button
                {
                    richTextFocusedField = .description
                }
                label:
                {
                    Label("Edit description", systemImage: "text.alignleft")
                }

                if cardMovementAccess.move != nil
                {
                    CardDestinationMenu(
                        card: workingCardSnapshot,
                        onMoved:
                        {
                            hasMovedCard = true;

                            closeDetail()
                        }, onCardMoved: followManualMove, sourceOverride: relocatedCard?.ownerID,
                        sourceListID: relocatedCard?.listID, beforeMove: flushTextEdits, menuTitle: recordMoveTitle)
                }
                else
                {
                    moveCardMenu
                    {
                        Label(
                            recordMoveTitle,
                            systemImage: "arrowshape.turn.up.right")
                    }
                }

            }


        })
    }

    ///
    /// @fcn        CardDetailView.recordLifecycleActions
    /// @brief      Bound action construction without changing menu order or checked callbacks
    /// @details    Sets `showingDeleteConfirmation` before returning
    ///
    /// @return     (AnyView) record lifecycle actions
    ///
    private var recordLifecycleActions: AnyView
    {
        AnyView(Group
        {
            if onArchive != nil, displayFormat != .divider
            {                                               /* Available archive callback for an actionable record */
                Button
                {
                    if requiresCompletedEditConfirmation
                    { requestCompletedEdit { if archiveCurrentRecord() { closeDetail() } } }
                    else if archiveCurrentRecord() { closeDetail() }
                }
                label:
                {
                    Label("Archive \(displayFormat.title)", systemImage: "archivebox")
                }
            }


            if onDelete != nil
            {
                Button(role: .destructive)
                {
                    dismissEditing()
                    if requiresCompletedEditConfirmation
                    { requestCompletedEdit { showingDeleteConfirmation = true } }
                    else { showingDeleteConfirmation = true }
                }
                label:
                {
                    Label("Delete \(displayFormat.title)", systemImage: "trash")
                }
                .accessibilityIdentifier("card.actions.delete")
            }
        })
    }

    ///
    /// @fcn        CardDetailView.archiveCurrentRecord
    /// @brief      Save pending writing and archive through the current owner before allowing
    ///             dismissal
    /// @details    Rejected saves preserve editor ownership. Accepted archives suppress later
    ///             callbacks into the record's former active location, including automatic Note
    ///             return saves
    ///
    /// @return     (Bool) True only after the archive operation succeeds
    ///
    @discardableResult
    func archiveCurrentRecord() -> Bool
    {
        guard let onArchive, displayFormat != .divider, !hasDeletedCard, !hasMovedCard else
        {
            return false
        }
        guard selectedPhotoItems.isEmpty, coverImportID == nil else
        {
            DatabaseActivity.shared.report("Please wait for your selected photo to finish importing")
            return false
        }
        guard flushTextEdits() else { return false }
        let accepted = withRemovalUndo(archiving: true)
        {
            if relocatedCard != nil
            {
                let snapshot = workingCardSnapshot.recordingEdits(from: lastSavedHistoryCard)
                return saveRelocatedChange { owner, list, item in
                    owner.lists[list].cards[item] = snapshot
                    owner.lists[list].archiveCard(id: recordID)
                }
            }
            if let currentPersonalCollectionID, currentPersonalCollectionID != personalCollectionID
            {
                return onArchiveMovedNote?(currentPersonalCollectionID, workingCardSnapshot) == true
            }
            return onArchive()
        }
        guard accepted else { return false }
        hasMovedCard = true
        return true
    }


    ///
    /// @fcn        CardDetailView.withRemovalUndo(archiving:save:)
    /// @brief      Resolve the live record after flushing edits. A moved item belongs to its new
    ///             collection, even while its original editor is still on screen
    /// @details    Requires a value from `detailUndoContext` before continuing
    ///
    /// @param[in]  archiving  Archiving (Bool)
    /// @param[in]  save       Callback for save
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func withRemovalUndo(archiving: Bool, save: () -> Bool) -> Bool
    {
        guard let context = detailUndoContext else { return save() }
        let access = checklistTypePlanningAccess
        let moved = currentPersonalCollectionID != personalCollectionID ? currentPersonalCollectionID : nil
        let ownerID = relocatedCard?.ownerID ?? moved ?? (context.lists == nil ? checklistCollectionID : nil)
        let lists: [KanbanList]
        let bookmarks: Set<Int>
        if let ownerID
        {
            guard let owner = access?.resolveWeek?(ownerID)?.collection ?? access?.resolveStepLibrary?(ownerID)
            else { return false }
            lists = owner.lists
            bookmarks = owner.savedCardIDs
        }
        else
        {
            guard let source = context.lists else { return save() }
            lists = source.wrappedValue
            bookmarks = savedCardIDs
        }
        let snapshot = workingCardSnapshot
        guard let list = lists.first(where: { !$0.isArchived && $0.cards.contains { $0.id == snapshot.id } })
        else { return false }
        return context.history.wrappedValue.remove(snapshot, from: list, bookmarks: bookmarks,
            archiving: archiving, reduceMotion: reduceToolbarMotion, cleanMedia: access?.cleanDeletedMedia,
            ownerID: ownerID) { _ in save() }
    }


    ///
    /// @fcn        CardDetailView.closeDetail
    /// @brief      Return through the owning List path or the current presentation
    /// @details    Requires `flushTextEdits()` before continuing
    ///
    /// @return     (Void) No return value
    ///
    func closeDetail()
    {
        guard flushTextEdits() else { return }
        if onReturnChecked != nil, !selectedPhotoItems.isEmpty || coverImportID != nil
        {
            DatabaseActivity.shared.report("Please wait for your selected photo to finish importing")
            return
        }
        if !hasDeletedCard, !hasMovedCard, let onReturnChecked,
           !onReturnChecked(workingCardSnapshot, relocatedCard?.ownerID, isCurrentRecordSaved) { return }
        textSaves.cancel()
        dismissEditing()
        if let back = keyboardNavigation.back
        {
            back()
        }
        else
        {
            dismiss()
        }
    }


    ///
    /// @fcn        CardDetailView.topHeader(using:)
    /// @brief      Build the Card detail header and its navigation and action controls
    /// @details    Adapts Back, location, bookmark, and action controls to the current item
    ///             presentation
    ///
    /// @param[in]  scrollProxy  Proxy for scrolling to detail content
    ///
    /// @return     (some View) view displaying the current content and controls
    ///
    private func topHeader(using scrollProxy: ScrollViewProxy) -> some View
    {
        HStack(spacing: 12)
        {
            if presentation != .note || displayFormat == .divider
            {
                Button
                {
                    closeDetail()
                }
                label:
                {
                    Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 44, height: 44)
                    .background(Color(.systemGray5), in: Circle())
                    .contentShape(Circle())
                }

                .buttonStyle(.plain)
                .accessibilityLabel("Back")
            }


            Spacer()

            ImportantItemIndicator(
                cardID: recordID, ownerID: currentPersonalCollectionID ?? checklistCollectionID)

            if presentation == .card, displayFormat != .divider
            {
                locationControl
                .frame(maxWidth: 180, minHeight: 44)
                .buttonStyle(.plain)
                .accessibilityIdentifier("card.locationPicker")
                .disabled(isEditingLocked)
            }


            if displayFormat != .divider
            {
                recordBookmarkButton

                if presentation == .card
                {
                    addMenu(using: scrollProxy)
                    .foregroundStyle(.primary)
                    .disabled(isEditingLocked)
                }
            }

            recordActionsMenu
        }

        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .background
        {
            if !showsPhotoThroughHeader && workingCardSnapshot.headerAttachment == nil
            {
                ZStack
                {
                    Color(.systemGroupedBackground)
                    StudioItemBackground(appearance: appearance, isNote: presentation == .note)
                }
                .ignoresSafeArea(.container, edges: .top)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .modifier(headerPhotoBackground(tracksBounds: false))
    }


    ///
    /// @fcn        CardDetailView.showsArtworkBehindSections
    /// @brief      Check whether CardDetailView shows artwork behind sections
    /// @details    Evaluates `presentation == .card && (appearance?.studioSurface ??
    ///             inheritedStudioSurface) != nil`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var showsArtworkBehindSections: Bool
    {
        presentation == .card && (appearance?.studioSurface ?? inheritedStudioSurface) != nil
    }


    ///
    /// @fcn        CardDetailView.showsPhotoThroughHeader
    /// @brief      Check whether CardDetailView shows photo through header
    /// @details    Sets `material` before returning
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var showsPhotoThroughHeader: Bool
    {
        let material = (appearance?.studioSurface ?? inheritedStudioSurface)?.material          /* Effective material */

        return material == .photo || material == .unsplash
    }


    ///
    /// @fcn        CardDetailView.editableDetail(using:)
    /// @brief      Build the scrollable Card or Note editor with bounded view types
    /// @details    Keeps Note and section types bounded while rendering the editable content and
    ///             scroll margins
    ///
    /// @param[in]  scrollProxy  Proxy for scrolling to detail content
    ///
    /// @return     (some View) view displaying the current content and controls
    ///
    private func editableDetail(using scrollProxy: ScrollViewProxy) -> some View
    {
        ScrollView
        {
            VStack(alignment: .leading, spacing: 0)
            {
                if headerRaised, let photo = workingCardSnapshot.headerAttachment,
                   let placement = appearance?.headerPhoto
                {
                    ExpandedCardHeaderPhoto(photo: photo, placement: placement, raised: $headerRaised)
                        .id("item.expandedHeader")
                        .onAppear { scrollProxy.scrollTo("item.expandedHeader", anchor: .top) }
                }

                if displayFormat == .picture
                {
                    Button
                    {
                        dismissEditing()

                        activeSheet = .appearance
                        showsAppearanceCover = true
                    }
                    label:
                    {
                        ItemPicturePreview(attachment: workingCardSnapshot.coverAttachment)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(
                        workingCardSnapshot.coverAttachment == nil ? "Choose picture" :
                            "Change picture"
                    )
                    .disabled(onTitleToggle == nil)
                    .padding(16)
                }

                if presentation == .note
                {
                    // Keep the Note editor’s generic type out of the Card layout
                    AnyView(CardDetailComponent { AnyView(noteEditor) })
                }


                if presentation == .card || showsNoteDetails
                {
                    Color.clear
                    .frame(height: 0)
                    .id("note.detailsStart")

                    if presentation == .card
                    {
                        // Defer metadata resolution until the scroll content has finished building.
                        CardDetailComponent { AnyView(editableCardHeading) }
                        if !selectedLabels.isEmpty || workingCardSnapshot.isOutsideActivePlan
                        {
                            CardDetailComponent { AnyView(headerLabels) }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 6)
                        }
                    }


                    //****************************************************************************//
                    // SECTION: Quick Actions                                                     //
                    //                                                                            //
                    //          Presents the primary actions available for the selected card      //
                    //****************************************************************************//
                    if presentation == .card && reactions?.isEmpty == false
                    {
                        reactionStrip.padding(.horizontal, 16).padding(.vertical, 8)
                    }

                    ForEach(CompletedCardSectionPolicy.sections(
                        for: workingCardSnapshot, layout: sectionLayout,
                        enabled: hidesEmptyCompletedSections,
                        hasAdditionalActivity: GeneratedActivity.allCases.contains
                        { !dismissedActivityIDs.contains($0.id) }
                            || !commentDraft.trimmingCharacters(
                                in: .whitespacesAndNewlines).isEmpty))
                    {
                        section in
                        // ForEach retains section identity while keeping section types out of the stack
                        AnyView(cardSection(section, using: scrollProxy))
                    }
                }
            }
        }

        // Keep the last controls scrollable above the corner Back target
        .contentMargins(.bottom, presentation == .card ? 44 : 12, for: .scrollContent)
    }


    ///
    /// @fcn        CardDetailView.isEditingCardHeading
    /// @brief      Check whether CardDetailView is editing card heading
    /// @details    Checks the title and subtitle editors along with the current focus
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var isEditingCardHeading: Bool
    {
        editingHeaderField == .title || editingHeaderField == .subtitle
            || focusedField == .title || focusedField == .subtitle
    }

    ///
    /// @fcn        CardDetailView.showsCardHeadingSubtitle
    /// @brief      Check whether CardDetailView shows card heading subtitle
    /// @details    Uses `subtitleText.trimmingCharacters` and `appearance?.hidesSubtitle`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var showsCardHeadingSubtitle: Bool
    {
        isEditingCardHeading
            || (!subtitleText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && appearance?.hidesSubtitle(subtitleText) != true)
    }

    ///
    /// @fcn        CardDetailView.cardTitleField
    /// @brief      Present card title field in CardDetailView
    /// @details    Includes “Card title” and “Card title, ” in the rendered content
    ///
    /// @return     (some View) card title field view
    ///
    private var cardTitleField: some View
    {
        Group
        {
            if editingHeaderField == .title
            {
                TextField("Card title", text: $titleText)
                .textInputAutocapitalization(.sentences)
                .focused($focusedField, equals: .title)
                .task
                {
                    focusedField = .title
                }
                .submitLabel(.done)
                .onSubmit
                {
                    dismissEditing()
                }
                .onChange(of: titleText)
                {
                    _, value in
                    scheduleTextSave()
                }
            }
            else
            {
                SlideableHeaderText(
                    text: titleText.isEmpty ? "Card title" : titleText,
                    onTap:
                    {
                        editingHeaderField = .title
                    }
                )
                .accessibilityLabel("Card title, " + titleText)
                .accessibilityIdentifier("card.readableTitle")
            }
        }
    }

    ///
    /// @fcn        CardDetailView.cardSubtitleField
    /// @brief      Present card subtitle field in CardDetailView
    /// @details    Includes “Card subtitle” and “Card subtitle, ” in the rendered content
    ///
    /// @return     (some View) card subtitle field view
    ///
    private var cardSubtitleField: some View
    {
        Group
        {
            if isEditingCardHeading
            {
                TextField("Card subtitle", text: $subtitleText)
                .textInputAutocapitalization(.sentences)
                .focused($focusedField, equals: .subtitle)
                .task
                {
                    if editingHeaderField == .subtitle
                    {
                        focusedField = .subtitle
                    }
                }
                .submitLabel(.done)
                .onSubmit
                {
                    dismissEditing()
                }
                .onChange(of: subtitleText)
                {
                    _, value in
                    scheduleTextSave()
                }
            }
            else
            {
                SlideableHeaderText(
                    text: subtitleText,
                    onTap:
                    {
                        editingHeaderField = .subtitle
                    }
                )
                .accessibilityLabel("Card subtitle, " + subtitleText)
                .accessibilityIdentifier("card.readableSubtitle")
            }
        }
    }

    #if DEBUG
    /// Check the effective display settings inside the presented editor.
    @Environment(\.dynamicTypeSize) private var observedReadingSize
    @Environment(\.controlSize) private var observedControlSize
    @MainActor static var displayProbe: ((Int, DynamicTypeSize, ControlSize) -> Void)?
    /// Sample the construction stack before SwiftUI evaluates the heading children.
    @MainActor static var headingProbe: (@MainActor (Int) -> Void)?
    #endif

    ///
    /// @fcn        CardDetailView.editableCardHeading
    /// @brief      Present editable card heading in CardDetailView
    /// @details    Composes `HStack`, `CompletedItemMutationButton` and `Image` for CardDetailView
    ///
    /// @return     (some View) editable card heading view
    ///
    private var editableCardHeading: some View
    {
        #if DEBUG
        PerformanceStack.sample("card")
        Self.headingProbe?(card.id)
        Self.displayProbe?(card.id, observedReadingSize, observedControlSize)
        #endif
        return HStack(alignment: .center, spacing: 12)
        {
            CompletedItemMutationButton(card: workingCardSnapshot, action: toggleCardTitle, onOutcome: saveOutcome)
            {
                Image(systemName: titleChecked ? "checkmark.square.fill" : "square")
                .font(.title2)
                .foregroundStyle(titleChecked ? .blue : .secondary)
            }

            .buttonStyle(.plain)
            .accessibilityLabel(titleChecked ? "Uncheck card title" : "Check card title")

            VStack(alignment: .leading, spacing: 5)
            {
                HStack(alignment: .firstTextBaseline, spacing: 8)
                {
                    ItemAppearanceMark(appearance: appearance, isCompleted: titleChecked)
                    CardDetailComponent { AnyView(cardTitleField) }
                    .completedItemTitle(titleChecked, font: .title2.weight(.bold), color: appearance?.bannerTitleColor ?? .primary)
                    .itemTitleBanner(appearance)
                    .layoutPriority(1)
                }


                if showsCardHeadingSubtitle
                {
                    CardDetailComponent { AnyView(cardSubtitleField) }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                    .font((appearance?.subtitleItalic ?? inheritedSubtitleItalic)
                          ? .subheadline.italic() : .subheadline)
                    .foregroundStyle(.secondary)
                }
            }


            Spacer()
        }

        .padding(16)
        .modifier(headerPhotoBackground())
        .animation(reduceToolbarMotion ? nil : .easeInOut(duration: 0.18),
                   value: showsCardHeadingSubtitle)
    }

    ///
    /// @fcn        CardDetailView.sectionSetting(_:default:)
    /// @brief      Resolve section setting for CardDetailView
    /// @details    Sets `updated`, `updated.sectionCollapsed` and `appearance` before returning
    ///
    /// @param[in]  key       Lookup key
    /// @param[in]  fallback  Fallback (Value)
    ///
    /// @return     (Binding<Value>) section setting
    ///
    private func sectionSetting<Value>(_ key: WritableKeyPath<ItemAppearance, Value?>,
                                       default fallback: Value) -> Binding<Value>
    {
        Binding(get: { appearance?[keyPath: key] ?? fallback }, set: { value in
            var updated = appearance ?? ItemAppearance()
            updated[keyPath: key] = value
            if updated.sectionHeader == false { updated.sectionCollapsed = nil }
            appearance = updated
            syncCardState()
        })
    }


    ///
    /// @fcn        CardDetailView.applySectionColor(_:preset:)
    /// @brief      Apply section color
    /// @details    Uses `updated.setSectionColor`
    ///
    /// @param[in]  custom  Custom (ProfileColor?)
    /// @param[in]  preset  Preset (ItemAccent?)
    ///
    /// @return     (Void) No return value
    ///
    private func applySectionColor(_ custom: ProfileColor?, preset: ItemAccent? = nil)
    {
        var updated = appearance ?? ItemAppearance()
        updated.setSectionColor(custom, preset: preset)
        appearance = updated.isEmpty ? nil : updated
        syncCardState()
    }


    ///
    /// @fcn        CardDetailView.sectionColorPicker
    /// @brief      Present section color picker in CardDetailView
    /// @details    Includes “Custom color…”, “Default” and “Section color” in the rendered content
    ///
    /// @return     (some View) section color picker view
    ///
    private var sectionColorPicker: some View
    {
        Menu
        {
            Button("Custom color…", systemImage: "paintpalette") {
                dismissEditing()
                showsSectionColor = true
            }
            Divider()
            Button {
                applySectionColor(nil)
            } label: {
                if appearance?.resolvedSectionColor == nil { Label("Default", systemImage: "checkmark") }
                else { Text("Default") }
            }
            ForEach(ItemAccent.allCases, id: \.self) { color in
                Button {
                    applySectionColor(nil, preset: color)
                } label: {
                    if appearance?.accent == color && appearance?.sectionColor == nil {
                        Label(color.rawValue.capitalized, systemImage: "checkmark")
                    } else { Text(color.rawValue.capitalized) }
                }
            }
        }
        label:
        {
            HStack {
                Text("Section color").foregroundStyle(.primary)
                Spacer()
                if let color = appearance?.resolvedSectionColor {
                    Circle().fill(color).frame(width: 20, height: 20)
                        .overlay(Circle().strokeBorder(.secondary.opacity(0.4)))
                }
                Text(appearance?.sectionColor?.hexString ?? appearance?.accent?.rawValue.capitalized ?? "Default")
                Image(systemName: "chevron.up.chevron.down").font(.caption)
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
    }

    ///
    /// @fcn        CardDetailView.dividerActions
    /// @brief      Present divider actions in CardDetailView
    /// @details    Includes “Move section to…”, “Move section earlier” and “Move section later” in
    ///             the rendered content
    ///
    /// @return     (some View) divider actions view
    ///
    @ViewBuilder private var dividerActions: some View
    {
        let header = workingCardSnapshot
        if header.isSectionHeader
        {
            Section
            {
                if cardMovementAccess.moveSection != nil
                {
                    Button("Move section to…", systemImage: "arrowshape.turn.up.right")
                    {
                        guard flushTextEdits() else { return }
                        dismissEditing()
                        showsSectionMove = true
                    }
                }
                sectionColorPicker
                if let lists = detailUndoContext?.lists,
                   let position = DaySections.position(of: header, in: lists.wrappedValue)
                {
                    Button("Move section earlier", systemImage: "arrow.up") { reorderSection(-1) }
                        .disabled(!position.earlier)
                    Button("Move section later", systemImage: "arrow.down") { reorderSection(1) }
                        .disabled(!position.later)
                }
            }
        }
        ItemDisplayFormatMenu(card: header) { updated in
            _ = saveDisplayAppearance(appearance, format: updated.displayFormat)
        }
    }

    ///
    /// @fcn        CardDetailView.reorderSection(_:)
    /// @brief      Handle reorder section for CardDetailView
    /// @details    Uses `DaySections.position` and `DaySections.moved`
    ///
    /// @param[in]  offset  Offset (Int)
    ///
    /// @return     (Void) No return value
    ///
    private func reorderSection(_ offset: Int)
    {
        guard flushTextEdits(), let lists = detailUndoContext?.lists,
              let position = DaySections.position(of: workingCardSnapshot, in: lists.wrappedValue),
              offset < 0 ? position.earlier : position.later else { return }
        let index = position.listIndex
        let cards = lists.wrappedValue[index].cards
        lists.wrappedValue[index].cards = DaySections.moved(cards, sectionID: recordID, offset: offset)
        closeDetail()
    }


    ///
    /// @fcn        CardDetailView.dividerEditor
    /// @brief      Present divider editor in CardDetailView
    /// @details    Includes “Section header”, “Section title (optional)” and “Show title” in the
    ///             rendered content
    ///
    /// @return     (some View) divider editor view
    ///
    private var dividerEditor: some View
    {
        let enabled = sectionSetting(\.sectionHeader, default: card.sectionHeading != nil)
        return ScrollView
        {
            VStack(alignment: .leading, spacing: 16)
            {
                Toggle("Section header", isOn: enabled)
                    .accessibilityIdentifier("divider.sectionHeader")
                if enabled.wrappedValue
                {
                    TextField("Section title (optional)", text: $titleText, axis: .vertical)
                        .textInputAutocapitalization(.sentences)
                        .font(.title2.weight(.bold))
                        .focused($focusedField, equals: .title)
                        .submitLabel(.done)
                        .onSubmit { dismissEditing() }
                        .onChange(of: titleText) {
                            // A legacy named section stays a section when its last character is removed.
                            if appearance?.sectionHeader == nil {
                                var updated = appearance ?? ItemAppearance()
                                updated.sectionHeader = true
                                appearance = updated
                            }
                            scheduleTextSave()
                        }
                    Toggle("Show title", isOn: sectionSetting(\.showsSectionTitle, default: true))
                        .disabled(titleText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Toggle("Collapse section", isOn: sectionSetting(\.sectionCollapsed, default: false))
                    sectionColorPicker
                    Text("This section includes everything below it up to the next section header. Hiding the title keeps it saved.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                else
                {
                    Text("Turn on Section header to group and collapse items beneath this divider.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .padding(16)
        }
        .sheet(isPresented: $showsSectionColor)
        {
            NavigationStack {
                PlenactColorEditor(title: "Section color", selection: Binding(
                    get: { appearance?.sectionColor ?? ProfileColor(resolving: appearance?.accent?.color ?? .teal) },
                    set: { applySectionColor($0) }
                ))
            }
        }
        .sheet(isPresented: $showsSectionMove)
        {
            SectionMoveSheet(heading: workingCardSnapshot) {
                hasMovedCard = true
                closeDetail()
            }
        }
    }

    ///
    /// @fcn        CardDetailView.followManualMove(_:)
    /// @brief      Handle follow manual move for CardDetailView
    /// @details    Sets `manuallyMovedNewNote` before returning
    ///
    /// @param[in]  result  Result (CardMoveResult)
    ///
    /// @return     (Void) No return value
    ///
    private func followManualMove(_ result: CardMoveResult)
    {
        manuallyMovedNewNote = true
        followMovedCard(result)
    }


    ///
    /// @fcn        CardDetailView.moveToStartDay(_:)
    /// @brief      Move to start day
    /// @details    Uses `DatabaseActivity.shared.report`
    ///
    /// @param[in]  day  Planning day to use
    ///
    /// @return     (Void) No return value
    ///
    private func moveToStartDay(_ day: Date)
    {
        proposedStartDestination = nil
        guard flushTextEdits(), let moved = cardMovementAccess.moveToDate?(
            workingCardSnapshot, relocatedCard?.ownerID ?? checklistCollectionID ?? personalCollectionID, day)
        else
        {
            DatabaseActivity.shared.report("The date was saved, but this item could not be moved. It remains in its current list")
            return
        }
        followMovedCard(moved)
    }


    ///
    /// @fcn        CardDetailView.body
    /// @brief      Build the card detail view interface
    /// @details    Includes “Edit item”, “Cancel” and “What came up? (optional)” in the rendered
    ///             content
    ///
    /// @return     (some View) card detail view content
    ///
    var body: some View         /* Card editing interface        */
    {                           /* Full card-detail presentation */
        ScrollViewReader
        {
            scrollProxy in
            ZStack
            {
                if isEditingLocked || requiresCompletedEditConfirmation
                {
                    ReadOnlyCardContent(
                        card: workingCardSnapshot, labels: labelLibrary,
                        onOpenAttachment:
                        {
                            activeSheet = .attachmentPreview($0)
                        }, showsUnlockHint: isEditingLocked, showsReadOnlyBadge: isEditingLocked,
                        onRequestEdit: requiresCompletedEditConfirmation ? { requestCompletedEdit() } : nil)
                    .environment(\.openURL, OpenURLAction { url in
                        guard url.scheme == "plenact-item" else { return .systemAction }
                        openDescriptionLink(url.absoluteString)
                        return .handled
                    })
                }
                else if displayFormat == .divider
                {
                    CardDetailComponent { AnyView(dividerEditor) }
                }
                else
                {
                    CardDetailComponent { AnyView(editableDetail(using: scrollProxy)) }
                }
            }

            // Keep scrolling content below the header even when the artwork shows through
            .clipped()
            .safeAreaInset(edge: .top, spacing: 0)
            {
                if presentation != .note || displayFormat == .divider || isEditingLocked || requiresCompletedEditConfirmation
                {
                    topHeader(using: scrollProxy)
                }
            }

            .modifier(
                LowerCornerBackShortcut(
                    action: (presentation != .note || displayFormat == .divider) ?
                    {
                        closeDetail()
                    } : nil,
                    reservesSpace: isEditingLocked || requiresCompletedEditConfirmation || displayFormat == .divider)
            )
            .padding(.bottom,
                presentation == .card && !isEditingLocked && displayFormat != .divider && workspaceBottomBarHeight > 0
                    ? -workspaceBottomBarTopInset : 0)
            .safeAreaInset(edge: .bottom, spacing: 0)
            {
                if toolbarPresentation == .note
                {
                    noteToolbar(using: scrollProxy)
                }
            }
            .modifier(FullWidthCardHeaderPhoto(card: workingCardSnapshot, raised: $headerRaised))
            .background
            {
                ZStack
                {
                    Color(.systemGroupedBackground)
                    StudioItemBackground(appearance: appearance, isNote: presentation == .note)
                }
                .ignoresSafeArea()
            }
            .alert("Edit completed item?", isPresented: $showsCompletedEditConfirmation)
            {
                Button("Edit item")
                {
                    completedEditApproved = true
                    let action = pendingCompletedEdit
                    pendingCompletedEdit = nil
                    action?()
                }
                Button("Cancel", role: .cancel) { pendingCompletedEdit = nil }
            }
            message:
            {
                Text("This item is marked complete. Are you sure you want to make changes? Editing will be allowed until you leave this item")
            }
            .interactiveDismissDisabled(focusesNewNoteTitle)
            .task
            {
                if focusesNewNoteTitle && !didFocusNewNoteTitle
                {
                    didFocusNewNoteTitle = true
                    await Task.yield()
                    focusedField = .title
                }
            }
            .protectsAppReturn()
            // Keep the Note's navigation toolbar at the screen bottom, beneath the keyboard.
            // The focused editor supplies its own accessory controls above the keyboard
            .ignoresSafeArea(.keyboard, edges: presentation == .note && displayFormat != .divider ? .bottom : [])
            .onAppear
            {
                guard !card.isSectionDivider else
                {
                    return
                }

                libraryItemOpened(card.id)

                let owner =             /* Owning collection or Week */
                checklistCollectionID
                ?? checklistTypePlanningAccess?.document.weeks.first(where:
                    {
                        $0.startKey == checklistTypePlanningAccess?.document.currentWeekKey
                    })?.id

                if let owner
                {
                    ActivityRecentStore.remember(LibraryRecentItem(collectionID: owner, cardID: card.id))
                }
            }
            .onAppear
            {
                PlenactKeyboard.shared.setContext(
                    keyboardContextID,
                    actions: KeyboardCardActions(
                        exit:
                        {
                            dismissEditing();
                            syncCardState();
                            closeDetail()
                        },
                        previous: keyboardNavigation.previous.map
                        {
                            action in
                            {
                                guard flushTextEdits() else { return }
                                dismissEditing();
                                action()
                            }
                        },
                        next: keyboardNavigation.next.map
                        {
                            action in
                            {
                                guard flushTextEdits() else { return }
                                dismissEditing();
                                action()
                            }
                        },
                        attachment:
                        {
                            guard !isEditingLocked else
                            {
                                return
                            }
                            ;
                            dismissEditing();

                            activeSheet = .attachmentSources
                        },
                        checklist:
                        {
                            guard !isEditingLocked else
                            {
                                return
                            }
                            ;
                            dismissEditing();

                            showsNoteDetails = true;

                            addChecklist(using: scrollProxy)
                        },
                        showsUpperBorder: true
                    ))
            }
            .modifier(DescriptionLinkPresentation(editing: $editingLink, destination: $linkedDestination,
                missing: $missingLink, workspace: { stepWorkspace }, apply: saveDescriptionLink,
                open: openDescriptionLink))
            .onDisappear
            {
                _ = flushTextEdits()
                completedEditApproved = false
                pendingCompletedEdit = nil
                textSaves.cancel()
                PlenactKeyboard.shared.removeContext(keyboardContextID)
            }
            .onAppear
            {
                itemToolbar.reset()
                workspaceItemToolbarVisibility(itemToolbar, toolbarPresentation)
            }
            .onDisappear
            {
                workspaceItemToolbarVisibility(itemToolbar, nil)
            }
            .onChange(of: toolbarPresentation)
            {
                _, presentation in
                itemToolbar.reset()
                workspaceItemToolbarVisibility(itemToolbar, presentation)
            }
            .task(id: toolbarPresentation)
            {
                guard toolbarPresentation == .card else { return }
                do
                {
                    try await Task.sleep(for: .milliseconds(1_500))
                    try Task.checkCancellation()
                }
                catch
                {
                    return
                }

                withAnimation(reduceToolbarMotion ? nil : .easeInOut(duration: 0.25))
                {
                    itemToolbar.hideIfIdle()
                }
            }
            .modifier(CompletionReflectionSuggestion(request: $completionSuggestion,
                currentCard: { _ in workingCardSnapshot },
                onSave: { _, eventID, rating, text in
                    saveCompletionReflection(eventID, rating, text)
                }, onDelete: { _, event in deleteEarlierCompletion(event) }))
            .navigationTitle("")
            .toolbar(.hidden, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(true)
            .onChange(of: focusedField)
            {
                _, field in
                if let field
                {
                    hideNoteDetailsForWriting(field)
                    richTextFocusedField = nil
                }

                if field == nil { _ = flushTextEdits() }
                if editingHeaderField != nil
                {
                    // Keep the header editing session alive while switching between its fields
                    if field == .title || field == .subtitle
                    {
                        editingHeaderField = field
                    }
                    else
                    {
                        editingHeaderField = nil
                    }
                }
            }
            .onChange(of: selectedCoverPhoto)
            {
                _, photoItem in
                guard let photoItem else
                {
                    return
                }                       /* Newly selected library media awaiting cover import */


                let requestID = UUID()          /* Identity used to reject superseded cover imports */

                coverImportID = requestID

                Task
                {
                    await importPhotos(from: [photoItem], coverRequestID: requestID)
                }
            }
            .onChange(of: selectedPhotoItems)
            {
                _, photoItems in
                guard !photoItems.isEmpty else
                {
                    return
                }

                Task
                {
                    await importPhotos(from: photoItems)
                }
            }

            .alert(lastSavedHistoryCard.isMissed ? "Edit missed note" : "Mark missed?", isPresented: $showsMissedEditor)
            {
                TextField("What came up? (optional)", text: $missedDraft)
                Button(lastSavedHistoryCard.isMissed ? "Save" : "Mark missed") { saveMissedNote(missedDraft) }
                Button("Cancel", role: .cancel) {}
            }
            message:
            {
                Text("Keep this item in your plan without counting it as complete. Reminders will pause for this item only.")
            }
            .alert("Today’s Focus title", isPresented: $showsFocusTitleEditor)
            {
                TextField("Use card or note title", text: $focusTitleDraft)
                Button("Save")
                {
                    _ = saveFocusTitle(focusTitleDraft)
                }
                Button("Cancel", role: .cancel) {}
            }
            message:
            {
                Text(
                    """
                    Use a shorter title in Today’s Focus. Leave this blank to use the card or note \
                    title
                    """
                )
            }
            .alert("Could not update Activity", isPresented: $showsActivitySaveFailure)
            {
                Button("OK", role: .cancel) {}
            }
            message:
            {
                Text("Activity visibility was not saved. Please try again")
            }
            .alert("Attachment notice", isPresented: $showingAttachmentNotice)
            {
                Button("OK", role: .cancel)
                {
                }
            }
            message:
            {
                Text(attachmentNoticeMessage)
            }

            .alert("Mark this past-day task complete?", isPresented: Binding(
                get: { pastDayCompletion != nil },
                set: { if !$0 { pastDayCompletion = nil } }), presenting: pastDayCompletion)
            {
                request in
                Button("Mark Complete") { confirmPastDayCompletion(request) }
                Button("Cancel", role: .cancel) { pastDayCompletion = nil }
            }
            message:
            {
                request in
                Text(PastDayCompletion.message(
                    day: request.day,
                    calendar: checklistTypePlanningAccess?.document.calendar ?? .current))
            }

            .alert(
                "Permanently delete this \(displayFormat.title.lowercased())?", isPresented: $showingDeleteConfirmation
            )
            {
                Button("Delete \(displayFormat.title)", role: .destructive, action: deleteCard)
                Button("Cancel", role: .cancel)
                {
                }
            }
            message:
            {
                Text(
                    """
                    This deletes this \(displayFormat.title.lowercased()) and its \
                    description, checklists, comments, member and label assignments, and \
                    attachments. Undo is available briefly after deletion
                    """
                )
            }

            .confirmationDialog("Move this item to its Start day?", isPresented: $showsStartDestinationChoice, titleVisibility: .visible)
            {
                if let day = proposedStartDestination
                {
                    Button("Move to " + day.formatted(date: .abbreviated, time: .omitted))
                    {
                        moveToStartDay(day)
                    }
                }
                Button("Keep in current list", role: .cancel) { proposedStartDestination = nil }
            }
            message:
            {
                Text("START DATE\n" + (proposedStartDestination?.formatted(date: .complete, time: .omitted) ?? "")
                    + "\n\nMove this same item to that day's list, or keep its current list. Its saved dates and content are preserved")
            }
            .sheet(item: $activeSheet, onDismiss:
            {
                if let day = proposedStartDestination
                {
                    if focusesNewNoteTitle && !manuallyMovedNewNote { moveToStartDay(day) }
                    else { showsStartDestinationChoice = true }
                }
            })
            {
                sheet in
                switch sheet
                {
                case .location:
                    CardLocationOptionsSheet(location: location, options: locationOptions)
                    {
                        value, options in

                        let previousOptions = locationOptions
                        let previous = location         /* Previous value for comparison */

                        location = CardLocation.normalized(value)
                        locationOptions = options

                        guard syncCardState() else
                        {
                            location = previous
                            locationOptions = previousOptions

                            return false
                        }
                        return true
                    }
                    .presentationDetents([.medium, .large])
                    .databaseActivityOverlay()

                case .completionReflection:
                    CompletionReflectionSheet(card: workingCardSnapshot,
                                              onSave: saveCompletionReflection, onDelete: deleteEarlierCompletion)
                case .editHistory:
                    CardEditHistorySheet(card: $lastSavedHistoryCard,
                        canUndo: !isEditingLocked && !requiresCompletedEditConfirmation && (onTitleToggle != nil || relocatedCard != nil),
                        onUndo: undoRevision, onClear: clearRevisionHistory, onMetadata: saveMetadata)

                case .expectedWindow:
                    ExpectedWindowEditor(start: startDate ?? listedOnDate ?? .now, finish: dueDate,
                                         expected: startIntent.expected == true, save: saveExpectedWindow)
                        .databaseActivityOverlay()

                case .date(let field):          /* Date field selected for editing */
                    CardDateEditorSheet(
                        title: field.title,
                        date: field == .start ? startDate : dueDate,
                        kind: field == .start ? startDateKind : dueDateKind,
                        oppositeDate: field == .start ? dueDate : startDate,
                        oppositeKind: field == .start ? dueDateKind : startDateKind,
                        isStart: field == .start,
                        reminder: workingCardSnapshot.planReminder,
                        reminderDay: relocatedCard == nil ? listedOnDate : relocatedCard?.day,
                        intent: field == .start ? startIntent : finishIntent,
                        onSchedule: { schedule, reminder in
                            saveDate(schedule.date, kind: schedule.kind, for: field,
                                reminderOverride: field == .start ? .some(reminder) : nil, intent: schedule.intent)
                        })
                    .presentationDetents([.large])
                    .databaseActivityOverlay()

                case .reactions:
                    ItemReactionPicker(
                        selected: Set((reactions ?? []).filter
                            {
                                $0.authorID == reactionAuthorID
                            } .map(\.emoji)),
                        onChoose: toggleReaction)
                case .members:
                    CardMembersSheet(members: members, memberColors: memberColors)
                    {
                        updatedMembers in

                        members = updatedMembers

                        syncCardState(members: updatedMembers)
                    }

                    .presentationDetents([.medium, .large])
                    .databaseActivityOverlay()

                case .planReminder:
                    CardDetailComponent
                    {
                        AnyView(PlanItemReminderEditor(card: workingCardSnapshot, owningDay: relocatedCard == nil ? listedOnDate : relocatedCard?.day)
                        { updated in
                            let previous = planReminder
                            planReminder = updated
                            guard syncCardState() else { planReminder = previous; return false }
                            return true
                        })
                    }
                case .labels:
                    CardLabelsSheet(library: currentListTitle == BrewSpace.title ? labelLibrary.includingBrew : labelLibrary,
                                    selectedLabelIDs: selectedLabelIDs)
                    {
                    updatedLibrary, updatedLabelIDs in

                        labelLibrary = updatedLibrary
                        selectedLabelIDs = updatedLabelIDs

                        syncCardState(labelIDs: updatedLabelIDs)
                    }

                    .presentationDetents([.large])
                    .databaseActivityOverlay()

                case .attachmentSources:
                    CardAttachmentSourceSheet(
                        photoSelection: $selectedPhotoItems,
                        onAddLink:
                        {
                            activeSheet = .addLink
                        },
                        onPasteClipboard: addClipboardAttachment,
                        onComingSoon: showAttachmentSourceComingSoon,
                        onAddDrawing:
                        {
                            activeSheet = .addDrawing(DrawingCaptureDraft())
                        }
                    )
                    .databaseActivityOverlay()

                case .noteAttachments:
                    noteAttachmentsSheet
                    .databaseActivityOverlay()

                case .appearance:
                    ItemAppearanceSheet(
                        title: titleText,
                        appearance: appearance,
                        onOpenCover: displayFormat == .divider ? nil :
                        {
                            showsAppearanceCover = true
                        },
                        onOpenLayout:
                        {
                            showsLayoutEditor = true
                        },
                        displayFormat: displayFormat,
                        onSaveDisplay: saveDisplayAppearance
                    )
                    {
                        updated in
                        saveDisplayAppearance(updated, format: displayFormat)
                    }
                    .sheet(isPresented: $showsAppearanceCover)
                    {
                        cardCoverPanel
                        {
                            showsAppearanceCover = false
                        }
                    }
                    .sheet(isPresented: $showsLayoutEditor)
                    {
                        CardLayoutEditor(layout: sectionLayout)
                        {
                            updated in

                            let previous = sectionLayout        /* Previous value for comparison */

                            sectionLayout = updated

                            if syncCardState()
                            {
                                return true
                            }

                            sectionLayout = previous

                            return false
                        }
                    }


                case .cover:
                    cardCoverPanel
                    {
                        activeSheet = nil
                    }


                case .addDrawing(let draft):
                    DrawingCaptureEditor(initial: draft, onSave: addDrawingAttachment)
                    .databaseActivityOverlay()

                case .addLink:
                    CardLinkAttachmentSheet(onSave: addWebLink)
                    .databaseActivityOverlay()

                case .attachmentPreview(let attachment):        /* Media selected for preview */
                    CardAttachmentPreview(
                        attachment: attachment,
                        onRemoveCover: !isEditingLocked && !requiresCompletedEditConfirmation && attachment.id == coverAttachmentID ? {
                            setCover(nil)
                            if coverAttachmentID == nil { activeSheet = nil }
                        } : nil,
                        onUpdateCover: !isEditingLocked && !requiresCompletedEditConfirmation && attachment.id == coverAttachmentID ? {
                            activeSheet = .cover
                        } : nil,
                        onSaveDrawing:
                        {
                            replacement in
                            guard let index = attachments.firstIndex(where:
                                {
                                    $0.id == replacement.id
                                }) else
                            {
                                return false
                            }

                            let previous = attachments          /* Previous value for comparison */

                            attachments[index] = replacement

                            guard syncCardState(attachments: attachments) else
                            {
                                attachments = previous;

                                return false
                            }

                            return true
                        }
                    )
                    .databaseActivityOverlay()

                case .actionDetail(let checklistID, let itemID):        /* Selected checklist and action IDs        */
                    if let checklist = checklists.first(where:
                        {                                               /* Checklist containing the selected action */
                            $0.id == checklistID
                        }),                                             /* Owning checklist              */
                    let item = checklist.items.first(where:
                        {
                            $0.id == itemID
                        }
                    ),                                                  /* Selected action               */
                    case .actionDetail(let detail) = item.content
                    {                                                   /* Reduced Action Detail payload */
                        ChecklistActionDetailView(
                            title: item.title,
                            detail: detail,
                            currentUserName: currentUserName
                        )
                        {
                            updatedDetail in
                            updateActionDetail(
                                checklistID: checklistID,
                                itemID: itemID,
                                detail: updatedDetail
                            )
                        }

                        .databaseActivityOverlay()
                    }
                    else
                    {
                        ContentUnavailableView(
                            "Action unavailable",
                            systemImage: "doc.text.magnifyingglass",
                            description: Text("This checklist action could not be found")
                        )
                    }
                }
            }
        }
    }
}


///
/// Render each detail component in its own SwiftUI body evaluation A concrete child releases the
/// parent's construction stack before resolving child metadata Wrapping an eagerly evaluated getter
/// in AnyView alone does not provide that stack boundary
///
/// @section    Purpose
///     Defer construction of Card detail content to limit stack use
///
private struct CardDetailComponent: View
{
    let content: () -> AnyView

    ///
    /// @fcn        CardDetailComponent.body
    /// @brief      Build the component after SwiftUI has mounted its parent
    /// @details    Returns `content()`
    ///
    /// @return     (some View) card detail component content
    ///
    var body: some View
    {
        content()
    }
}
