// -------------------------------------------------------------------------------------------------
// @file       InspirationEditor.swift
// @brief      Editing and importing personal inspirations
// @details    Combines writing, attachment selection and presentation preferences in the editor
//
// -------------------------------------------------------------------------------------------------

import SwiftUI
import PhotosUI
import UserNotifications
import UniformTypeIdentifiers

///
/// Inspiration import
///
/// @section    Purpose
///     Represent incoming material for an inspiration draft
///
private struct InspirationImport: Transferable {
    let name: String

    ///
    /// @fcn        InspirationImport.transferRepresentation
    /// @brief      Resolve transfer representation for InspirationImport
    /// @details    Uses `InspirationFiles.copy`
    ///
    /// @return     (some TransferRepresentation) transfer representation
    ///
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { file in
            Self(name: try InspirationFiles.copy(file.file))
        }
        FileRepresentation(importedContentType: .movie) { file in
            Self(name: try InspirationFiles.copy(file.file))
        }
    }
}

///
/// Inspiration editor
///
/// @section    Purpose
///     Edit the writing, source and media of an inspiration
///
struct InspirationEditor: View {
    let value: Inspiration
    let store: InspirationStore
    let onSave: (UUID) -> Void
    @State private var draft: Inspiration
    @State private var deleting = false
    @State private var photo: PhotosPickerItem?
    @State private var files = false
    @State private var importing = false
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss

    ///
    /// @fcn        InspirationEditor.init(value:store:onSave:)
    /// @brief      Initialize InspirationEditor
    /// @details    Sets `value`, `store` and `onSave` during construction
    ///
    /// @param[in]  value   Input value
    /// @param[in]  store   Store (InspirationStore)
    /// @param[in]  onSave  Callback for on save
    ///
    /// @return     (InspirationEditor) Initialized instance
    ///
    init(value: Inspiration, store: InspirationStore, onSave: @escaping (UUID) -> Void) {
        self.value = value
        self.store = store
        self.onSave = onSave
        _draft = State(initialValue: value)
        _existing = State(initialValue: store.library.item(value.id) != nil)
    }


    @State private var existing: Bool

