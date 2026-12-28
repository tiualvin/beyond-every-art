import SwiftUI

enum PrintPresentation: Identifiable {
    case book(ArtBook)
    case exhibit(Exhibition)
    case art(pages: [String], start: String)
    case collection(title: String, pages: [String])

    var id: String {
        switch self {
        case .book(let book): return book.id.uuidString
        case .exhibit(let show): return show.id.uuidString
        case .art(_, let start): return start
        case .collection(let title, _): return title
        }
    }

    var title: String {
        switch self {
        case .book(let book): return book.title
        case .exhibit(let show): return show.title
        case .art: return "Finished artwork"
        case .collection(let title, _): return title
        }
    }

    var pages: [String] {
        switch self {
        case .book(let book): return book.pages
        case .exhibit(let show): return show.pages
        case .art(let pages, _), .collection(_, let pages): return pages
        }
    }

    var start: String? {
        if case .art(_, let page) = self { return page }
        return pages.first
    }

    var arrangement: Exhibition.Layout? {
        switch self {
        case .book: return nil
        case .exhibit(let show): return show.layout
        case .art, .collection: return .solo
        }
    }
}

extension ShelfVolume {
    var presentation: PrintPresentation {
        switch self {
        case .personal(let book): return .book(book)
        case .collection(let group): return .collection(title: group.id, pages: group.pages.map(\.id))
        }
    }
}

/// Wait for the presented book to close before handing its selected page
/// to the editor. This also preserves the correct back destination.
struct ReaderCover: ViewModifier {
    let shelf: Bookshelf
    let origin: String
    @Binding var viewing: PrintPresentation?
    @State private var pending: Artwork?

    func body(content: Content) -> some View {
        content.fullScreenCover(
            item: $viewing,
            onDismiss: {
                if let page = pending {
                    pending = nil
                    shelf.open(page, from: origin)
                }
            }
        ) { item in
            PrintViewer(shelf: shelf, presentation: item) { page in
                pending = page
                viewing = nil
            }
        }
    }
}

struct PrintViewer: View {
    let shelf: Bookshelf
    let presentation: PrintPresentation
    let paint: (Artwork) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dappleTheme) private var theme
    @State private var exporting = false

    var body: some View {
        NavigationStack {
            PrintReader(shelf: shelf, item: presentation, paint: paint)
                .creativePage(presentation.title, theme: theme)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { dismiss() }.accessibilityIdentifier("close-preview")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            exporting = true
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                        }
                        .accessibilityLabel("Export PDF")
                        .accessibilityIdentifier("export-art")
                        .popover(isPresented: $exporting) {
                            PortfolioExport(shelf: shelf, item: presentation)
                                .presentationDetents([.medium, .large])
                        }
                    }
                }
        }
    }
}

struct PrintReader: View {
    let shelf: Bookshelf
    let item: PrintPresentation
    let paint: ((Artwork) -> Void)?
    @State private var focus: String?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.dappleTheme) private var theme

    init(shelf: Bookshelf, item: PrintPresentation, paint: ((Artwork) -> Void)?) {
        self.shelf = shelf
        self.item = item
        self.paint = paint
        _focus = State(initialValue: item.start)
    }

    var body: some View {
        GeometryReader { geo in
            let spreads = PageSpreads(
                pages: item.pages, layout: item.arrangement,
                width: geo.size.width, height: geo.size.height)
            let groups = spreads.groups
            let current = spreads.index(containing: focus)
            if groups.indices.contains(current) {
                VStack(spacing: 8) {
                    TabView(
                        selection: Binding(
                            get: { current },
                            set: { index in
                                guard groups.indices.contains(index), index != current else { return }
                                focus = groups[index].first
                            }
                        )
                    ) {
                        ForEach(groups.indices, id: \.self) { index in
                            spread(groups[index])
                                .tag(index)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .accessibilityIdentifier("page-spread")
                    .sensoryFeedback(.selection, trigger: current) { old, new in
                        old != new && shelf.kit.haptics
                    }
                    controls(groups, current: current)
                }
            }
        }
    }

    @ViewBuilder private func spread(_ ids: [String]) -> some View {
        switch item {
        case .book:
            HStack(spacing: 2) {
                ForEach(ids, id: \.self) { id in
                    FramedPrint(shelf: shelf, id: id, frame: .none)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .padding(12)
            .background(theme.panel)
        case .exhibit(let show):
            ExhibitionWall(shelf: shelf, show: show, pages: ids)
        case .art, .collection:
            if let id = ids.first {
                FramedPrint(shelf: shelf, id: id, frame: .none)
                    .padding(16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(theme.panel)
            }
        }
    }

    private func controls(_ groups: [[String]], current: Int) -> some View {
        let visible = groups[current].compactMap { Artwork.page(id: $0) }.filter { shelf.catalog.permits($0) }
        return HStack(spacing: 8) {
            Button {
                turn(to: current - 1, groups: groups)
            } label: {
                Image(systemName: "chevron.backward").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Previous page").disabled(current == 0)
            VStack(spacing: 3) {
                if visible.count == 1 && !type.isAccessibilitySize {
                    Text(visible[0].title)
                        .font(.system(.headline, design: .serif))
                        .lineLimit(1)
                }
                Text("\(current + 1) of \(groups.count)")
                    .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            Button {
                turn(to: current + 1, groups: groups)
            } label: {
                Image(systemName: "chevron.forward").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Next page").disabled(current + 1 >= groups.count)
            .accessibilityIdentifier("viewer-next")
            if let paint, let page = visible.first {
                if visible.count == 1 {
                    Button {
                        paint(page)
                    } label: {
                        paintIcon
                    }
                    .accessibilityLabel("Color " + page.title)
                    .accessibilityIdentifier("viewer-color")
                } else {
                    Menu {
                        ForEach(visible) { page in Button(page.title) { paint(page) } }
                    } label: {
                        paintIcon
                    }
                    .accessibilityLabel("Choose a drawing to color")
                }
            }
        }
        .frame(maxWidth: 520)
        .padding(.horizontal, 12).padding(.bottom, 8)
    }

    private var paintIcon: some View {
        Image(systemName: "paintbrush")
            .font(.title3).frame(width: 44, height: 44)
            .controlSurface(Circle(), interactive: true)
    }

    private func turn(to position: Int, groups: [[String]]) {
        guard groups.indices.contains(position) else { return }
        withAnimation(reduced ? nil : GleamMotion.disclosure) { focus = groups[position].first }
    }
}
