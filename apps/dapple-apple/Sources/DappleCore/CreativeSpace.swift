import Foundation

/// Only new creative choices are metered. Existing books, styles, notes,
/// highlights and palettes stay readable, editable and removable on Free.
struct CreativeAccess: Equatable, Sendable {
    var premium = false
    static let freeBooks = 2
    static let freePalettes = 3

    enum Extra: String, Error, Sendable {
        case books = "More books", covers = "Custom covers", exhibition = "Exhibition design"
        case palettes = "More palettes", extraction = "Color extraction", harmony = "Color harmonies", export =
            "Book and exhibition export"
        case journal = "Journal styles", recap = "Illustrated recaps", shelving = "Spine finishes"
    }
    func require(_ extra: Extra) throws {
        if !premium { throw extra }
    }

    func check(_ book: ArtBook, replacing old: ArtBook?, count: Int) throws {
        if old == nil && count >= Self.freeBooks { try require(.books) }
        let design = book.cover, prior = old?.cover ?? CoverDesign()
        if (design.paper != .smooth && design.paper != prior.paper)
            || (design.typeface != .classic && design.typeface != prior.typeface)
            || (design.artworkID != nil && design.artworkID != prior.artworkID)
            || (design.ornament && !prior.ornament)
        {
            try require(.covers)
        }
    }
}

enum CreativeError: Error, Equatable {
    case invalid, changed, newerFormat, highlightLimit, emptyEntry
}

struct CoverDesign: Codable, Sendable, Equatable {
    enum Paper: String, Codable, CaseIterable, Sendable {
        case smooth = "Paper", linen = "Linen", marbled = "Marbled"
    }
    enum Typeface: String, Codable, CaseIterable, Sendable {
        case classic = "Serif", modern = "Modern", playful = "Rounded"
    }
    static let inks: [UInt32] = [0x365C54, 0xB05540, 0x4B517E, 0x844865, 0x935F22, 0x274D72, 0x342D32]
    var ink: UInt32 = 0x365C54
    var paper: Paper = .smooth
    var typeface: Typeface = .classic
    var ornament = false
    var artworkID: String?
}

struct ArtBook: Identifiable, Codable, Sendable, Equatable {
    var id = UUID()
    var title = ""
    // References the one canonical drawing. Moving or deleting a page here
    // never moves artwork or its undo history.
    var pages: [String] = []
    var cover = CoverDesign()
}

struct Exhibition: Identifiable, Codable, Sendable, Equatable {
    enum Frame: String, Codable, CaseIterable, Sendable {
        case none = "Unframed", oak = "Oak", charcoal = "Charcoal", gold = "Brass"
    }
    enum Wall: String, Codable, CaseIterable, Sendable {
        case gallery = "Chalk", dusk = "Ink", rose = "Rose", moss = "Sage"
    }
    enum Layout: String, Codable, CaseIterable, Sendable {
        case solo = "Solo", pair = "Pairs", salon = "Salon"
        var size: Int {
            switch self {
            case .solo: return 1
            case .pair: return 2
            case .salon: return 4
            }
        }
    }
    var id = UUID()
    var title = ""
    var pages: [String] = []
    var frame: Frame = .oak
    var wall: Wall = .gallery
    var layout: Layout = .pair
}

struct PersonalPalette: Identifiable, Codable, Sendable, Equatable {
    static let maximum = 7
    var id = UUID()
    var title = ""
    var colors: [UInt32] = []
}

struct CreativeShelf: Codable, Sendable, Equatable {
    enum Finish: String, Codable, CaseIterable, Sendable {
        case natural = "Natural", walnut = "Walnut", ash = "Silver ash"
    }

    static let highlightLimit = 4
    private(set) var books: [ArtBook] = []
    private(set) var highlights: [UUID] = []
    private(set) var finish: Finish = .natural
    private(set) var exhibitions: [Exhibition] = []
    private(set) var palettes: [PersonalPalette] = []
    private(set) var activity: [CreativeDay] = []
    var featured: [ArtBook] { highlights.compactMap { id in books.first { $0.id == id } } }

