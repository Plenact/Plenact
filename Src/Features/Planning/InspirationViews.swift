// -------------------------------------------------------------------------------------------------
// @file       InspirationViews.swift
// @brief      Inspiration prompts and history
// @details    Presents entries in Today and provides routes to review and edit previous selections
//
// -------------------------------------------------------------------------------------------------

import SwiftUI
import QuickLook
import ImageIO
import UniformTypeIdentifiers

///
/// Today inspiration
///
/// @section    Purpose
///     Present an inspiration for the current day
///
struct TodayInspiration: View {
    @Environment(\.planningCalendarAccess) private var access
    @State private var showing = false

    ///
    /// @fcn        TodayInspiration.body
    /// @brief      Build the today inspiration interface
    /// @details    Composes `InspirationInvitation` and `InspirationHome` for TodayInspiration
    ///
    /// @return     (some View) today inspiration content
    ///
    var body: some View {
        let calendar = access?.document.calendar ?? .current
        InspirationInvitation(place: .today, date: .now, calendar: calendar) { showing = true }
            .sheet(isPresented: $showing) { InspirationHome(entry: .pre, date: .now, calendar: calendar) }
    }
}

///
/// Inspiration invitation
///
/// @section    Purpose
///     Invite the user to revisit an entry without creating a task
///
struct InspirationInvitation: View {
    let place: InspirationRhythm.Place
    let date: Date
    let calendar: Calendar
    let open: () -> Void
    var store = InspirationStore.shared

    ///
    /// @fcn        InspirationInvitation.body
    /// @brief      Build the inspiration invitation interface
    /// @details    Includes “A little inspiration” in the rendered content
    ///
    /// @return     (some View) inspiration invitation content
    ///
    var body: some View {
        Group {
            if let value = store.library.display(in: place, at: date, calendar: calendar) {
                Button(action: open) {
                    VStack(alignment: .leading, spacing: 7) {
                        Label("A little inspiration", systemImage: "sparkles").font(.subheadline.bold())
                        Text(value.words.isEmpty ? value.title : value.words)
                            .font(.system(.headline, design: .serif)).lineLimit(3).foregroundStyle(.primary)
                        if !value.words.isEmpty { Text(value.title).font(.caption).foregroundStyle(.secondary) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(15)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                }.buttonStyle(.plain).listRowBackground(Color.clear)
            }
        }
    }
}

///
/// Inspiration sheet
///
/// @section    Purpose
///     Present the inspiration collection from a daily planning surface
///
private enum InspirationSheet: Identifiable {
    case editor(Inspiration), reflection(InspirationLibrary.Moment), rhythm

    ///
    /// @fcn        InspirationSheet.id
    /// @brief      Identify InspirationSheet values
    /// @details    Maps each case to its id, including `editor`, `reflection` and `rhythm`
    ///
    /// @return     (String) id
    ///
    var id: String {
        switch self {
        case .editor(let item): "edit" + item.id.uuidString
        case .reflection(let moment): "reflect" + moment.id.uuidString
        case .rhythm: "rhythm"
        }
    }
}

///
/// Inspiration route
///
/// @section    Purpose
///     Identify the destination within the inspiration flow
///
private enum InspirationRoute: Hashable {
    case browse, item(UUID)
}

///
/// Inspiration home
///
/// @section    Purpose
///     Coordinate browsing, editing and reviewing personal inspirations
///
struct InspirationHome: View {
    let entry: InspirationEntry
    let date: Date
    let calendar: Calendar
    var fromReminder = false
    var store = InspirationStore.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selected: UUID?
    @State private var sheet: InspirationSheet?
    @State private var message: String?
    @State private var path: [InspirationRoute] = []
    @State private var search = ""
    @State private var favorites = false
    @State private var category: String?
    @State private var preview: URL?

    ///
    /// @fcn        InspirationHome.day
    /// @brief      Resolve day for InspirationHome
    /// @details    Returns `PlanningDate.key(date, calendar: calendar)`
    ///
    /// @return     (String) day
    ///
    private var day: String { PlanningDate.key(date, calendar: calendar) }

    ///
    /// @fcn        InspirationHome.library
    /// @brief      Resolve library for InspirationHome
    /// @details    Returns `store.library`
    ///
    /// @return     (InspirationLibrary) library
    ///
    private var library: InspirationLibrary { store.library }

    ///
    /// @fcn        InspirationHome.carried
    /// @brief      Resolve carried for InspirationHome
    /// @details    Returns `library.carried(on: day)`
    ///
    /// @return     (Inspiration?) carried when available
    ///
    private var carried: Inspiration? { library.carried(on: day) }

    ///
    /// @fcn        InspirationHome.featured
    /// @brief      Resolve featured for InspirationHome
    /// @details    Uses `library.item` and `library.invitation`
    ///
    /// @return     (Inspiration?) featured when available
    ///
    private var featured: Inspiration? {
        if let item = library.item(selected) { return item }
        if fromReminder, let invitation = library.invitation(at: date, calendar: calendar) { return invitation }
        return carried ?? library.invitation(at: date, calendar: calendar) ?? library.items.first
    }

    ///
    /// @fcn        InspirationHome.save(_:)
    /// @brief      Save the inspiration from the editor
    /// @details    Uses `store.change`
    ///
    /// @param[in]  update  Edit the inspiration library before saving
    ///
    /// @return     (Void) No return value
    ///
    private func save(_ update: (inout InspirationLibrary) -> Void) {
        do { try store.change(update) } catch { message = error.localizedDescription }
    }


    ///
    /// @fcn        InspirationHome.revisit(_:)
    /// @brief      Handle revisit for InspirationHome
    /// @details    Sets `updated` and `updated.revisited` before returning
    ///
    /// @param[in]  item  Item (Inspiration)
    ///
    /// @return     (Void) No return value
    ///
    private func revisit(_ item: Inspiration) {
        var updated = item
        updated.revisited = .now
        save { $0.put(updated) }
    }


    ///
    /// @fcn        InspirationHome.show(_:)
    /// @brief      Present the selected inspiration
    /// @details    Uses `revisit(item) path.append(.item(item.id))`
    ///
    /// @param[in]  item  Item (Inspiration)
    ///
    /// @return     (Void) No return value
    ///
    private func show(_ item: Inspiration) {
        revisit(item)
        path.append(.item(item.id))
    }


    ///
    /// @fcn        InspirationHome.another
    /// @brief      Handle another for InspirationHome
    /// @details    Uses `library.items.firstIndex`
    ///
    /// @return     (Void) No return value
    ///
    private func another() {
        guard let current = featured, let index = library.items.firstIndex(where: { $0.id == current.id }) else { return }
        let next = library.items[(index + 1) % library.items.count]
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.24)) { selected = next.id }
        revisit(next)
    }


