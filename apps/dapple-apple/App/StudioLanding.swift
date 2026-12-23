import SwiftUI

struct StudioLanding: View {
    let shelf: Bookshelf
    @Environment(\.dappleTheme) private var theme
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.scenePhase) private var scene

    var body: some View {
        GeometryReader { geo in
            let layout = StudioLayout(
                viewport: geo.size, count: shelf.collection.value.featured.count,
                accessibility: type.isAccessibilitySize)
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    TodayInColor(shelf: shelf, journalLink: true, layout: layout)
                        .journalPrivacy()
                    shelfLink(layout)
                    StoreStatus(store: shelf.collection)
                }
                .frame(width: layout.contentWidth)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .accessibilityIdentifier("studio-scroll")
        }
        .task(id: scene) {
            if scene == .active && !shelf.journal.loaded { await shelf.journal.load() }
        }
    }

    private func shelfLink(_ layout: StudioLayout) -> some View {
        let books = shelf.collection.value.featured
        return NavigationLink(value: GalleryDestination.bookshelf) {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("My Bookshelf").studioHeading()
                    Image(systemName: "chevron.forward").font(.headline).foregroundStyle(.secondary)
                }
                if books.isEmpty {
                    starterShelf
                } else {
                    BookLedge(finish: shelf.collection.value.finish) {
                        HStack(alignment: .bottom, spacing: 14) {
                            ForEach(books) { book in
                                BookJacket(shelf: shelf, book: book)
                                    .frame(width: layout.bookWidth)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .frame(maxWidth: 640)
                    .padding(.horizontal, 4).frame(maxWidth: .infinity)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressFeedback(pressedScale: 0.985))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("My Bookshelf")
        .accessibilityValue(books.map(\.title).joined(separator: ", "))
        .accessibilityHint("Open books, collections and finished art.")
        .accessibilityIdentifier("studio-bookshelf")
    }

    private var starterShelf: some View {
        let empty = shelf.collection.value.books.isEmpty
        return VStack(spacing: 14) {
            BookLedge(finish: shelf.collection.value.finish) {
                HStack(alignment: .bottom, spacing: 0) {
                    if !empty {
                        // An unhighlighted shelf gets an invitation, never an
                        // automatically featured user book.
                        Image(systemName: "books.vertical")
                            .font(.system(size: 56, weight: .light))
                            .frame(width: 108, height: 105)
                            .foregroundStyle(theme.accent)
                    } else {
                        GalleryPaper(shelf: shelf, page: .gardenAnemones, radius: 5, inset: 2)
                            .frame(width: 80, height: 105)
                        GalleryPaper(shelf: shelf, page: .oliveGrove, radius: 5, inset: 2)
                            .frame(width: 80, height: 105)
                    }
                }
                .shadow(color: .black.opacity(0.14), radius: 5, y: 3)
            }
            Text(empty ? "Make your first coloring book" : "Choose up to three books to highlight")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
        }
    }
}

struct TodayInColor: View {
    let shelf: Bookshelf
    let journalLink: Bool
    var layout: StudioLayout? = nil
    @Environment(\.dappleTheme) private var theme
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var entry: JournalEntry? { shelf.journal.value.entries.first { $0.day == shelf.localDay } }
    private var page: Artwork? {
        shelf.catalog.journalDrawing(for: entry, daily: shelf.today)
    }

    private var tint: Color {
        let base: UInt32
        switch shelf.journal.value.style {
        case .classic: base = 0xD88466
        case .orchard: base = 0x6BA899
        case .lavender: base = 0x9984C9
        }
        return Color(rgb: shelf.journal.value.style == .classic ? (entry?.colors.first ?? base) : base)
    }

    var body: some View {
        let wide = layout?.roomy ?? (sizeClass == .regular && !type.isAccessibilitySize)
        let actions =
            type >= .xLarge
            ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        VStack(alignment: .leading, spacing: wide ? 24 : 18) {
            if journalLink {
                NavigationLink(value: GalleryDestination.journal) {
                    journalFace(wide: wide).contentShape(Rectangle())
                }
                .buttonStyle(PressFeedback(pressedScale: 0.99))
                .accessibilityHint("Open the calendar, entries and look back.")
                .accessibilityIdentifier("studio-today")
            } else {
                journalFace(wide: wide)
            }
            StoreStatus(store: shelf.journal)
            actions {
                StudioAction(title: "Tap to color", symbol: "paintbrush") {
                    if let page { shelf.open(page, from: journalLink ? "Studio" : "Color Journal") }
                }
                .disabled(!shelf.journal.loaded || page == nil)
                .accessibilityHint(page.map { "Open " + $0.title } ?? "Drawing unavailable")
                .accessibilityIdentifier("journal-color-today")
                StudioAction(title: "Add Entry", symbol: "plus", primary: true) {
                    shelf.composing = JournalDraft(day: shelf.localDay)
                }
                .disabled(!shelf.journal.loaded)
                .accessibilityIdentifier("journal-add")
            }
        }
        .padding(wide ? 28 : 16)
        .background {
            ZStack {
                theme.panel
                if contrast != .increased {
                    RadialGradient(
                        colors: [tint.opacity(0.24), .clear], center: .topTrailing,
                        startRadius: 18, endRadius: wide ? 470 : 290)
                }
            }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(.primary.opacity(contrast == .increased ? 0.5 : 0.07)))
    }

    private func journalFace(wide: Bool) -> some View {
        let stack =
            type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .center, spacing: wide ? 28 : 14))
        return stack {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 5) {
                    Text(journalLink ? "Color Journal" : "Today")
                        .font(.subheadline.weight(.semibold))
                    if journalLink { Image(systemName: "chevron.forward").font(.caption.bold()) }
                }
                Text(journalLink ? "Today" : shelf.localDay.date.formatted(.dateTime.month(.wide).day()))
                    .font(.system(.largeTitle, design: .serif, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                if let entry {
                    if !entry.colors.isEmpty {
                        PaintDots(colors: entry.colors, diameter: wide ? 30 : 22)
                    }
                    if entry.mood.hasContent {
                        Text(entry.mood).font(.headline).lineLimit(2)
                    }
                    if entry.thoughts.hasContent {
                        Text(entry.thoughts).font(.body).foregroundStyle(.secondary).lineLimit(3)
                    }
                    if !entry.mood.hasContent && !entry.thoughts.hasContent && entry.colors.isEmpty {
                        Text(entry.pageID.flatMap { Artwork.page(id: $0)?.title } ?? "Today’s entry")
                            .font(.headline)
                    }
                } else {
                    Text("How do you feel?").font(.headline)
                    Text("Pick a mood, a color or a thought to remember.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 8) {
                LinkedPrint(shelf: shelf, id: entry?.pageID ?? shelf.today.id, radius: 12)
                    .aspectRatio(0.76, contentMode: .fit)
                    .shadow(color: .black.opacity(0.12), radius: 7, y: 4)
                Text(page?.title ?? "Drawing unavailable").font(.caption.weight(.medium)).lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .frame(width: layout?.drawingWidth ?? (wide ? 170 : 106))
        }
        .multilineTextAlignment(.leading)
        .accessibilityElement(children: .combine)
    }
}