    // Never feature an unstarred personal book or populate the user's
    // archive with sample data. Each remaining slot opens a real collection.
    func studioBooks(in catalog: GalleryCatalog) -> [ShelfVolume] {
        let choices = featured.map(ShelfVolume.personal) + catalog.collections.map(ShelfVolume.collection)
        return Array(choices.prefix(Self.highlightLimit))
    }

    mutating func highlight(_ id: UUID, enabled: Bool) throws {
        guard books.contains(where: { $0.id == id }) else { throw CreativeError.changed }
        if enabled {
            guard !highlights.contains(id) else { return }
            guard highlights.count < Self.highlightLimit else { throw CreativeError.highlightLimit }
            highlights.append(id)
        } else {
            highlights.removeAll { $0 == id }
        }
    }

    mutating func replaceHighlight(_ old: UUID, with new: UUID) throws {
        guard let index = highlights.firstIndex(of: old), !highlights.contains(new),
            books.contains(where: { $0.id == new })
        else { throw CreativeError.changed }
        highlights[index] = new
    }

    mutating func moveBook(_ id: UUID, by offset: Int) throws {
        guard let index = books.firstIndex(where: { $0.id == id }), offset == 1 || offset == -1,
            books.indices.contains(index + offset)
        else { throw CreativeError.invalid }
        books.swapAt(index, index + offset)
    }

    mutating func choose(_ new: Finish, access: CreativeAccess) throws {
        if finish != new && new != .natural { try access.require(.shelving) }
        finish = new
    }

    mutating func save(_ book: ArtBook, replacing old: ArtBook?, access: CreativeAccess) throws {
        try Self.validatePages(book.pages, title: book.title)
        guard book.cover.ink <= 0xFFFFFF else { throw CreativeError.invalid }
        try access.check(book, replacing: old, count: books.count)
        try books.replaceChecked(book, old: old)
    }

    mutating func remove(_ book: ArtBook) throws {
        try books.removeChecked(book)
        highlights.removeAll { $0 == book.id }
    }

    mutating func save(_ show: Exhibition, replacing old: Exhibition?, access: CreativeAccess) throws {
        try Self.validatePages(show.pages, title: show.title)
        if old?.frame != show.frame || old?.layout != show.layout || old?.wall != show.wall {
            try access.require(.exhibition)
        }
        try exhibitions.replaceChecked(show, old: old)
    }

    mutating func remove(_ show: Exhibition) throws { try exhibitions.removeChecked(show) }

    mutating func save(
        _ palette: PersonalPalette, replacing old: PersonalPalette?, access: CreativeAccess,
        extracted: Bool = false, harmony: Bool = false
    ) throws {
        guard palette.title.hasContent, (1...PersonalPalette.maximum).contains(palette.colors.count),
            Set(palette.colors).count == palette.colors.count, palette.colors.allSatisfy({ $0 <= 0xFFFFFF })
        else { throw CreativeError.invalid }
        if extracted { try access.require(.extraction) }
        if harmony { try access.require(.harmony) }
        if old == nil && palettes.count >= CreativeAccess.freePalettes { try access.require(.palettes) }
        try palettes.replaceChecked(palette, old: old)
    }

    mutating func remove(_ palette: PersonalPalette) throws { try palettes.removeChecked(palette) }

    mutating func record(_ page: Artwork, before: PageSummary, after: PageSummary, day: LocalDay) {
        // Opening a file, browsing a starter or changing a preference is not a
        // creative event. Avoid inferring dates from legacy file timestamps.
        guard !after.needsReview, before.revision != after.revision else { return }
        let completed = after.finished && !before.finished
        guard completed || (after.personal && !after.finished) else { return }
        let index: Int
        if let existing = activity.lastIndex(where: { $0.day == day }) {
            index = existing
        } else {
            index = activity.count
            activity.append(CreativeDay(day: day))
        }
        activity[index].pages.insert(page.id)
        if completed { activity[index].finished.insert(page.id) }
    }

    private static func validatePages(_ pages: [String], title: String) throws {
        guard title.hasContent, !pages.isEmpty, Set(pages).count == pages.count, pages.allSatisfy(\.hasContent)
        else { throw CreativeError.invalid }
    }
}

enum ShelfVolume: Identifiable, Equatable {
    case personal(ArtBook)
    case collection(GallerySection)

    var id: String {
        switch self {
        case .personal(let book): return book.id.uuidString
        case .collection(let group): return group.id
        }
    }

