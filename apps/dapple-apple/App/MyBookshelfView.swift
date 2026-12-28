import SwiftUI

struct MyBookshelfView: View {
    let shelf: Bookshelf
    @Environment(\.dappleTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.dynamicTypeSize) private var type
    @Namespace private var jackets
    @State private var creating = false
    @State private var finishPicker = false
    @State private var exhibition: ExhibitionDraft?
    @State private var viewing: PrintPresentation?
    @State private var deleting: Exhibition?

    private var archive: CreativeShelf { shelf.collection.value }
    private var finished: [Artwork] {
        shelf.catalog.available.filter { shelf.catalog[$0].finished }
            .sorted { shelf.catalog[$0].updatedAt > shelf.catalog[$1].updatedAt }
    }
    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: type.isAccessibilitySize ? 240 : 134), spacing: 14, alignment: .top)]
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 28) {
                StoreStatus(store: shelf.collection)
                if shelf.collection.loaded {
                    if archive.books.isEmpty { firstBook } else { books }
                }
                groups
                finishedPages
                if !archive.exhibitions.isEmpty { exhibitions }
            }
            .frame(maxWidth: 940).padding(18).frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("bookshelf-scroll")
        .creativePage("My Bookshelf", theme: theme)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    finishPicker = true
                } label: {
                    Image(systemName: "paintpalette")
                }
                .accessibilityLabel("Book spines")
                .disabled(!shelf.collection.loaded)
                .popover(isPresented: $finishPicker) {
                    SpineStyles(shelf: shelf).presentationDetents([.medium, .large])
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    creating = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("New book")
                .accessibilityIdentifier("new-book")
                .disabled(!shelf.collection.loaded)
            }
        }
        .fullScreenCover(isPresented: $creating) { BookComposer(shelf: shelf) }
        .fullScreenCover(item: $exhibition) { draft in
            ExhibitionDesigner(shelf: shelf, original: draft.original, initial: draft.initial)
        }
        .modifier(ReaderCover(shelf: shelf, origin: "My Bookshelf", viewing: $viewing))
        .confirmationDialog(
            "Delete exhibition? All drawings stay saved.",
            isPresented: Binding(
                get: { deleting != nil }, set: { if !$0 { deleting = nil } }
            ), titleVisibility: .visible, presenting: deleting
        ) { item in
            Button("Delete exhibition", role: .destructive) {
                Task { await shelf.collection.change { try $0.remove(item) } }
            }
        }
    }

    private var firstBook: some View {
        StudioAction(title: "Create a book", symbol: "plus", primary: true) { creating = true }
            .frame(maxWidth: 360).frame(maxWidth: .infinity)
            .accessibilityIdentifier("first-book")
    }

    private var books: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("My books").studioHeading()
            Text("Star up to four books to show them in Studio.")
                .font(.subheadline).foregroundStyle(.secondary)
            LazyVGrid(columns: columns, spacing: 22) {
                ForEach(archive.books) { book in
                    VStack(spacing: 4) {
                        Button {
                            viewing = .book(book)
                        } label: {
                            VolumeCover(shelf: shelf, volume: .personal(book))
                                .jacketSource(book.id, in: jackets, reduced: reduced)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(PressFeedback())
                        .accessibilityLabel("Read " + book.title)
                        .accessibilityIdentifier("book-" + book.id.uuidString)
                        .contextMenu { arrange(book) }
                        .accessibilityActions { arrange(book) }
                        HStack(spacing: 0) {
                            NavigationLink {
                                OpenVolume(shelf: shelf, id: book.id)
                                    .jacketTransition(book.id, in: jackets, reduced: reduced)
                            } label: {
                                HStack(spacing: 5) {
                                    Text(book.title).font(.subheadline.weight(.medium)).lineLimit(3)
                                    Image(systemName: "pencil").font(.footnote).foregroundStyle(.secondary)
                                }
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .accessibilityLabel("Manage " + book.title)
                            .accessibilityIdentifier("manage-book-" + book.id.uuidString)
                            HighlightButton(shelf: shelf, book: book)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private func arrange(_ book: ArtBook) -> some View {
        if let i = archive.books.firstIndex(of: book) {
            if i > 0 {
                Button {
                    Task { await shelf.collection.change { try $0.moveBook(book.id, by: -1) } }
                } label: {
                    Label("Move earlier", systemImage: "arrow.backward")
                }
            }
            if i + 1 < archive.books.count {
                Button {
                    Task { await shelf.collection.change { try $0.moveBook(book.id, by: 1) } }
                } label: {
                    Label("Move later", systemImage: "arrow.forward")
                }
            }
        }
    }

    private var finishedPages: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Finished artwork").studioHeading()
            if finished.isEmpty {
                Text("Mark a drawing as finished from its page menu to display it here.")
                    .foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 18) {
                        ForEach(finished) { page in
                            Button {
                                viewing = .art(pages: finished.map(\.id), start: page.id)
                            } label: {
                                VStack(spacing: 10) {
                                    FramedPrint(shelf: shelf, id: page.id, frame: .none)
                                        .frame(width: 186, height: 234)
                                    Text(page.title).font(.system(.headline, design: .serif))
                                }
                                .frame(width: 190)
                            }
                            .buttonStyle(PressFeedback())
                            .accessibilityIdentifier("finished-" + page.id)
                        }
                    }
                    .padding(.vertical, 10)
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned)
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                Button {
                    exhibition = ExhibitionDraft(original: nil, initial: Exhibition(pages: finished.map(\.id)))
                } label: {
                    Label("Design an exhibition", systemImage: "photo.on.rectangle.angled")
                        .font(.headline).frame(minHeight: 46)
                }
                .disabled(!shelf.collection.loaded)
                .accessibilityIdentifier("new-exhibition")
            }
        }
    }

    private var exhibitions: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Exhibitions").studioHeading()
            ForEach(archive.exhibitions) { item in
                VStack(spacing: 8) {
                    Button {
                        viewing = .exhibit(item)
                    } label: {
                        ExhibitionWall(shelf: shelf, show: item, pages: Array(item.pages.prefix(item.layout.size)))
                            .frame(height: 242).clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(PressFeedback(pressedScale: 0.99))
                    .accessibilityLabel("Open " + item.title)
                    HStack {
                        Text(item.title).font(.headline)
                        Spacer()
                        Menu {
                            Button("Edit exhibition") {
                                exhibition = ExhibitionDraft(original: item, initial: item)
                            }
                            Button("Delete exhibition", role: .destructive) { deleting = item }
                        } label: {
                            Image(systemName: "ellipsis").frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Options for " + item.title)
                    }
                }
            }
        }
    }

    private var groups: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Collections").studioHeading()
            LazyVGrid(columns: columns, spacing: 22) {
                ForEach(shelf.catalog.collections) { group in
                    let volume = ShelfVolume.collection(group)
                    Button {
                        viewing = volume.presentation
                    } label: {
                        VolumeLabel(shelf: shelf, volume: volume)
                    }
                    .buttonStyle(PressFeedback(pressedScale: 0.985))
                    .accessibilityLabel("Read " + group.id)
                    .accessibilityIdentifier("collection-" + group.id)
                }
            }
        }
    }
}

