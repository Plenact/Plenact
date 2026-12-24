// -------------------------------------------------------------------------------------------------
// @file       AppearanceEditors.swift
// @brief      Draft appearance and List surface controls
// @details    Edits colors, icons, backgrounds, preview choices, and inline capture styling through
//             owner-accepted saves
//
// -------------------------------------------------------------------------------------------------
import AVKit
import Foundation
import ImageIO
import PencilKit
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers


///
/// Edits appearance overrides in a checked draft
///
/// @section    Purpose
///     Coordinates icon, banner, List background, capture colors, and optional display format; a
///     rejected save keeps the editor open
///
struct ItemAppearanceSheet: View
{
    let title:                       String                                             /* User-facing title             */
    let onSave:                      (ItemAppearance?) -> Bool                          /* Persist the edited value      */
    let onOpenCover:                 (()               -> Void)?                        /* Open cover callback           */
    let onOpenLayout:                (()               -> Void)?                        /* Open layout callback          */
    let showsListBackground:         Bool                                               /* List Background visibility    */
    let inheritedAddItemTextColor:   Color?                                             /* Inherited add item text color */
    let onSaveDisplay:               ((ItemAppearance?, ItemDisplayFormat) -> Bool)?    /* Save display callback         */
    @State private var draft:        ItemAppearance                                     /* Local editing draft           */

    @State private var draftDisplay: ItemDisplayFormat?         /* Draft display                  */
    @Environment(\.dismiss) private var dismiss                 /* Close the current presentation */


    ///
    /// @fcn        ItemAppearanceSheet.init(title:appearance:onOpenCover:onOpenLayout:showsListBackground:displayFormat:onSaveDisplay:inheritedAddItemTextColor:onSave:)
    /// @brief      Initialize editable appearance and optional display controls
    /// @details    Seeds local draft state from the supplied appearance and display format and
    ///             retains the checked save and auxiliary-editor callbacks
    ///
    /// @param[in]  title                      Display title or proposed title text
    /// @param[in]  appearance                 Optional or explicit appearance overrides supplied by
    ///                                        the caller
    /// @param[in]  onOpenCover                Optional action for opening the cover editor
    /// @param[in]  onOpenLayout               Optional action for opening the section-layout editor
    /// @param[in]  showsListBackground        Whether list-background controls are available in
    ///                                        this appearance editor
    /// @param[in]  displayFormat              Optional item display format to edit with its
    ///                                        appearance
    /// @param[in]  onSaveDisplay              Optional checked save callback for appearance and
    ///                                        item display format
    /// @param[in]  inheritedAddItemTextColor  Resolved Board color used when this List has no
    ///                                        override
    /// @param[in]  onSave                     Save callback returning true only when the owner
    ///                                        accepts the edited value
    ///
    /// @return     (ItemAppearanceSheet) initialized instance
    ///
    init(
        title:                     String,
        appearance:                ItemAppearance?,
        onOpenCover:               (() -> Void)? = nil,
        onOpenLayout:              (() -> Void)? = nil,
        showsListBackground:       Bool               = false,
        displayFormat:             ItemDisplayFormat? = nil,
        onSaveDisplay:             ((ItemAppearance?, ItemDisplayFormat) -> Bool)? = nil,
        inheritedAddItemTextColor: Color? = nil,
        onSave:                    @escaping (ItemAppearance?) -> Bool
    )
    {
        self.title = title
        self.showsListBackground = showsListBackground
        self.inheritedAddItemTextColor = inheritedAddItemTextColor
        self.onSave = onSave
        self.onOpenCover = onOpenCover
        self.onOpenLayout = onOpenLayout
        self.onSaveDisplay = onSaveDisplay
        _draftDisplay = State(initialValue: displayFormat)
        _draft = State(initialValue: appearance ?? ItemAppearance())
    }