    var title: String {
        switch self {
        case .personal(let book): return book.title
        case .collection(let group): return group.id
        }
    }
}

extension GalleryCatalog {
    /// Lead with four illustrated titles. Group only drawings the reader
    /// can open, in catalogue order, without changing their saved state.
    var collections: [GallerySection] {
        let covers: [Artwork] = [.bakeryNap, .flowerShop, .breadDay, .moonlitStory]
        let pages = available
        var seen = Set<String>()
        return (covers + pages).compactMap { cover in
            let title = cover.groupName
            guard seen.insert(title).inserted else { return nil }
            let members = pages.filter { $0.groupName == title }
            return members.isEmpty ? nil : GallerySection(id: title, pages: members)
        }
    }
}

extension String {
    var hasContent: Bool { !trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

extension Array where Element: Identifiable & Equatable {
    mutating func replaceChecked(_ item: Element, old: Element?) throws {
        let index = firstIndex(where: { $0.id == item.id })
        if let old {
            guard let index, self[index] == old else { throw CreativeError.changed }
            self[index] = item
        } else {
            guard index == nil else { throw CreativeError.changed }
            insert(item, at: 0)
        }
    }

    mutating func removeChecked(_ item: Element) throws {
        guard let index = firstIndex(of: item) else { throw CreativeError.changed }
        remove(at: index)
    }
}

/// Book binding depends on the device, never the orientation. Exhibitions
/// and exported sheets instead use the arrangement chosen for the artwork.
struct PageSpreads: Equatable, Sendable {
    let pages: [String]
    let size: Int

    init(pages: [String], bookOnPad: Bool) {
        self.pages = pages
        size = bookOnPad ? 2 : 1
    }

    init(pages: [String], layout: Exhibition.Layout) {
        self.pages = pages
        size = layout.size
    }

    var count: Int { (pages.count + size - 1) / size }
    // A center spine always needs two faces, even at the end of an odd
    // book. The blank is visual only and never appears in export or editing.
    var leafCount: Int { count * size }

    func leaves(at spread: Int) -> Range<Int> {
        guard (0..<count).contains(spread) else { return 0..<0 }
        let start = spread * size
        return start..<(start + size)
    }

    func page(at leaf: Int) -> String? {
        pages.indices.contains(leaf) ? pages[leaf] : nil
    }

    var groups: [[String]] {
        (0..<count).map { leaves(at: $0).compactMap(page(at:)) }
    }

    func index(containing page: String?) -> Int {
        guard let page, let position = pages.firstIndex(of: page) else { return 0 }
        return position / size
    }

    func paperSize(in viewport: CGSize) -> CGSize {
        let ratio = CGFloat(size) * 0.78
        let height = max(0, min(viewport.height, viewport.width / ratio))
        return CGSize(width: height * ratio, height: height)
    }

    func progress(at spread: Int) -> String {
        let range = leaves(at: spread)
        guard !range.isEmpty else { return "" }
        let first = range.lowerBound + 1, last = min(pages.count, range.upperBound)
        let numbers = first == last ? String(first) : "\(first)–\(last)"
        return "\(numbers) of \(pages.count)"
    }
}

/// Commit only the spread that actually landed. An interrupted page curl
/// may return to the original paper. Ignore extra input during a turn.
struct BookPosition: Equatable, Sendable {
    enum Turn: Equatable, Sendable { case idle, gesture, button(Int) }
    private(set) var index = 0
    private(set) var turn = Turn.idle

    func canTurn(_ step: Int, in book: PageSpreads) -> Bool {
        turn == .idle && (step == 1 || step == -1) && (0..<book.count).contains(index + step)
    }

    mutating func request(_ step: Int, in book: PageSpreads, animated: Bool) {
        guard canTurn(step, in: book) else { return }
        if animated {
            turn = .button(index + step)
        } else {
            index += step
        }
    }

    mutating func startGesture() {
        if turn == .idle { turn = .gesture }
    }

    mutating func settle(firstLeaf: Int?, in book: PageSpreads) {
        defer { turn = .idle }
        guard let firstLeaf, (0..<book.leafCount).contains(firstLeaf) else { return }
        index = firstLeaf / book.size
    }
}