    ///
    /// @fcn        InspirationHome.carry(_:)
    /// @brief      Handle carry for InspirationHome
    /// @details    Sets `selected` before returning
    ///
    /// @param[in]  item  Item (Inspiration)
    ///
    /// @return     (Void) No return value
    ///
    private func carry(_ item: Inspiration) {
        save { $0.carry(item.id, on: day) }
        selected = item.id
    }


    ///
    /// @fcn        InspirationHome.body
    /// @brief      Build the inspiration home interface
    /// @details    Includes “Try again”, “Done” and “Add inspiration” in the rendered content
    ///
    /// @return     (some View) inspiration home content
    ///
    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 17) {
                    welcome
                    if let error = store.loadError {
                        Text(error)
                        Button("Try again") { store.load() }
                    } else if store.loaded {
                        if library.items.isEmpty { empty }
                        else if entry == .pre { morning }
                        else { evening }
                        if !library.items.isEmpty { rhythm }
                    }
                }.padding()
            }
            .background(PlanningFormPalette.canvas(for: scheme).ignoresSafeArea())
            .navigationTitle(entry.rawValue).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button("Add inspiration", systemImage: "plus") { sheet = .editor(Inspiration()) }
                        .disabled(!store.loaded)
                }
            }
            .navigationDestination(for: InspirationRoute.self) { route in
                switch route {
                case .browse:
                    ScrollView { LazyVStack(alignment: .leading, spacing: 14) { collection }.padding() }
                        .background(PlanningFormPalette.canvas(for: scheme))
                        .navigationTitle("Your collection")
                case .item(let id):
                    if let value = library.item(id) { detail(value) }
                }
            }
        }
        .tint(PlanningFormPalette.accent(for: scheme))
        .onAppear { store.load() }
        .sheet(item: $sheet) { destination in
            switch destination {
            case .editor(let value):
                InspirationEditor(value: value, store: store) { id in
                    selected = id
                    search = ""
                    category = nil
                    favorites = false
                    if library.item(id) == nil { path.removeAll() }
                }
            case .reflection(let moment): InspirationWriting(moment: moment, store: store)
            case .rhythm: InspirationSettings(store: store)
            }
        }
        .quickLookPreview($preview)
        .alert("Your inspirations", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK") { message = nil }
        } message: { Text(message ?? "") }
    }

    ///
    /// @fcn        InspirationHome.welcome
    /// @brief      Present welcome in InspirationHome
    /// @details    Composes `VStack` and `Text` for InspirationHome
    ///
    /// @return     (some View) welcome view
    ///
    private var welcome: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(entry == .pre ? "Carry something good with you." : "Some things are worth returning to.")
                .font(.system(.title2, design: .serif).weight(.semibold))
            Text(entry == .pre ? "What would you like to carry into today?" : "What has stayed with you lately?")
                .font(.subheadline).foregroundStyle(.secondary)
        }
    }

    ///
    /// @fcn        InspirationHome.add
    /// @brief      Present add in InspirationHome
    /// @details    Includes “Add inspiration” in the rendered content
    ///
    /// @return     (some View) add view
    ///
    private var add: some View {
        Button { sheet = .editor(Inspiration()) } label: {
            Label("Add inspiration", systemImage: "plus").frame(maxWidth: .infinity).padding(.vertical, 6)
        }.buttonStyle(.borderedProminent)
    }

    ///
    /// @fcn        InspirationHome.empty
    /// @brief      Present empty in InspirationHome
    /// @details    Composes `VStack`, `InspirationLandscape` and `RoundedRectangle` for
    ///             InspirationHome
    ///
    /// @return     (some View) empty view
    ///
    private var empty: some View {
        VStack(alignment: .leading, spacing: 16) {
            InspirationLandscape().frame(height: 154).clipShape(RoundedRectangle(cornerRadius: 20))
            Text(entry == .pre ? "Start with a verse, a photo or a few words you’d like to hear again." :
                "Save something from today. It will be waiting for you in Pre tomorrow.")
            add
            Text("Saved locally in Plenact on this device. Removing only your profile keeps this collection. Erasing local data removes it.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    ///
    /// @fcn        InspirationHome.morning
    /// @brief      Present morning in InspirationHome
    /// @details    Composes `NavigationLink` and `Label` for InspirationHome
    ///
    /// @return     (some View) morning view
    ///
    @ViewBuilder private var morning: some View {
        if let value = featured {
            hero(value, browse: true)
            carryButton(value)
            add
            NavigationLink(value: InspirationRoute.browse) { Label("Browse your collection (\(library.items.count))", systemImage: "books.vertical") }
            .padding(.vertical, 6)
        }
    }

    ///
    /// @fcn        InspirationHome.evening
    /// @brief      Present evening in InspirationHome
    /// @details    Includes “You carried this with you today” and “A little inspiration” in the
    ///             rendered content
    ///
    /// @return     (some View) evening view
    ///
    @ViewBuilder private var evening: some View {
        if let choice = carried {
            Text("You carried this with you today").font(.headline)
            hero(choice, browse: false)
            if let moment = library.moments.last(where: { $0.day == day }) { reflect(moment) }
        } else if let suggestion = library.display(in: .post, at: date, calendar: calendar) {
            Text("A little inspiration").font(.headline)
            hero(suggestion, browse: false)
        }
        collection
    }

    ///
    /// @fcn        InspirationHome.filtered
    /// @brief      Resolve filtered for InspirationHome
    /// @details    Uses `library.items.filter`
    ///
    /// @return     ([Inspiration]) filtered
    ///
    private var filtered: [Inspiration] {
        library.items.filter { item in
            (!favorites || item.favorite) && (category == nil || category == item.category) &&
            (search.isEmpty || [item.title, item.words, item.reason, item.category, item.link]
                .contains { $0.localizedStandardContains(search) })
        }
    }

    ///
    /// @fcn        InspirationHome.collection
    /// @brief      Present collection in InspirationHome
    /// @details    Includes “Find an inspiration”, “Clear search” and “Favorites” in the rendered
    ///             content
    ///
    /// @return     (some View) collection view
    ///
    @ViewBuilder private var collection: some View {
        let recent = library.items.filter { $0.revisited != nil }
            .sorted { ($0.revisited ?? .distantPast) > ($1.revisited ?? .distantPast) }
        let browsing = search.isEmpty && !favorites && category == nil
        HStack {
            Image(systemName: "magnifyingglass")
            TextField("Find an inspiration", text: $search)
            if !search.isEmpty { Button("Clear search", systemImage: "xmark.circle.fill") { search = "" }.labelStyle(.iconOnly) }
        }.padding(12).background(.background, in: RoundedRectangle(cornerRadius: 14))
        HStack {
            Button { favorites.toggle() } label: { Label("Favorites", systemImage: favorites ? "heart.fill" : "heart") }
                .accessibilityAddTraits(favorites ? .isSelected : [])
            Spacer()
            Menu {
                Button("All categories") { category = nil }
                ForEach(Set(library.items.map(\.category)).sorted().filter { !$0.isEmpty }, id: \.self) { name in
                    Button(name) { category = name }
                }
            } label: { Label(category ?? "Categories", systemImage: "tag") }
        }.font(.subheadline).frame(minHeight: 38)
        Text(browsing ? "Recently added" : "Your collection").font(.headline)
        if filtered.isEmpty { Text("No matching inspirations").foregroundStyle(.secondary) }
        ForEach(filtered.prefix(browsing ? 3 : filtered.count)) { row($0) }
        if browsing && !recent.isEmpty {
            Text("Recently revisited").font(.headline)
            ForEach(recent.prefix(3)) { row($0) }
        }
        if browsing && library.items.count > 3 {
            Text("Earlier inspirations").font(.headline)
            ForEach(library.items.dropFirst(3)) { row($0) }
        }
    }

    ///
    /// @fcn        InspirationHome.row(_:)
    /// @brief      Present row in InspirationHome
    /// @details    Composes `HStack`, `Button` and `Image` for InspirationHome
    ///
    /// @param[in]  item  Item (Inspiration)
    ///
    /// @return     (some View) row view
    ///
    private func row(_ item: Inspiration) -> some View {
        HStack(spacing: 10) {
            Button { show(item) } label: {
                HStack {
                    Image(systemName: item.media != nil ? "photo" : item.link.isEmpty ? "quote.bubble" : "link")
                        .frame(width: 36, height: 36).background(.tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 11))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title).font(.headline).foregroundStyle(.primary).lineLimit(2)
                        Text(item.category.isEmpty ? item.created.formatted(date: .abbreviated, time: .omitted) : item.category)
                            .font(.caption).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.contentShape(Rectangle())
            }
            heart(item)
        }.padding(10).background(PlanningFormPalette.panel(for: scheme), in: RoundedRectangle(cornerRadius: 16))
    }


    ///
    /// @fcn        InspirationHome.heart(_:)
    /// @brief      Present heart in InspirationHome
    /// @details    Composes `Button` and `Image` for InspirationHome
    ///
    /// @param[in]  item  Item (Inspiration)
    ///
    /// @return     (some View) heart view
    ///
    private func heart(_ item: Inspiration) -> some View {
        Button {
            var copy = item
            copy.favorite.toggle()
            save { $0.put(copy) }
        } label: {
            Image(systemName: item.favorite ? "heart.fill" : "heart").foregroundStyle(.pink).frame(width: 44, height: 44)
        }.accessibilityLabel(item.favorite ? "Remove from favorites" : "Add to favorites")
    }


    ///
    /// @fcn        InspirationHome.hero(_:browse:)
    /// @brief      Present hero in InspirationHome
    /// @details    Includes “Show me another” in the rendered content
    ///
    /// @param[in]  item    Item (Inspiration)
    /// @param[in]  browse  Browse (Bool)
    ///
    /// @return     (some View) hero view
    ///
    private func hero(_ item: Inspiration, browse: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack(alignment: .topTrailing) {
                InspirationArtwork(name: item.media).frame(height: 146).clipped()
                heart(item).background(.regularMaterial, in: Circle()).padding(10)
            }
            VStack(alignment: .leading, spacing: 9) {
                Text(item.words.isEmpty ? item.title : item.words)
                    .font(.system(.title3, design: .serif)).lineLimit(path.isEmpty ? 5 : nil)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !item.words.isEmpty { Text(item.title).font(.subheadline).foregroundStyle(.yellow.opacity(0.85)) }
                if path.isEmpty {
                    Divider().overlay(.white.opacity(0.22))
                    HStack {
                        Button(item.reason.isEmpty ? "Open inspiration" : "Why I saved this") { show(item) }
                            .accessibilityHint("Opens details and editing")
                        Spacer()
                        if browse && library.items.count > 1 {
                            Button("Show me another", systemImage: "arrow.triangle.2.circlepath", action: another)
                        }
                    }.font(.footnote.bold()).frame(minHeight: 38).tint(.white)
                }
            }.padding(.horizontal, 16).padding(.bottom, 14)
        }
        .foregroundStyle(.white)
        .background(Color(red: 0.13, green: 0.29, blue: 0.27))
        .clipShape(RoundedRectangle(cornerRadius: 21))
    }


    ///
    /// @fcn        InspirationHome.carryButton(_:)
    /// @brief      Present carry button in InspirationHome
    /// @details    Includes “Carrying this today” and “Carry this into today” in the rendered
    ///             content
    ///
    /// @param[in]  item  Item (Inspiration)
    ///
    /// @return     (some View) carry button view
    ///
    @ViewBuilder private func carryButton(_ item: Inspiration) -> some View {
        if item.id == carried?.id {
            Label("Carrying this today", systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.medium)).foregroundStyle(PlanningFormPalette.accent(for: scheme))
                .frame(maxWidth: .infinity).padding(.vertical, 8)
        } else {
            Button { carry(item) } label: {
                Label("Carry this into today", systemImage: "sun.max")
                    .frame(maxWidth: .infinity).padding(.vertical, 6)
            }.buttonStyle(.bordered)
        }
    }


    ///
    /// @fcn        InspirationHome.rhythm
    /// @brief      Present rhythm in InspirationHome
    /// @details    Includes “Rediscovery” in the rendered content
    ///
    /// @return     (some View) rhythm view
    ///
    private var rhythm: some View {
        VStack(alignment: .leading) {
            Button { sheet = .rhythm } label: {
                HStack {
                    Label("Rediscovery", systemImage: "arrow.triangle.2.circlepath")
                    Spacer()
                    Text(library.rhythm.frequency.rawValue).foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                }.font(.subheadline).padding(14).background(.background, in: RoundedRectangle(cornerRadius: 15))
            }
            if let error = store.reminderError { Text(error).font(.footnote) }
        }
    }

    ///
    /// @fcn        InspirationHome.reflect(_:)
    /// @brief      Present reflect in InspirationHome
    /// @details    Composes `VStack`, `Text` and `Button` for InspirationHome
    ///
    /// @param[in]  moment  Moment (InspirationLibrary.Moment)
    ///
    /// @return     (some View) reflect view
    ///
    private func reflect(_ moment: InspirationLibrary.Moment) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(moment.day == day ? "Today" : moment.day).font(.caption).foregroundStyle(.secondary)
            if let current = library.item(moment.item), current.title != moment.title || current.words != moment.words {
                Text(moment.title).bold()
                if !moment.words.isEmpty { Text(moment.words).italic() }
            }
            Text(moment.reflection.isEmpty ? "Did it mean something different by the end of your day?" : moment.reflection)
            Button(moment.reflection.isEmpty ? "Add a reflection" : "Edit reflection") { sheet = .reflection(moment) }
        }.padding().frame(maxWidth: .infinity, alignment: .leading)
            .background(.background, in: RoundedRectangle(cornerRadius: 16))
    }


    ///
    /// @fcn        InspirationHome.detail(_:)
    /// @brief      Present detail in InspirationHome
    /// @details    Includes “Why I saved this”, “Open media” and “Media is unavailable on this
    ///             device.” in the rendered content
    ///
    /// @param[in]  item  Item (Inspiration)
    ///
    /// @return     (some View) detail view
    ///
    private func detail(_ item: Inspiration) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                hero(item, browse: false)
                if !item.reason.isEmpty {
                    Text("Why I saved this").font(.headline)
                    Text(item.reason).textSelection(.enabled)
                }
                if let link = CardAttachmentStore.webURL(from: item.link) {
                    Link(destination: link) { Label(link.host ?? "Open link", systemImage: "link") }
                }
                if let name = item.media, let url = InspirationFiles.url(name) {
                    if FileManager.default.fileExists(atPath: url.path) {
                        Button("Open media", systemImage: "play.circle") { preview = url }
                    } else { Text("Media is unavailable on this device.") }
                }
                if entry == .pre { carryButton(item) }
                let moments = library.moments.reversed().filter { $0.item == item.id }
                if !moments.isEmpty {
                    Text("Days you carried this").font(.headline)
                    ForEach(moments) { reflect($0) }
                }
            }.padding()
        }
        .background(PlanningFormPalette.canvas(for: scheme).ignoresSafeArea())
        .navigationTitle("A little inspiration")
        .toolbar { Button("Edit") { sheet = .editor(item) } }
    }
}