struct HighlightButton: View {
    let shelf: Bookshelf
    let book: ArtBook
    @State private var replacing = false
    var body: some View {
        let ids = shelf.collection.value.highlights
        let enabled = ids.contains(book.id)
        Button {
            if !enabled && ids.count >= CreativeShelf.highlightLimit {
                replacing = true
            } else {
                let id = book.id
                Task { await shelf.collection.change { try $0.highlight(id, enabled: !enabled) } }
            }
        } label: {
            Image(systemName: enabled ? "star.fill" : "star")
                .frame(width: 44, height: 44).contentShape(Circle())
        }
        .buttonStyle(PressFeedback())
        .disabled(shelf.collection.saving)
        .confirmationDialog("Replace a highlighted book", isPresented: $replacing, titleVisibility: .visible) {
            ForEach(shelf.collection.value.featured) { old in
                Button(old.title) {
                    let id = book.id
                    Task { await shelf.collection.change { try $0.replaceHighlight(old.id, with: id) } }
                }
            }
        }
        .accessibilityLabel((enabled ? "Unhighlight " : "Highlight ") + book.title)
        .accessibilityIdentifier("highlight-" + book.id.uuidString)
        .accessibilityAddTraits(enabled ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: enabled) { old, new in old != new && shelf.kit.haptics }
    }
}

private struct SpineStyles: View {
    let shelf: Bookshelf
    @State private var finish = CreativeShelf.Finish.natural
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let extra = finish != .natural && finish != shelf.collection.value.finish && !shelf.access.premium
        ScrollView {
            VStack(spacing: 22) {
                Text("Book spines").studioHeading()
                if let group = shelf.catalog.collections.first {
                    VolumeCover(shelf: shelf, volume: .collection(group), finish: finish)
                        .frame(width: 132)
                }
                Picker("Finish", selection: $finish) {
                    ForEach(CreativeShelf.Finish.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                if extra { FeaturePreview(shelf: shelf, feature: .shelving) }
                StoreStatus(store: shelf.collection)
                StudioAction(title: "Done", symbol: "checkmark", primary: true) {
                    if extra { dismiss(); return }
                    let value = finish, access = shelf.access
                    Task {
                        if await shelf.collection.change({ try $0.choose(value, access: access) }) { dismiss() }
                    }
                }
            }
            .padding(20)
        }
        .frame(idealWidth: 380, idealHeight: 460)
        .onAppear { finish = shelf.collection.value.finish }
    }
}
