import SwiftUI

struct OpenVolume: View {
    let shelf: Bookshelf
    let id: UUID
    @Environment(\.dappleTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    @State private var edit: BookComposer.Step?
    @State private var viewing: PrintPresentation?
    @State private var paintAfterViewing: Artwork?
    @State private var deleting = false

    private var book: ArtBook? { shelf.collection.value.books.first { $0.id == id } }

    var body: some View {
        ScrollView {
            if let book {
                VStack(alignment: .leading, spacing: 24) {
                    cover(book)
                    StoreStatus(store: shelf.collection)
                    HStack {
                        Text("Pages").studioHeading()
                        Button("Arrange") { edit = .arrange }.frame(minHeight: 44)
                            .accessibilityIdentifier("arrange-book")
                    }
                    ForEach(book.pages, id: \.self) { pageID in
                        let page = Artwork.page(id: pageID)
                        Button {
                            if let page { shelf.open(page, from: book.title) }
                        } label: {
                            HStack(spacing: 16) {
                                LinkedPrint(shelf: shelf, id: pageID).frame(width: 66, height: 86)
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(page?.title ?? "Unavailable page")
                                        .font(.system(.headline, design: .serif))
                                    if let page {
                                        let status = shelf.catalog[page]
                                        let label =
                                            status.finished
                                            ? "Finished" : status.personal ? "In progress" : "Unstarted"
                                        Text(status.needsReview ? "Review save" : label)
                                            .font(.subheadline).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.forward").foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PressFeedback())
                        .disabled(!(page.map { shelf.catalog.permits($0) } ?? false))
                        .accessibilityIdentifier("book-page-" + pageID)
                        Divider()
                    }
                    StudioAction(title: "Add pages", symbol: "plus") { edit = .pages }
                }
                .frame(maxWidth: 700).padding(20).frame(maxWidth: .infinity)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) { HighlightButton(shelf: shelf, book: book) }
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button("Edit book") { edit = .pages }
                            Button("Design cover") { edit = .cover }
                            Button("Delete book", role: .destructive) { deleting = true }
                        } label: {
                            Image(systemName: "ellipsis")
                        }
                        .accessibilityLabel("Book options")
                    }
                }
                .confirmationDialog(
                    "Delete this book? Your drawings will stay in Gleam.",
                    isPresented: $deleting, titleVisibility: .visible
                ) {
                    Button("Delete book", role: .destructive) {
                        Task {
                            if await shelf.collection.change({ try $0.remove(book) }) { dismiss() }
                        }
                    }
                }
                .fullScreenCover(item: $edit) { start in BookComposer(shelf: shelf, original: book, start: start) }
            }
        }
        .creativePage(book?.title ?? "Book", theme: theme)
        .fullScreenCover(
            item: $viewing,
            onDismiss: {
                if let page = paintAfterViewing {
                    paintAfterViewing = nil
                    shelf.open(page, from: book?.title ?? "My Bookshelf")
                }
            }
        ) { item in
            PrintViewer(shelf: shelf, presentation: item) { page in
                paintAfterViewing = page
                viewing = nil
            }
        }
    }