    ///
    /// @fcn        ItemAppearanceSheet.body
    /// @brief      Build the item appearance sheet interface
    /// @details    Includes “Display as”, “Checklists” and “Show completed count” in the rendered
    ///             content
    ///
    /// @return     (some View) item appearance sheet content
    ///
    var body: some View         /* Item Appearance layout */
    {
        NavigationStack
        {
            Form
            {
                if !showsListBackground
                {
                    ItemIconPicker(selection: $draft)
                }

                StudioSurfaceSettings(surface: $draft.studioSurface, header: $draft.background, italic: $draft.subtitleItalic,
                    titleColor: $draft.cardTitleColor, textColor: $draft.cardTextColor)
                if showsListBackground
                {
                    StudioSurfaceSettings(surface: $draft.studioCardSurface, title:
                        "Default Card and Note artwork"
                    )
                }

                if draftDisplay != nil
                {
                    Section("Display as")
                    {
                        Picker(
                            "Format",
                            selection: Binding(
                                get:
                                {
                                    draftDisplay ?? .card
                                }, set:
                                {
                                    draftDisplay = $0
                                }
                            )
                        )
                        {
                            ForEach(ItemDisplayFormat.allCases)
                            {
                                format in
                                Label(format.title, systemImage: format.symbol).tag(format)
                            }
                        }
                        .accessibilityIdentifier("appearance.displayFormat")
                        Text(
                            """
                            Changes how this item is displayed. Its writing, actions, dates, and \
                            photos are retained
                            """
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        if draftDisplay == .picture
                        {
                            Text(
                                """
                                Picture uses the selected Card Cover. Save this format, then \
                                choose a picture in Card Cover if needed
                                """
                            )
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                    }
                }

                Section("Checklists")
                {
                    Toggle("Show completed count", isOn: Binding(
                        get: { draft.showsChecklistCompletedCount ?? true },
                        set: { draft.showsChecklistCompletedCount = $0 }))
                    .accessibilityIdentifier("appearance.checklistCompletedCount")
                    Text(showsListBackground
                         ?
                             """
                             Used as the initial setting for new Cards and Notes in this List. \
                             Existing items keep their own choice
                             """
                         :
                             """
                             Used as the initial setting for new checklists in this item. Existing \
                             checklists keep their own choice
                             """
                         )
                        .font(.caption).foregroundStyle(.secondary)
                }

                Section("Subtitle style")
                {
                    Picker("Italic subtitle", selection: $draft.subtitleItalic)
                    {
                        Text("Inherit").tag(Optional<Bool>.none)
                        Text("Regular").tag(Optional(false))
                        Text("Italic").tag(Optional(true))
                    }
                    .accessibilityIdentifier("appearance.subtitleItalic")
                    Text(
                        """
                        Inherit uses the parent List or Board setting. This also becomes the \
                        default for items inside a List
                        """
                    )
                        .font(.caption).foregroundStyle(.secondary)
                }

                if draftDisplay == .card
                {
                    Section("Subtitle")
                    {
                        Toggle(
                            "Hide subtitle when empty",
                            isOn: Binding(
                                get:
                                {
                                    draft.hideEmptySubtitle == true
                                },
                                set:
                                {
                                    draft.hideEmptySubtitle = $0 ? true : nil
                                }
                            )
                        )
                        .accessibilityIdentifier("appearance.hideEmptySubtitle")
                        Text(
                            """
                            Filled subtitles stay visible. Use Add subtitle from the card menu to \
                            write one when the empty field is hidden
                            """
                        )
                        .font(.caption).foregroundStyle(.secondary)
                    }

                    if let onOpenLayout
                    {
                        Section("Card Layout")
                        {
                            Button("Layout", systemImage: "rectangle.3.group", action: onOpenLayout)
                            .accessibilityIdentifier("appearance.layout")
                        }
                    }
                }

                if showsListBackground || (draftDisplay != nil && draftDisplay != .divider)
                {
                    Section("Card display")
                    {
                        CardDisplayProfilePicker(selection: $draft.cardDetail)
                        Text(
                            showsListBackground
                            ?
                                """
                                Unchanged follows the Board or existing layout. Individual items \
                                can override this List
                                """
                            :
                                """
                                Unchanged follows the List, then Board. This changes the list \
                                preview; opening the item still shows its full contents
                                """
                        )
                        .font(.footnote).foregroundStyle(.secondary)
                    }
                }

                if showsListBackground || draftDisplay != .divider
                {
                    PreviewTextColorsSection(
                        titleColor: $draft.cardTitleColor, textColor: $draft.cardTextColor,
                        explanation: showsListBackground
                        ?
                            """
                            Unchanged follows the Board. Individual Cards and Notes can override \
                            this List. Colors affect previews only
                            """
                        :
                            """
                            Unchanged follows the List, then Board. Colors affect previews only; \
                            opened editors, dates, labels, and status indicators keep their own \
                            styling
                            """
                    )
                }

                if showsListBackground
                {
                    AddItemTextColorSection(
                        selection: $draft.addItemTextColor,
                        defaultColor: inheritedAddItemTextColor ?? BoardAppearance().resolvedAddItemTextColor(
                            list: nil, title: title)?.color ?? .primary)
                }

                Section("Preview")
                {
                    HStack
                    {
                        ItemAppearanceMark(appearance: draft)
                        Text(title).font(.headline)
                    }
                }

                if showsListBackground && KanbanList.defaultHeaderIcon(for: title) == nil
                {
                    Section("List header")
                    {
                        Toggle(
                            "Show icon in title bar",
                            isOn: Binding(
                                get:
                                {
                                    draft.showsIconInHeader ?? (KanbanList.defaultHeaderIcon(for: title) != nil)
                                },
                                set:
                                {
                                    draft.showsIconInHeader = $0
                                }
                            ))
                        Text(
                            """
                            Show this List's icon beside its title when opening the List or Day \
                            view
                            """
                        )
                        .font(.footnote).foregroundStyle(.secondary)
                    }
                }

                if showsListBackground
                {
                    Section("Icon color")
                    {
                        ListIconColorPicker(
                            selection: $draft.iconColor, fixedColor: KanbanList.fixedHeaderIconColor(for: title))
                    }
                }

                if showsListBackground
                {
                    ItemIconPicker(selection: $draft)

                    Section("List background")
                    {
                        Picker("Background color", selection: $draft.listBackground)
                        {
                            Text("Use Board default").tag(Optional<KanbanListTint>.none)
                            ForEach(KanbanListTint.allCases)
                            {
                                tint in
                                Text(tint.title).tag(Optional(tint))
                            }
                        }
                        .accessibilityIdentifier("appearance.listBackground")
                        ListSurfaceOpacityPicker(
                            title: title, tint: draft.listBackground ?? .neutral,
                            opacity: Binding(
                                get:
                                {
                                    draft.resolvedListBackgroundOpacity
                                },
                                set:
                                {
                                    draft.listBackgroundOpacity = $0
                                }
                            ))
                        Text(
                            """
                            Only the List surface fades. Cards, text and controls stay fully \
                            visible. Save applies your choice; Cancel discards it
                            """
                        )
                        .font(.caption).foregroundStyle(.secondary)
                        Text(
                            """
                            A subtle color behind the items in this Board’s list. Use Board \
                            default inherits the Board’s choice; Default keeps a neutral \
                            background
                            """
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }

                if !showsListBackground && draftDisplay != .divider
                {
                    Section("Card background")
                    {
                        Picker("Background color", selection: $draft.cardBackground)
                        {
                            Text("Use Board default").tag(Optional<KanbanListTint>.none)
                            ForEach(KanbanListTint.allCases)
                            {
                                tint in
                                Text(tint.title).tag(Optional(tint))
                            }
                        }
                        .accessibilityIdentifier("appearance.cardBackground")
                        Text(
                            """
                            A soft color behind this item's list and Gallery preview. Default \
                            keeps the Card neutral; Use Board default follows its Board
                            """
                        )
                        .font(.caption).foregroundStyle(.secondary)
                    }
                }

                if showsListBackground || draftDisplay == .divider
                {
                    Section("Banner background")
                    {
                        Picker("Background color", selection: $draft.background)
                        {
                            Text(showsListBackground ? "Use Board default" : "None").tag(Optional<ItemAccent>.none)
                            ForEach(ItemAccent.allCases, id: \.self)
                            {
                                color in
                                Text(color.rawValue.capitalized).tag(Optional(color))
                            }
                        }
                        .accessibilityIdentifier("appearance.background")
                        Text(
                            """
                            A soft color across the full header and upper bar, independent of the icon
                            """
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }
                else
                {
                    ItemBannerSettings(title: title, draft: $draft)
                }

                if let onOpenCover
                {
                    Section("Photos & Appearance")
                    {
                        Button("Photos & Appearance", systemImage: "photo", action: onOpenCover)
                        .accessibilityIdentifier("appearance.cover")
                        Text(
                            """
                            Header and cover photo changes apply immediately and are \
                            separate from saving or canceling the icon and background draft
                            """
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }

                Section
                {
                    Button("Reset appearance")
                    {
                        draft = ItemAppearance()
                    }
                    .accessibilityIdentifier("appearance.reset")
                    Text(
                        """
                        Icon and background are optional and independent. Titles, covers, photos, \
                        and other content stay unchanged. Save applies your choices; Cancel \
                        discards them
                        """
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Appearance")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction)
                {
                    Button("Cancel")
                    {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction)
                {
                    Button("Save")
                    {
                        if draft.background == nil { draft.bannerStyle = nil }
                        let appearance =                /* Resolved appearance choices */
                            draft.isEmpty ? nil : draft
                        let saved: Bool                 /* Saved state under review    */

                        if let draftDisplay, let onSaveDisplay
                        {
                            saved = onSaveDisplay(appearance, draftDisplay)
                        }
                        else
                        {
                            saved = onSave(appearance)
                        }

                        if saved
                        {
                            dismiss()
                        }
                    }
                    .accessibilityIdentifier("appearance.save")
                }
            }
        }
        .databaseActivityOverlay()
    }
}


///
/// Edits Board and List surface appearance as a draft
///
/// @section    Purpose
///     Combines backgrounds, imported photos, preview colors, and optional List surface controls
///     before handing the result to the owner
///
struct BoardAppearanceSheet: View
{
    @State private var isImportingPhoto = false         /* Importing Photo state        */
    let allowsCollectionBackground:          Bool       /* Allows collection background */

    @State private var photoSelection: PhotosPickerItem?                                                                /* Photo selection               */
    @State private var draftPhoto:     Data?                                                                            /* Draft photo                   */
    @State private var backgroundError:      String?                                                                    /* Background error              */
    var defaultCollectionBackground:         CollectionBackground? =                                                    /* Default collection background */
        nil
    @State private var draft:                BoardAppearance                                                            /* Local editing draft           */
    let listSurface:                         KanbanList?                                                                /* List surface                  */
    let onSaveListSurface:                   ((Double, Bool, PersonalCollectionIcon, ProfileColor?) -> Void)?           /* Save list surface callback    */
    @State private var draftSurfaceOpacity:  Double                                                                     /* Draft surface opacity         */
    @State private var draftShowsHeaderIcon: Bool                                                                       /* Draft shows header icon       */
    @State private var draftHeaderIcon:      PersonalCollectionIcon                                                     /* Draft header icon             */
    @State private var applyToAll = false                                                                               /* Apply to all                  */
    @State private var draftPresentation: BoardPresentation                                                             /* Draft presentation            */
    let onSavePresentation:               ((BoardPresentation)    -> Void)?                                             /* Save presentation callback    */
    let onSave:                           (BoardAppearance, Bool) -> Bool                                               /* Persist the edited value      */

    @State private var draftIconColor:       ProfileColor?      /* Draft icon color               */
    @Environment(\.dismiss) private var dismiss                 /* Close the current presentation */


    ///
    /// @fcn        BoardAppearanceSheet.init(appearance:presentation:onSavePresentation:allowsCollectionBackground:defaultCollectionBackground:listSurface:listHeaderIcon:onSaveListSurface:onSave:)
    /// @brief      Seed board appearance and optional list-surface editing
    /// @details    Builds independent draft values for presentation, surface opacity, icon
    ///             visibility, icon color, and inherited defaults before retaining the save
    ///             callbacks
    ///
    /// @param[in]  appearance                   Optional or explicit appearance overrides supplied
    ///                                          by the caller
    /// @param[in]  presentation                 Card, note, or board presentation selected by the
    ///                                          caller
    /// @param[in]  onSavePresentation           Optional callback for committing the chosen board
    ///                                          presentation
    /// @param[in]  allowsCollectionBackground   Whether the editor should offer collection-level
    ///                                          background controls
    /// @param[in]  defaultCollectionBackground  Built-in collection background used when no
    ///                                          explicit override is selected
    /// @param[in]  listSurface                  Optional list whose surface and header settings are
    ///                                          being edited
    /// @param[in]  listHeaderIcon               Inherited icon used when the list has no explicit
    ///                                          header choice
    /// @param[in]  onSaveListSurface            Optional callback for saving list opacity, header
    ///                                          visibility, icon, and icon color
    /// @param[in]  onSave                       Save callback returning true only when the owner
    ///                                          accepts the edited value
    ///
    /// @return     (BoardAppearanceSheet) initialized instance
    ///
    init(
        appearance:                  BoardAppearance,
        presentation:                BoardPresentation = .standard,
        onSavePresentation:          ((BoardPresentation) -> Void)? = nil,
        allowsCollectionBackground:  Bool                    = false,
        defaultCollectionBackground: CollectionBackground?   = nil,
        listSurface:                 KanbanList?             = nil,
        listHeaderIcon:              PersonalCollectionIcon? = nil,
        onSaveListSurface:           ((Double, Bool, PersonalCollectionIcon, ProfileColor?) -> Void)? = nil,
        onSave:                      @escaping (BoardAppearance, Bool)                      -> Bool
    )
    {
        _draftShowsHeaderIcon = State(initialValue: listSurface?.showsIconInHeader ?? false)
        _draftHeaderIcon = State(
            initialValue: listSurface?.appearance?.icon ?? listHeaderIcon ?? KanbanList.defaultHeaderIcon(
                for: listSurface?.title ?? "") ?? .notes)
        _draftIconColor = State(initialValue: listSurface?.appearance?.iconColor)
        self.listSurface = listSurface
        self.onSaveListSurface = onSaveListSurface
        _draftSurfaceOpacity = State(initialValue: listSurface?.appearance?.resolvedListBackgroundOpacity ?? 1)
        self.allowsCollectionBackground = allowsCollectionBackground
        self.defaultCollectionBackground = defaultCollectionBackground
        _draft = State(initialValue: appearance)
        _draftPresentation = State(initialValue: presentation)
        self.onSavePresentation = onSavePresentation
        self.onSave = onSave
    }


    ///
    /// @fcn        BoardAppearanceSheet.body
    /// @brief      Build the board appearance sheet interface
    /// @details    Includes “List header”, “Show icon in title bar” and “Header icon” in the
    ///             rendered content
    ///
    /// @return     (some View) board appearance sheet content
    ///
    var body: some View         /* Board Appearance layout */
    {
        NavigationStack
        {
            Form
            {
                StudioSurfaceSettings(surface: $draft.studioSurface, title: "Board artwork", header: $draft.bannerBackground,
                    italic: $draft.subtitleItalic, titleColor: $draft.cardTitleColor, textColor: $draft.cardTextColor)
                StudioSurfaceSettings(surface: $draft.studioCardSurface, title:
                    "Default Card and Note artwork"
                )

                if allowsCollectionBackground
                {
                    collectionBackgroundSection
                }

                if let listSurface
                {
                    if !listSurface.hasFixedHeaderIcon
                    {
                        Section("List header")
                        {
                            Toggle("Show icon in title bar", isOn: $draftShowsHeaderIcon)
                            Picker("Header icon", selection: $draftHeaderIcon)
                            {
                                ForEach(PersonalCollectionIcon.allCases, id: \.self)
                                {
                                    icon in
                                    Label(icon.title, systemImage: icon.rawValue).tag(icon)
                                }
                            }
                            .disabled(!draftShowsHeaderIcon)
                        }
                    }

                    Section("Icon color")
                    {
                        ListIconColorPicker(
                            selection: $draftIconColor,
                            fixedColor: KanbanList.fixedHeaderIconColor(for: listSurface.title))
                    }

                    Section("List surface")
                    {
                        ListSurfaceOpacityPicker(
                            title: listSurface.title,
                            tint: listSurface.appearance?.listBackground ?? draft.listBackground ?? .neutral,
                            opacity: $draftSurfaceOpacity)
                        Text(
                            """
                            Fades only the surface behind this List's cards. Cards and controls \
                            stay fully visible. Save applies your choice; Cancel discards it
                            """
                        )
                        .font(.footnote).foregroundStyle(.secondary)
                    }
                }

                if onSavePresentation != nil
                {
                    Section("Display")
                    {
                        Picker("Board presentation", selection: $draftPresentation)
                        {
                            ForEach(BoardPresentation.allCases)
                            {
                                option in
                                Text(option.title).tag(option)
                            }
                        }
                        .pickerStyle(.menu)
                    }
                }

                Section("Subtitle style")
                {
                    Toggle("Italic subtitle", isOn: Binding(
                        get:
                        {
                            draft.subtitleItalic == true
                        },
                        set:
                        {
                            draft.subtitleItalic = $0 ? true : nil
                        }
                    ))
                    .accessibilityIdentifier("boardAppearance.subtitleItalic")
                    Text(
                        """
                        Sets the default for this Board, its Lists, and their Cards and Notes. \
                        Individual items can override it
                        """
                    )
                        .font(.caption).foregroundStyle(.secondary)
                }

                Section("Card display")
                {
                    CardDisplayProfilePicker(selection: $draft.cardDetail)
                    Text(
                        """
                        Unchanged keeps the existing layout. Compact emphasizes titles and small \
                        indicators; Detailed includes supporting content. Lists and individual \
                        items can override this choice
                        """
                    )
                    .font(.footnote).foregroundStyle(.secondary)
                }

                PreviewTextColorsSection(
                    titleColor: $draft.cardTitleColor, textColor: $draft.cardTextColor,
                    explanation:
                                                        """
                                                        Unchanged keeps the app defaults. Lists \
                                                        and individual Cards and Notes can \
                                                        override each color independently. Colors \
                                                        affect previews only
                                                        """
                )
                AddItemTextColorSection(
                    selection: $draft.addItemTextColor,
                    defaultColor: BoardAppearance().resolvedAddItemTextColor(
                        list: nil, title: listSurface?.title ?? "")?.color ?? .primary)
                Section("List banner color")
                {
                    Picker("Banner background", selection: $draft.bannerBackground)
                    {
                        Text("Default").tag(Optional<ItemAccent>.none)
                        ForEach(ItemAccent.allCases, id: \.self)
                        {
                            color in
                            Text(color.rawValue.capitalized).tag(Optional(color))
                        }
                    }
                }

                Section("List background color")
                {
                    Picker("List background", selection: $draft.listBackground)
                    {
                        Text("Default").tag(Optional<KanbanListTint>.none)
                        ForEach(KanbanListTint.allCases.filter
                            {
                                $0 != .neutral
                            })
                        {
                            tint in
                            Text(tint.title).tag(Optional(tint))
                        }
                    }
                }

                Section("Card background color")
                {
                    Picker("Card background", selection: $draft.cardBackground)
                    {
                        Text("Default").tag(Optional<KanbanListTint>.none)
                        ForEach(KanbanListTint.allCases.filter
                            {
                                $0 != .neutral
                            })
                        {
                            tint in
                            Text(tint.title).tag(Optional(tint))
                        }
                    }

                    Text(
                        """
                        A soft tint for Card and Note rows on this Board. Pictures, Dividers, and \
                        individual item banner colors are retained
                        """
                    )
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }

                Section
                {
                    Toggle("Apply to all Lists", isOn: $applyToAll)
                    Text(
                        applyToAll
                        ?
                            """
                            Save replaces color overrides in active and archived Lists. Icons and \
                            content are retained
                            """
                        :
                            """
                            New Lists and Lists using Board defaults inherit these colors. \
                            Individually chosen List colors are retained
                            """
                    )
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(listSurface == nil ? "Board Appearance" : "List Appearance")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction)
                {
                    Button("Cancel")
                    {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction)
                {
                    Button("Save")
                    {
                        saveAppearance()
                    }
                    .disabled(isImportingPhoto)
                }
            }
        }
        .task(id: photoSelection)
        {
            guard let photoSelection else
            {
                return
            }

            isImportingPhoto = true

            defer
            {
                isImportingPhoto = false
            }

            do
            {
                guard let data = try await photoSelection.loadTransferable(type: Data.self) else
                {
                    throw CocoaError(.fileReadCorruptFile)
                }

                let prepared =                                          /* Prepared operation input */
                    try await Task.detached(priority: .userInitiated)
                {
                    try CollectionBackgroundPhotoStore.preparedPhoto(data)
                } .value

                try Task.checkCancellation()

                draftPhoto = prepared
                draft.collectionBackground = CollectionBackground(preset: .photo)
            }
            catch is CancellationError
            {
            }
            catch
            {
                backgroundError = "This photo could not be opened. Please choose another image"
            }
        }
        .alert(
            "Background",
            isPresented: Binding(get:
                {
                    backgroundError != nil
                }, set:
                {
                    if !$0
                    {
                        backgroundError = nil
                    }
                })
        )
        {
            Button("OK", role: .cancel)
            {
                backgroundError = nil
            }
        }
        message:
        {
            Text(backgroundError ?? "")
        }
        .databaseActivityOverlay()
    }


    ///
    /// @fcn        BoardAppearanceSheet.collectionBackgroundSection
    /// @brief      Present collection background section in BoardAppearanceSheet
    /// @details    Includes “Background”, “Default” and “Your photo” in the rendered content
    ///
    /// @return     (some View) collection background section view
    ///
    private var collectionBackgroundSection: some View          /* Collection background section */
    {
        Section("Background")
        {
            CollectionBackgroundSurface(
                background: draft.collectionBackground ?? defaultCollectionBackground, draftPhoto: draftPhoto
            )
            .frame(height: 136)
            .overlay(alignment: .bottomLeading)
            {
                Text((draft.collectionBackground ?? defaultCollectionBackground)?.preset.title ??
                    "Plenact default"
                )
                .font(.headline).foregroundStyle(.white).padding(16)
            }
            .clipShape(RoundedRectangle(cornerRadius: 14))
            Picker(
                "Background",
                selection: Binding(
                    get:
                    {
                        draft.collectionBackground?.preset
                    },
                    set:
                    {
                        preset in
                        guard preset != draft.collectionBackground?.preset else
                        {
                            return
                        }

                        if preset != .photo
                        {
                            draftPhoto = nil
                        }

                        draft.collectionBackground = preset.map
                        {
                            CollectionBackground(preset: $0)
                        }
                    }
                )
            )
            {
                Text("Default").tag(Optional<CollectionBackgroundPreset>.none)
                ForEach(CollectionBackgroundPreset.allCases.filter
                    {
                        // Brew is a List default only. Keep it out of saved appearance overrides.
                        $0 != .photo && $0 != .brew
                    })
                {
                    preset in
                    Text(preset.title).tag(Optional(preset))
                }

                if draft.collectionBackground?.preset == .photo
                {
                    Text("Your photo").tag(Optional(CollectionBackgroundPreset.photo))
                }
            }
            .accessibilityIdentifier("appearance.collectionBackground")
            .disabled(isImportingPhoto)
            PhotosPicker(selection: $photoSelection, matching: .images)
            {
                Label("Choose photo", systemImage: "photo")
            }
            .disabled(isImportingPhoto)
            if isImportingPhoto
            {
                ProgressView("Preparing photo…")
            }

            Text(
                """
                A personal background for this Board or List. Photos stay on this device. Week and \
                Day views keep their Plenact background
                """
            )
            .font(.footnote).foregroundStyle(.secondary)
        }
    }


    ///
    /// @fcn        BoardAppearanceSheet.saveAppearance
    /// @brief      Commit the edited board and list appearance settings
    /// @details    Uses the provided save callbacks and dismisses only through the editor's
    ///             accepted save flow, retaining failed edits for correction
    ///
    /// @return     (Void) no return value
    ///
    private func saveAppearance()
    {
        guard !isImportingPhoto else
        {
            return
        }

        var updated = draft             /* Edited value to publish */
        var importedName: String?       /* Imported name           */

        do
        {
            if allowsCollectionBackground, updated.collectionBackground?.preset == .photo, let draftPhoto
            {
                let name =                                              /* Display or lookup name */
                    try CollectionBackgroundPhotoStore.save(draftPhoto)

                importedName = name
                updated.collectionBackground?.photoFileName = name
            }

            if onSave(updated, applyToAll)
            {
                if listSurface != nil
                {
                    onSaveListSurface?(draftSurfaceOpacity, draftShowsHeaderIcon, draftHeaderIcon, draftIconColor)
                }

                onSavePresentation?(draftPresentation)
                dismiss()
            }
            else if let importedName
            {
                CollectionBackgroundPhotoStore.remove(importedName)
            }
        }
        catch
        {
            if let importedName
            {
                CollectionBackgroundPhotoStore.remove(importedName)
            }

            backgroundError =
                "The background could not be saved. Your current appearance has been kept"
        }
    }
}


///
/// Edits the inline Add-item text and button color
///
/// @section    Purpose
///     Keeps a view-scoped override separate from Card preview styling and allows reset to the
///     inherited color
///
struct AddItemTextColorSection: View
{
    @Binding var selection: ProfileColor?       /* Current selection state */
    var defaultColor:       Color = .primary    /* Default color           */

    ///
    /// @fcn        AddItemTextColorSection.body
    /// @brief      Build the add item text color section interface
    /// @details    Includes “Add Card field” and “Use default color” in the rendered content
    ///
    /// @return     (some View) add item text color section content
    ///
    var body: some View         /* Add Item Text Color layout */
    {
        Section("Add Card field")
        {
            PlenactColorPicker(title: "Text color", selection: Binding(
                get: { selection ?? ProfileColor(resolving: defaultColor) },
                set: { selection = $0 }
            ))
            .accessibilityIdentifier("appearance.addItemTextColor")
            Button("Use default color")
            {
                selection = nil
            }
            .disabled(selection == nil)
            Text(
                """
                Changes the Add Card or Add Note text and its + button in this view. Lists can \
                override their Board's color
                """
            )
            .font(.footnote).foregroundStyle(.secondary)
        }
    }
}


///
/// Edits optional title and body preview colors
///
/// @section    Purpose
///     Binds explicit palette choices while allowing nil to retain inherited presentation
///
struct PreviewTextColorsSection: View
{
    @Binding var titleColor: ListPreviewTextColor?      /* Title color              */
    @Binding var textColor:  ListPreviewTextColor?      /* Text color               */
    let explanation:         String                     /* Explanation display text */


    ///
    /// @fcn        PreviewTextColorsSection.picker(_:selection:)
    /// @brief      Build a preview text-color override picker
    /// @details    Binds the optional color choice so users can select an explicit color or retain
    ///             inherited styling
    ///
    /// @param[in]  title      Display title or proposed title text
    /// @param[in]  selection  Text selection or resolved navigation selection to retain
    ///
    /// @return     (some View) a preview text-color override picker
    ///
    private func picker(_ title: String, selection: Binding<ListPreviewTextColor?>) -> some View
    {
        Picker(title, selection: selection)
        {
            Text("Unchanged").tag(Optional<ListPreviewTextColor>.none)
            ForEach(ListPreviewTextColor.allCases)
            {
                color in
                Text(color.title).tag(Optional(color))
            }
        }
    }


    ///
    /// @fcn        PreviewTextColorsSection.body
    /// @brief      Build the preview text colors section interface
    /// @details    Includes “Preview text colors”, “Card or note title” and “Subtitle or note
    ///             preview” in the rendered content
    ///
    /// @return     (some View) preview text colors section content
    ///
    var body: some View         /* Preview Text Colors layout */
    {
        Section("Preview text colors")
        {
            picker("Title color", selection: $titleColor)
            picker("Supporting text color", selection: $textColor)
            VStack(alignment: .leading, spacing: 6)
            {
                Text("Card or note title").font(.headline).foregroundStyle(titleColor?.color ?? .primary)
                Text("Subtitle or note preview").font(.subheadline).foregroundStyle(textColor?.color ?? .secondary)
            } .padding(.vertical, 8)
            Text(explanation).font(.footnote).foregroundStyle(.secondary)
        }
    }
}


///
/// Edits List surface opacity in a local draft
///
/// @section    Purpose
///     Shares the same preview control across List appearance and Library settings without saving
///     until the surrounding editor accepts it
///
struct ListSurfaceOpacityPicker: View
{
    let title:            String                        /* User-facing title     */
    var tint:             KanbanListTint = .neutral     /* Resolved display tint */
    @Binding var opacity: Double                        /* Surface opacity       */

    ///
    /// @fcn        ListSurfaceOpacityPicker.body
    /// @brief      Build the list surface opacity picker interface
    /// @details    Includes “Background opacity”, “List background opacity” and “Transparent” in
    ///             the rendered content
    ///
    /// @return     (some View) list surface opacity picker content
    ///
    var body:             some View     /* List Surface Opacity Picker layout */
    {
        VStack(alignment: .leading, spacing: 12)
        {
            VStack(alignment: .leading, spacing: 8)
            {
                HStack
                {
                    Text("Background opacity")
                    Spacer()
                    Text(opacity, format: .percent.precision(.fractionLength(0)))
                    .monospacedDigit().foregroundStyle(.secondary)
                }

                Slider(value: $opacity, in: 0 ... 1, step: 0.05)
                .accessibilityLabel("List background opacity")
                .accessibilityValue(opacity.formatted(.percent.precision(.fractionLength(0))))
                .accessibilityIdentifier("appearance.listBackgroundOpacity")
                HStack
                {
                    Text("Transparent")
                    Spacer()
                    Text("Solid")
                } .font(.caption).foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 10)
            {
                Text(title).font(.headline)
                Label("Example item", systemImage: "square")
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 10))
            }
            .padding(12)
            .background(
                tint.color.opacity(opacity),
                in: RoundedRectangle(cornerRadius: 14)
            )
            .padding(8)
            .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
            .accessibilityLabel("List background preview")
        }
    }
}


///
/// Edits List icon tint independently of its banner
///
/// @section    Purpose
///     Preserves the special shortcut Lists' read-only controls while binding editable custom List
///     color choices
///
struct ListIconColorPicker: View
{
    @Binding var selection: ProfileColor?                                               /* Current selection state      */
    var fixedColor:         ProfileColor?            = nil                              /* Fixed color                  */
    private let presets:    [(String, ProfileColor)] = [                                /* Available appearance presets */
        ("Teal", .teal), ("Blue", .blue), ("Green", .green), ("Orange", .orange),
        ("Coral", .coral), ("Graphite", .graphite), ("White", .white),
        ("Charcoal", .charcoal), ("Yellow", .lemon), ("Sky", .sky)
    ]

    ///
    /// @fcn        ListIconColorPicker.body
    /// @brief      Build the list icon color picker interface
    /// @details    Includes “Fixed”, “Icon color, fixed for this List” and “Use default icon color”
    ///             in the rendered content
    ///
    /// @return     (some View) list icon color picker content
    ///
    var body: some View         /* List Icon Color Picker layout */
    {
        if let fixedColor
        {
            LabeledContent("Icon color")
            {
                HStack
                {
                    Circle().fill(fixedColor.color).frame(width: 18, height: 18)
                    Text("Fixed").foregroundStyle(.secondary)
                }
            }
            .accessibilityLabel("Icon color, fixed for this List")
        }
        else
        {
            PlenactColorPicker(title: "Icon color", selection: Binding(
                get: { selection ?? .teal },
                set: { selection = $0 }
            ), presets: presets.map { ProfileColorPreset(name: $0.0, color: $0.1) }, showsDefault: selection == nil)
            .accessibilityIdentifier("appearance.listIconColor")
            if selection != nil {
                Button("Use default icon color") { selection = nil }
            }
        }
    }
}


///
/// Emoji icon picker
///
/// @section    Purpose
///     Choose a single emoji for a card icon without changing the card until Appearance is saved
///
struct EmojiIconPicker: View
{
    let onChoose: (String) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var custom = ""
    @State private var message: String?
    private let choices = [
        "☀️", "🌅", "☕️", "🍳", "💼", "💻", "📚", "✍️", "🎨", "🎵", "🏃", "🏋️", "🚶", "🧘",
        "⛪️", "🙏", "🌱", "🌸", "🏠", "🛒", "🍽️", "💧", "🚗", "✈️", "🐶", "🐱", "❤️", "😊",
        "✨", "🎯", "💡", "🎉", "✅", "🌙", "😴", "💪", "🌈", "🧹", "🧺", "📞", "🗓️", "🫶"
    ]

    ///
    /// @fcn        EmojiIconPicker.choose(_:)
    /// @brief      Accept one emoji and close only after its icon has been prepared successfully
    /// @details    Requires a value from `ItemEmojiReaction.validatedEmoji(input)` before
    ///             continuing
    ///
    /// @param[in]  input  Emoji selected from the grid or entered with the keyboard
    ///
    /// @return     (Void) No return value
    ///
    private func choose(_ input: String)
    {
        guard let emoji = ItemEmojiReaction.validatedEmoji(input) else { return }
        do
        {
            try onChoose(emoji)
            dismiss()
        }
        catch { message = "Could not prepare this emoji icon. Please try again" }
    }


    ///
    /// @fcn        EmojiIconPicker.body
    /// @brief      Build the emoji icon picker interface
    /// @details    Includes “Choose an emoji”, “Type or paste one emoji” and “Use emoji” in the
    ///             rendered content
    ///
    /// @return     (some View) emoji icon picker content
    ///
    var body: some View
    {
        NavigationStack
        {
            Form
            {
                Section("Choose an emoji")
                {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 48))], spacing: 12)
                    {
                        ForEach(choices, id: \.self)
                        { emoji in
                            Button { choose(emoji) } label: {
                                Text(emoji).font(.largeTitle).frame(width: 48, height: 48)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Use \(emoji) as the icon")
                        }
                    }
                }
                Section
                {
                    TextField("Type or paste one emoji", text: $custom)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .accessibilityIdentifier("appearance.emoji.input")
                    Button("Use emoji") { choose(custom) }
                        .disabled(ItemEmojiReaction.validatedEmoji(custom) == nil)
                }
                header: { Text("Another emoji") }
                footer: { Text("Use your keyboard’s emoji button to choose any emoji you like") }
                if let message { Text(message).foregroundStyle(.red) }
            }
            .navigationTitle("Emoji icon")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction)
                { Button("Cancel") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}


///
/// Item icon picker
///
/// @section    Purpose
///     Share standard, custom-image, and emoji icon choices between Appearance and New Card
///
struct ItemIconPicker: View
{
    @Binding var selection: ItemAppearance
    let title: String
    @State private var importedIcons: [CustomItemIcon] = []
    @State private var customPhoto: PhotosPickerItem?
    @State private var showsCustomPhotos = false
    @State private var showsCustomFiles = false
    @State private var showsEmojiIcons = false
    @State private var customIconError: String?


    ///
    /// @fcn        ItemIconPicker.init(selection:title:)
    /// @brief      Bind only the icon choices to the owner's existing appearance draft
    /// @details    Sets `title` during construction
    ///
    /// @param[in]  selection  Appearance retaining icon and unrelated visual preferences
    /// @param[in]  title      Section heading for the containing form
    ///
    /// @return     (ItemIconPicker) Initialized instance
    ///
    init(selection: Binding<ItemAppearance>, title: String = "Leading icon")
    {
        _selection = selection
        self.title = title
    }


    ///
    /// @fcn        ItemIconPicker.addCustomIcon(_:title:)
    /// @brief      Save an imported icon and select it in the appearance draft
    /// @details    Uses `CustomItemIconLibrary.importImage` and `CustomItemIconLibrary.imported`
    ///
    /// @param[in]  data   Imported image bytes
    /// @param[in]  title  Library display name
    ///
    /// @return     (Void) updates the reusable library and draft
    ///
    /// @throws     Image import or persistence failure
    ///
    private func addCustomIcon(_ data: Data, title: String) throws
    {
        let icon = try CustomItemIconLibrary.importImage(data, title: title)
        importedIcons = try CustomItemIconLibrary.imported()
        selection.customIcon = icon
        selection.icon = nil
    }


    ///
    /// @fcn        ItemIconPicker.customIconLabel(_:)
    /// @brief      Present custom icon label in ItemIconPicker
    /// @details    Composes `Label`, `Text` and `UIImage` for ItemIconPicker
    ///
    /// @param[in]  icon  Icon (CustomItemIcon)
    ///
    /// @return     (some View) custom icon label view
    ///
    private func customIconLabel(_ icon: CustomItemIcon) -> some View
    {
        Label {
            Text(icon.title)
        } icon: {
            if let image = UIImage(data: icon.imageData)
            {
                Image(uiImage: image).renderingMode(.original)
            }
        }
    }


    ///
    /// @fcn        ItemIconPicker.body
    /// @brief      Build the item icon picker interface
    /// @details    Includes “None”, “Emoji…” and “Add an icon from Photos or Files to reuse it
    ///             here.” in the rendered content
    ///
    /// @return     (some View) item icon picker content
    ///
    var body: some View
    {
        Section(title)
        {
            Menu
            {
                Button("None")
                {
                    selection.icon = nil
                    selection.customIcon = nil
                }
                ForEach(PersonalCollectionIcon.allCases, id: \.self)
                {
                    icon in
                    Button
                    {
                        selection.icon = icon
                        selection.customIcon = nil
                    }
                    label:
                    {
                        Label(icon.title, systemImage: icon.rawValue)
                    }
                }
                Button("Emoji…", systemImage: "face.smiling") { showsEmojiIcons = true }
                Menu("Custom icons")
                {
                    Menu("My icons", systemImage: "photo.stack")
                    {
                        if importedIcons.isEmpty
                        {
                            Text("Add an icon from Photos or Files to reuse it here.")
                        }
                        else
                        {
                            Picker("My icons", selection: Binding(
                                get: { selection.customIcon?.id },
                                set: { id in
                                    guard let icon = importedIcons.first(where: { $0.id == id }) else { return }
                                    selection.customIcon = icon
                                    selection.icon = nil
                                }))
                            {
                                ForEach(importedIcons.reversed()) { icon in
                                    customIconLabel(icon).tag(Optional(icon.id))
                                }
                            }
                            .pickerStyle(.inline)
                        }
                    }
                    .accessibilityIdentifier("appearance.icon.myIcons")
                    Divider()
                    ForEach(CustomItemIconLibrary.bundled) { icon in
                        Button {
                            selection.customIcon = icon
                            selection.icon = nil
                        } label: { customIconLabel(icon) }
                    }
                    Divider()
                    Button("Add from Photos…") { showsCustomPhotos = true }
                    Button("Add from Files…") { showsCustomFiles = true }
                }
            }
            label:
            {
                HStack
                {
                    Text("Icon").foregroundStyle(.primary)
                    Spacer()
                    ItemAppearanceMark(appearance: selection)
                    Text(selection.customIcon?.title ?? selection.icon?.title ?? "None")
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.up.chevron.down").font(.caption)
                }
            }
            .accessibilityIdentifier("appearance.icon")
            .onAppear {
                do { importedIcons = try CustomItemIconLibrary.imported() }
                catch { customIconError = error.localizedDescription }
            }
            .photosPicker(isPresented: $showsCustomPhotos, selection: $customPhoto, matching: .images)
            .task(id: customPhoto)
            {
                guard let photo = customPhoto else { return }
                do
                {
                    guard let data = try await photo.loadTransferable(type: Data.self)
                    else { throw CocoaError(.fileReadCorruptFile) }
                    try addCustomIcon(data, title: "Custom icon")
                }
                catch { customIconError = error.localizedDescription }
                customPhoto = nil
            }
            .fileImporter(isPresented: $showsCustomFiles, allowedContentTypes: [.image])
            {
                result in
                do
                {
                    let url = try result.get()
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    try addCustomIcon(Data(contentsOf: url), title: url.deletingPathExtension().lastPathComponent)
                }
                catch { customIconError = error.localizedDescription }
            }
            .alert("Could not load or save icon", isPresented: Binding(
                get: { customIconError != nil }, set: { if !$0 { customIconError = nil } }))
            {
                Button("OK") { customIconError = nil }
            }
            message: { Text(customIconError ?? "") }
        }
        .sheet(isPresented: $showsEmojiIcons)
        {
            EmojiIconPicker
            { emoji in
                try addCustomIcon(CustomItemIconLibrary.renderEmoji(emoji), title: emoji)
            }
        }
    }
}

///
/// Item banner settings
///
/// @section    Purpose
///     Keep title banner choices together for display and editing
///
private struct ItemBannerSettings: View
{
    let title: String
    @Binding var draft: ItemAppearance

    ///
    /// @fcn        ItemBannerSettings.body
    /// @brief      Build the item banner settings interface
    /// @details    Includes “Title banner”, “Color” and “None” in the rendered content
    ///
    /// @return     (some View) item banner settings content
    ///
    var body: some View
    {
        Section("Title banner")
        {
            Picker("Color", selection: $draft.background)
            {
                Text("None").tag(Optional<ItemAccent>.none)
                ForEach(ItemAccent.allCases, id: \.self) { color in
                    Text(color.rawValue.capitalized).tag(Optional(color))
                }
            }
            .accessibilityIdentifier("appearance.background")
            if draft.background != nil
            {
                Picker("Style", selection: Binding(
                    get: { draft.bannerStyle ?? .accentRail },
                    set: { draft.bannerStyle = $0 == .accentRail ? nil : $0 }))
                {
                    ForEach(ItemBannerStyle.allCases, id: \.self) { style in
                        Text(style.title).tag(style)
                    }
                }
                .accessibilityIdentifier("appearance.bannerStyle")
                Text(title.isEmpty ? "Title preview" : title)
                    .font(.headline).foregroundStyle(draft.bannerTitleColor ?? .primary)
                    .lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                    .itemTitleBanner(draft)
                    .accessibilityLabel("Title banner preview")
            }
            else
            {
                Text("Choose a color to preview four styles")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