    ///
    /// @fcn        InspirationEditor.body
    /// @brief      Build the inspiration editor interface
    /// @details    Includes “What would you like to keep?”, “Title” and “Words, a verse or a
    ///             memory” in the rendered content
    ///
    /// @return     (some View) inspiration editor content
    ///
    var body: some View {
        NavigationStack {
            Form {
                Section("What would you like to keep?") {
                    TextField("Title", text: $draft.title)
                    TextField("Words, a verse or a memory", text: $draft.words, axis: .vertical).lineLimit(3...12)
                    TextField("Why would you like to remember this?", text: $draft.reason, axis: .vertical).lineLimit(2...8)
                }
                Section("Your collection") {
                    HStack {
                        TextField("Category (optional)", text: $draft.category)
                        Menu("Choose category", systemImage: "tag") {
                            let names = Set(store.library.items.map(\.category) + ["Faith", "Self-love", "Memories", "Ideas"])
                            ForEach(names.sorted().filter { !$0.isEmpty }, id: \.self) { name in
                                Button(name) { draft.category = name }
                            }
                        }.labelStyle(.iconOnly)
                    }
                    Toggle("Favorite", isOn: $draft.favorite)
                }
                Section {
                    TextField("https://…", text: $draft.link).keyboardType(.URL)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    if !draft.link.isEmpty && CardAttachmentStore.webURL(from: draft.link) == nil {
                        Text("Enter a complete web address starting with https:// or http://").font(.caption)
                    }
                    if importing { ProgressView("Making a local copy") }
                    else {
                        if let name = draft.media {
                            HStack {
                                Label(name == value.media ? "Saved media" : "Media ready", systemImage: "paperclip")
                                Spacer()
                                Button("Remove", role: .destructive) { replace(nil) }
                            }
                        }
                        PhotosPicker(selection: $photo, matching: .any(of: [.images, .videos])) {
                            Label("Choose photo or video", systemImage: "photo")
                        }
                        Button("Choose from Files", systemImage: "folder") { files = true }
                    }
                } header: { Text("Link and media") } footer: {
                    Text("Keep one photo, video or audio file with this inspiration. Choosing another replaces the copy when you save.")
                }
                if existing {
                    Button("Delete inspiration", role: .destructive) { deleting = true }.disabled(importing)
                }
            }
            .navigationTitle(existing ? "Edit inspiration" : "Add inspiration").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { replace(nil); dismiss() }.disabled(importing)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { commit(delete: false) }.disabled(importing || !draft.valid)
                }
            }
            .interactiveDismissDisabled(importing || draft != value)
            .confirmationDialog("Delete this inspiration, its media copy and all its reflections?",
                isPresented: $deleting, titleVisibility: .visible) {
                Button("Delete inspiration", role: .destructive) { commit(delete: true) }
            }
            .fileImporter(isPresented: $files, allowedContentTypes: [.image, .movie, .audio]) { result in
                do {
                    let source = try result.get()
                    importing = true
                    Task {
                        defer { importing = false }
                        do {
                            let name = try await Task.detached(priority: .utility) {
                                let access = source.startAccessingSecurityScopedResource()
                                defer { if access { source.stopAccessingSecurityScopedResource() } }
                                return try InspirationFiles.copy(source)
                            }.value
                            replace(name)
                        } catch { self.error = error.localizedDescription }
                    }
                } catch { self.error = error.localizedDescription }
            }
            .onChange(of: photo) { _, selection in
                guard let selection else { return }
                importing = true
                Task {
                    defer { photo = nil; importing = false }
                    do {
                        guard let media = try await selection.loadTransferable(type: InspirationImport.self)
                        else { throw CocoaError(.fileReadCorruptFile) }
                        replace(media.name)
                    } catch { self.error = error.localizedDescription }
                }
            }
            .alert("Your inspiration", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") { error = nil }
            } message: { Text(error ?? "") }
        }
    }

    ///
    /// @fcn        InspirationEditor.replace(_:)
    /// @brief      Replace draft media and discard any unsaved prior selection
    /// @details    Uses `value.media` and `InspirationFiles.discard`
    ///
    /// @param[in]  name  Name to use
    ///
    /// @return     (Void) No return value
    ///
    private func replace(_ name: String?) {
        if draft.media != value.media { InspirationFiles.discard(draft.media) }
        draft.media = name
    }


    ///
    /// @fcn        InspirationEditor.commit(delete:)
    /// @brief      Apply the edited inspiration
    /// @details    Requires `store.library.item(value.id) == (existing ? value : nil)` before
    ///             continuing
    ///
    /// @param[in]  delete  Delete (Bool)
    ///
    /// @return     (Void) No return value
    ///
    private func commit(delete: Bool) {
        do {
            guard store.library.item(value.id) == (existing ? value : nil) else { throw InspirationStore.Failure.conflict }
            draft.title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
            draft.category = draft.category.trimmingCharacters(in: .whitespacesAndNewlines)
            draft.link = draft.link.trimmingCharacters(in: .whitespacesAndNewlines)
            try store.change { library in
                if delete { library.remove(value.id) } else { library.put(draft) }
            }
            if delete { replace(nil) }
            onSave(value.id)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}

///
/// Inspiration writing
///
/// @section    Purpose
///     Provide space for the words the user wants to revisit
///
struct InspirationWriting: View {
    let moment: InspirationLibrary.Moment
    let store: InspirationStore
    @Environment(\.dismiss) private var dismiss
    @State private var text: String
    @State private var message: String?

    ///
    /// @fcn        InspirationWriting.init(moment:store:)
    /// @brief      Initialize InspirationWriting
    /// @details    Sets `moment` and `store` during construction
    ///
    /// @param[in]  moment  Moment (InspirationLibrary.Moment)
    /// @param[in]  store   Store (InspirationStore)
    ///
    /// @return     (InspirationWriting) Initialized instance
    ///
    init(moment: InspirationLibrary.Moment, store: InspirationStore) {
        self.moment = moment
        self.store = store
        _text = State(initialValue: moment.reflection)
    }


    ///
    /// @fcn        InspirationWriting.body
    /// @brief      Build the inspiration writing interface
    /// @details    Includes “What stayed with you?”, “Write a reflection” and “A reflection” in the
    ///             rendered content
    ///
    /// @return     (some View) inspiration writing content
    ///
    var body: some View {
        NavigationStack {
            Form {
                Section(moment.day) {
                    Text(moment.title).font(.headline)
                    if !moment.words.isEmpty { Text(moment.words).font(.system(.body, design: .serif)) }
                }
                Section("What stayed with you?") {
                    TextField("Write a reflection", text: $text, axis: .vertical).lineLimit(5...14)
                }
                if let message { Text(message).foregroundStyle(.red) }
            }
            .navigationTitle("A reflection").navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(text != moment.reflection)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        do {
                            guard let index = store.library.moments.firstIndex(of: moment) else { throw InspirationStore.Failure.conflict }
                            try store.change { $0.moments[index].reflection = text.trimmingCharacters(in: .whitespacesAndNewlines) }
                            dismiss()
                        } catch { message = error.localizedDescription }
                    }
                }
            }
        }
    }
}