    private func cover(_ book: ArtBook) -> some View {
        let layout =
            type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 18))
            : AnyLayout(HStackLayout(spacing: 22))
        return layout {
            Button {
                edit = .cover
            } label: {
                BookJacket(shelf: shelf, book: book).frame(maxWidth: 186)
            }
            .buttonStyle(PressFeedback())
            .accessibilityLabel("Design cover")
            VStack(alignment: .leading, spacing: 12) {
                Text(book.title).font(.system(.title, design: .serif, weight: .bold))
                Text(book.pages.count == 1 ? "1 page" : "\(book.pages.count) pages").foregroundStyle(.secondary)
                Button {
                    viewing = .book(book)
                } label: {
                    Label("Preview", systemImage: "book").font(.headline)
                        .padding(.horizontal, 14).frame(minHeight: 46)
                }
                .buttonStyle(PressFeedback())
                .controlSurface(Capsule(), interactive: true)
                .accessibilityIdentifier("preview-book")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct BookComposer: View {
    enum Step: String, Identifiable {
        case pages, cover, arrange, review
        var id: Self { self }
    }
    let shelf: Bookshelf
    let original: ArtBook?
    @State private var book: ArtBook
    @State private var path: [Step]
    @State private var highlight: Bool
    @State private var confirming = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dappleTheme) private var theme
    @State private var onlyMine = false
    @FocusState private var typing: Bool

    init(shelf: Bookshelf, original: ArtBook? = nil, start: Step = .pages) {
        self.shelf = shelf
        self.original = original
        _book = State(initialValue: original ?? ArtBook())
        _path = State(initialValue: start == .pages ? [] : [start])
        _highlight = State(
            initialValue: original.map { shelf.collection.value.highlights.contains($0.id) } ?? false)
    }

    private var ready: Bool { book.title.hasContent && !book.pages.isEmpty }
    private var extra: CreativeAccess.Extra? {
        do {
            try shelf.access.check(book, replacing: original, count: shelf.collection.value.books.count)
            return nil
        } catch { return error as? CreativeAccess.Extra }
    }

    var body: some View {
        NavigationStack(path: $path) {
            pages
                .creativePage(original == nil ? "New book" : "Edit book", theme: theme)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") {
                            if book == original || (!book.title.hasContent && book.pages.isEmpty && original == nil)
                            {
                                dismiss()
                            } else {
                                confirming = true
                            }
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Next") {
                            typing = false
                            path.append(.cover)
                        }
                        .disabled(!ready)
                        .accessibilityIdentifier("book-next")
                    }
                }
                .navigationDestination(for: Step.self) { step in
                    switch step {
                    case .pages: pages
                    case .cover:
                        CoverDesigner(shelf: shelf, book: $book)
                            .toolbar {
                                ToolbarItem(placement: .confirmationAction) { previewButton }
                            }
                    case .arrange:
                        ArrangePages(shelf: shelf, pages: $book.pages)
                            .toolbar {
                                ToolbarItem(placement: .confirmationAction) { previewButton }
                            }
                    case .review:
                        review
                    }
                }
        }
        .interactiveDismissDisabled()
        .confirmationDialog("Discard changes to this book?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Discard changes", role: .destructive) { dismiss() }
        }
    }

    private var previewButton: some View {
        Button("Preview") { path.append(.review) }
            .disabled(!ready)
            .accessibilityIdentifier("book-review")
    }

    private var pages: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                TextField("Book title", text: $book.title)
                    .font(.system(.title, design: .serif, weight: .bold))
                    .focused($typing).submitLabel(.done)
                    .frame(minHeight: 54)
                    .accessibilityIdentifier("book-title")
                Divider()
                if !book.pages.isEmpty {
                    HStack {
                        Text(book.pages.count == 1 ? "1 page" : "\(book.pages.count) pages").studioHeading()
                        Button("Arrange") { path.append(.arrange) }.frame(minHeight: 44)
                    }
                } else {
                    Text("Choose your pages").studioHeading()
                }
                Picker("Source", selection: $onlyMine) {
                    Text("All pages").tag(false)
                    Text("My drawings").tag(true)
                }
                .pickerStyle(.segmented)
                let choices = shelf.catalog.available.filter { !onlyMine || shelf.catalog[$0].inStudio }
                if choices.isEmpty {
                    Text("Start coloring to find your drawings here.").foregroundStyle(.secondary)
                }
                PrintPicker(shelf: shelf, pages: choices, selected: book.pages) { id in
                    if book.pages.contains(id) {
                        book.pages.removeAll { $0 == id }
                    } else {
                        book.pages.append(id)
                    }
                    typing = false
                }
                StudioAction(title: "Design cover", symbol: "paintpalette", primary: true) {
                    path.append(.cover)
                }
                .disabled(!ready)
            }
            .frame(maxWidth: 880).padding(18).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .accessibilityIdentifier("book-pages")
    }

    private var review: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                BookJacket(shelf: shelf, book: book)
                    .frame(maxWidth: 218).frame(maxWidth: .infinity)
                Text(book.title).studioHeading()
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(book.pages, id: \.self) { id in
                            LinkedPrint(shelf: shelf, id: id).frame(width: 88, height: 115)
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                NavigationLink {
                    PrintReader(shelf: shelf, item: .book(book), paint: nil)
                        .creativePage("Page preview", theme: theme)
                } label: {
                    Label("Turn the pages", systemImage: "book").frame(minHeight: 44)
                }
                if let extra {
                    FeaturePreview(shelf: shelf, feature: extra)
                    if extra == .covers {
                        StudioAction(
                            title: original == nil ? "Use standard cover" : "Restore saved cover",
                            symbol: "book.closed"
                        ) {
                            book.cover = original?.cover ?? CoverDesign(ink: book.cover.ink)
                        }
                        .accessibilityIdentifier("standard-book-cover")
                    }
                } else {
                    let full = shelf.collection.value.highlights.count == 3
                    let wasHighlighted = shelf.collection.value.highlights.contains(book.id)
                    if full && !wasHighlighted {
                        Text("Three books are highlighted. You can change them in My Bookshelf.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        Toggle("Highlight in Studio", isOn: $highlight).frame(minHeight: 48)
                            .accessibilityIdentifier("highlight-book")
                    }
                    StudioAction(title: "Save book", symbol: "checkmark", primary: true, perform: save)
                        .disabled(shelf.collection.saving)
                        .accessibilityIdentifier("save-book")
                }
                StoreStatus(store: shelf.collection)
            }
            .frame(maxWidth: 580).padding(18).frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("book-review-scroll")
        .creativePage("Preview book", theme: theme)
    }

    private func save() {
        var copy = book
        copy.title = copy.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let item = copy, old = original, access = shelf.access, pin = highlight
        Task {
            if await shelf.collection.change({ data in
                try data.save(item, replacing: old, access: access)
                try data.highlight(item.id, enabled: pin)
            }) {
                dismiss()
            }
        }
    }
}