///
/// Inspiration artwork
///
/// @section    Purpose
///     Render the artwork associated with an inspiration
///
private struct InspirationArtwork: View {
    let name: String?
    @State private var image: UIImage?

    ///
    /// @fcn        InspirationArtwork.body
    /// @brief      Build the inspiration artwork interface
    /// @details    Composes `GeometryReader`, `Image` and `InspirationLandscape` for
    ///             InspirationArtwork
    ///
    /// @return     (some View) inspiration artwork content
    ///
    var body: some View {
        GeometryReader { bounds in
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(width: bounds.size.width, height: bounds.size.height)
            } else { InspirationLandscape() }
        }
        .task(id: name) {
            image = nil
            guard let name, let url = InspirationFiles.url(name),
                  UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true else { return }
            let result = await Task.detached(priority: .utility) { () -> UIImage? in
                guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                      let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                        kCGImageSourceCreateThumbnailFromImageAlways: true,
                        kCGImageSourceCreateThumbnailWithTransform: true,
                        kCGImageSourceThumbnailMaxPixelSize: 960] as CFDictionary) else { return nil }
                return UIImage(cgImage: thumb)
            }.value
            if !Task.isCancelled { image = result }
        }
    }
}

///
/// A small lake at sunset for entries without personal artwork.
///
/// @section    Purpose
///     Draw the landscape behind an inspiration
///
private struct InspirationLandscape: View {
    ///
    /// @fcn        InspirationLandscape.body
    /// @brief      Build the inspiration landscape interface
    /// @details    Composes `Canvas`, `CGPoint` and `Path` for InspirationLandscape
    ///
    /// @return     (some View) inspiration landscape content
    ///
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height