///
/// Inspiration settings
///
/// @section    Purpose
///     Configure when and where inspirations appear
///
struct InspirationSettings: View {
    let store: InspirationStore
    @State private var draft: InspirationRhythm
    @State private var message: String?
    @State private var saving = false
    @Environment(\.dismiss) private var dismiss

    ///
    /// @fcn        InspirationSettings.init(store:)
    /// @brief      Initialize InspirationSettings
    /// @details    Sets `store` during construction
    ///
    /// @param[in]  store  Store (InspirationStore)
    ///
    /// @return     (InspirationSettings) Initialized instance
    ///
    init(store: InspirationStore) {
        self.store = store
        _draft = State(initialValue: store.library.rhythm)
    }


    ///
    /// @fcn        InspirationSettings.body
    /// @brief      Build the inspiration settings interface
    /// @details    Includes “How often”, “Day” and “Show in” in the rendered content
    ///
    /// @return     (some View) inspiration settings content
    ///
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("How often", selection: $draft.frequency) {
                        ForEach(InspirationRhythm.Frequency.allCases, id: \.self) { Text($0.rawValue) }
                    }
                    if draft.frequency == .weekly {
                        Picker("Day", selection: $draft.weekday) {
                            ForEach(1...7, id: \.self) { Text(Calendar.current.weekdaySymbols[$0 - 1]) }
                        }
                    }
                    if draft.frequency != .off {
                        Picker("Show in", selection: $draft.place) {
                            ForEach(InspirationRhythm.Place.allCases, id: \.self) { Text($0.rawValue) }
                        }
                        Toggle("Favorites only", isOn: $draft.favoritesOnly)
                        if draft.favoritesOnly && !store.library.items.contains(where: \.favorite) {
                            Text("Heart an inspiration to start seeing favorites.").font(.footnote)
                        }
                    }
                } footer: {
                    Text("Rotate through saved inspirations on the days you choose. Anything you carry into today takes priority in Today and Post.")
                }
                if draft.frequency != .off {
                    Section {
                        Toggle("Send a gentle reminder", isOn: $draft.notify)
                        if draft.notify {
                            DatePicker("Reminder time", selection: Binding(get: {
                                Calendar.current.date(bySettingHour: draft.minutes / 60, minute: draft.minutes % 60,
                                                      second: 0, of: .now) ?? .now
                            }, set: { date in
                                draft.minutes = Calendar.current.component(.hour, from: date) * 60 + Calendar.current.component(.minute, from: date)
                            }), displayedComponents: .hourAndMinute)
                        }
                    } footer: { Text("Notifications keep your words and media private.") }
                }
                if let message { Text(message).foregroundStyle(.red) }
            }
            .navigationTitle("Rediscovery").navigationBarTitleDisplayMode(.inline)
            .disabled(saving)
            .interactiveDismissDisabled(saving || draft != store.library.rhythm)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saving = true
                        Task {
                            defer { saving = false }
                            do {
                                if draft.frequency == .off { draft.notify = false }
                                if draft.notify {
                                    guard try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])
                                    else { message = "Allow notifications in Settings or turn off the reminder to save."; return }
                                }
                                let unchanged = draft == store.library.rhythm
                                try store.change { $0.rhythm = draft }
                                if unchanged { store.reconcile() }
                                dismiss()
                            } catch { message = error.localizedDescription }
                        }
                    }.disabled(saving)
                }
            }
        }
    }
}
