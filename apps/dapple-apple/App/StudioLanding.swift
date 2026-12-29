import SwiftUI

struct StudioLanding: View {
    let shelf: Bookshelf
    let bottomClearance: CGFloat
    @State private var viewing: PrintPresentation?
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.scenePhase) private var scene

    var body: some View {
        GeometryReader { geo in
            let layout = StudioLayout(
                viewport: CGSize(width: geo.size.width, height: max(0, geo.size.height - bottomClearance)),
                accessibility: type.isAccessibilitySize)
            ScrollView {
                VStack(alignment: .leading, spacing: layout.sideBySide ? 22 : 28) {
                    TodayInColor(shelf: shelf, journalLink: true, layout: layout)
                        .journalPrivacy()
                    shelfLink(layout)
                    StoreStatus(store: shelf.collection)
                }
                .frame(width: layout.contentWidth)
                .padding(.vertical, 16)
                .padding(.bottom, bottomClearance)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .accessibilityIdentifier("studio-scroll")
        }
        .modifier(ReaderCover(shelf: shelf, origin: "Studio", viewing: $viewing))
        .task(id: scene) {
            if scene == .active && !shelf.journal.loaded { await shelf.journal.load() }
        }
    }

    private func shelfLink(_ layout: StudioLayout) -> some View {
        let volumes = shelf.collection.value.studioBooks(in: shelf.catalog)
        let column = GridItem(.flexible(), spacing: layout.bookSpacing, alignment: .top)
        return VStack(alignment: .leading, spacing: 12) {
            GalleryLink(value: .bookshelf) {
                HStack {
                    Text("My Bookshelf").studioHeading()
                    Image(systemName: "chevron.forward").font(.headline).foregroundStyle(.secondary)
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(PressFeedback())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("My Bookshelf")
            .accessibilityValue(shelf.collection.value.featured.map(\.title).joined(separator: ", "))
            .accessibilityHint("Manage your books and browse all collections.")
            .accessibilityIdentifier("studio-bookshelf")
            LazyVGrid(columns: Array(repeating: column, count: layout.bookColumns), spacing: 20) {
                ForEach(volumes) { volume in
                    Button {
                        viewing = volume.presentation
                    } label: {
                        VolumeLabel(shelf: shelf, volume: volume)
                    }
                    .buttonStyle(PressFeedback(pressedScale: 0.985))
                    .accessibilityLabel("Read " + volume.title)
                    .accessibilityIdentifier("studio-volume-" + volume.id)
                }
            }
        }
    }
}

struct TodayInColor: View {
    let shelf: Bookshelf
    let journalLink: Bool
    var layout: StudioLayout? = nil
    @State private var anchor = PrintAnchor()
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
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        Group {
            if let layout, layout.sideBySide {
                HStack(spacing: layout.todaySpacing) {
                    // The larger print is a second touch route to the existing
                    // drawing action. Keep a single announcement for VoiceOver.
                    Button(action: openDrawing) { artwork(wide: true) }
                        .disabled(!shelf.journal.loaded || page == nil)
                        .buttonStyle(PressFeedback(pressedScale: 0.985))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 8) {
                        journalLinkView(wide: true, separatePrint: true)
                        StoreStatus(store: shelf.journal)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    actions.frame(width: StudioLayout.actionWidth)
                }
                .frame(width: layout.todayWidth)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
            } else {
                VStack(alignment: .leading, spacing: wide ? 24 : 18) {
                    if journalLink {
                        journalLinkView(wide: wide, separatePrint: false)
                    } else {
                        journalFace(wide: wide)
                    }
                    StoreStatus(store: shelf.journal)
                    actions
                }
                .padding(wide ? 28 : 16)
            }
        }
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

    private func openDrawing() {
        if let page {
            shelf.open(page, from: journalLink ? "Studio" : "Color Journal", preview: anchor.snapshot(for: page))
        }
    }

    private var actions: some View {
        let besidePrint = layout?.sideBySide == true
        let stack =
            besidePrint || type >= .xLarge
            ? AnyLayout(VStackLayout(spacing: besidePrint ? 12 : 8)) : AnyLayout(HStackLayout(spacing: 8))
        return stack {
            StudioAction(title: "Tap to color", symbol: "paintbrush", perform: openDrawing)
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

    private func journalLinkView(wide: Bool, separatePrint: Bool) -> some View {
        GalleryLink(value: GalleryDestination.journal) {
            if separatePrint {
                summary(wide: true)
                    .multilineTextAlignment(.leading)
                    .contentShape(Rectangle())
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(page?.title ?? "Drawing unavailable")
            } else {
                journalFace(wide: wide).contentShape(Rectangle())
            }
        }
        .buttonStyle(PressFeedback(pressedScale: 0.99))
        .accessibilityHint("Open the calendar, entries and look back.")
        .accessibilityIdentifier("studio-today")
    }

    private func journalFace(wide: Bool) -> some View {
        let stack =
            type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .center, spacing: wide ? 28 : 14))
        return stack {
            summary(wide: wide)
            artwork(wide: wide)
        }
        .multilineTextAlignment(.leading)
        .accessibilityElement(children: .combine)
    }

    private func summary(wide: Bool) -> some View {
        VStack(alignment: .leading, spacing: layout?.sideBySide == true ? 9 : 12) {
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
    }

    private func artwork(wide: Bool) -> some View {
        VStack(spacing: 8) {
            LinkedPrint(shelf: shelf, id: entry?.pageID ?? shelf.today.id, radius: 12)
                .environment(\.printAnchor, anchor)
                .aspectRatio(0.76, contentMode: .fit)
                .shadow(color: .black.opacity(0.12), radius: 7, y: 4)
            Text(page?.title ?? "Drawing unavailable").font(.caption.weight(.medium)).lineLimit(2)
                .multilineTextAlignment(.center)
        }
        .frame(width: layout?.drawingWidth ?? (wide ? 170 : 106))
    }
}