            ///
            /// @fcn        InspirationLandscape.body.point(_:_:)
            /// @brief      Resolve point for body
            /// @details    Returns `CGPoint(x: x*w, y: y*h)`
            ///
            /// @param[in]  x  X (CGFloat)
            /// @param[in]  y  Y (CGFloat)
            ///
            /// @return     (CGPoint) point
            ///
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x*w, y: y*h) }


            context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                Gradient(colors: [.orange.opacity(0.8), Color(red: 1, green: 0.89, blue: 0.66), .teal]),
                startPoint: .zero, endPoint: point(0, 1)))
            let r = h * 0.145
            context.fill(Path(ellipseIn: CGRect(x: w*0.6-r, y: h*0.38-r, width: r*2, height: r*2)),
                         with: .color(Color(red: 1, green: 0.97, blue: 0.82)))
            for layer in 0..<3 {
                var hills = Path()
                hills.move(to: point(0, 1))
                for i in 0...90 {
                    let x = CGFloat(i) / 90
                    let y = 0.33 + CGFloat(layer)*0.105 + 0.15*sin(x*3.14) + 0.05*cos(x*15+CGFloat(layer)*2)
                    hills.addLine(to: point(x, y))
                }
                hills.addLine(to: point(1, 1))
                context.fill(hills, with: .color(Color(red: 0.1, green: 0.25, blue: 0.24).opacity(0.33)))
            }
            context.fill(Path(CGRect(x: 0, y: h*0.62, width: w, height: h*0.38)), with: .linearGradient(
                Gradient(colors: [Color(red: 0.94, green: 0.75, blue: 0.48), Color(red: 0.13, green: 0.29, blue: 0.27)]),
                startPoint: point(0, 0.62), endPoint: point(0, 1)))
            for i in 0..<10 {
                let y = 0.64 + CGFloat(i)*0.029
                let x = 0.6 + 0.017*sin(CGFloat(i)*9)
                var line = Path()
                line.move(to: point(x-0.045, y))
                line.addLine(to: point(x+0.035, y))
                context.stroke(line, with: .color(.yellow.opacity(0.6)), lineWidth: 1)
            }
            for side in [false, true] {
                for i in 0..<16 {
                    let t = CGFloat(i)/16
                    let x = side ? 1-t*0.22 : t*0.36
                    let base = 0.92-t*0.2
                    let top = base-(1-t)*(0.46+sin(CGFloat(i)*13)*0.21)
                    var pine = Path()
                    pine.move(to: point(x, top))
                    pine.addLine(to: point(x-0.05, 1))
                    pine.addLine(to: point(x+0.05, 1))
                    context.fill(pine, with: .color(Color(red: 0.13, green: 0.29, blue: 0.27)))
                }
            }
        }.accessibilityHidden(true)
    }
}
