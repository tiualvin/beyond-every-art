import Foundation

struct PageSummary: Equatable, Sendable {
    var starter: Bool
    var marks: Int
    var history: Int
    var finished: Bool
    var updatedAt: TimeInterval
    var revision: UInt64
    var needsReview: Bool

    // History includes saved Redo even when the cursor is back at zero.
    // Starter colors alone are examples. Honor an explicit Finish on older books.
    var personal: Bool { history > 0 }
    var inStudio: Bool { personal || finished }
}

extension PageSummary {
    init(_ page: Artwork) {
        self.init(
            starter: page.initiallyColored, marks: 0, history: 0, finished: false,
            updatedAt: TimeInterval(page.starterOrder), revision: 0, needsReview: false)
    }
}

enum GalleryTab: String, CaseIterable, Identifiable {
    case home = "Home", library = "Library", studio = "Studio"
    var id: String { rawValue }
    var filters: [PageFilter] {
        switch self {
        case .home: return [.all, .cozy, .animals, .places]
        case .library: return [.allPages, .unstarted, .inProgress]
        case .studio: return []
        }
    }
}

enum PageFilter: String, Hashable {
    case all = "All", cozy = "Cozy", animals = "Animals", places = "Places"
    case allLevels = "All levels", easy = "Easy", medium = "Medium", hard = "Hard"
    case allPages = "All pages", unstarted = "Unstarted", inProgress = "In progress"
    case finished = "Finished", collections = "Collections"
    static let levels: [PageFilter] = [.allLevels, .easy, .medium, .hard]

    func includes(_ page: Artwork, status: PageSummary) -> Bool {
        switch self {
        case .all, .allPages, .allLevels: return true
        case .cozy:
            return page.category == "Cozy" || page.category == "Still life" || page.keywords.contains("cozy")
        case .animals: return page.category == "Animals" || page.keywords.contains("animals")
        case .places: return page.category == "Places" || page.category == "Botanicals"
        case .easy, .medium, .hard: return page.difficulty.rawValue == rawValue
        case .unstarted: return !status.inStudio
        case .inProgress: return status.personal && !status.finished
        case .finished: return status.finished
        case .collections: return status.inStudio
        }
    }
}

enum GallerySort: String, CaseIterable { case recent = "Recent", oldest = "Oldest", title = "A–Z" }

struct GallerySelection: Equatable {
    var tab: GalleryTab = .home
    var filter: PageFilter = .all
    var sort: GallerySort = .recent
    var query = ""
    private(set) var projects = false
    private(set) var searching = false

    static func search(subject: PageFilter = .all) -> Self {
        var selection = GallerySelection()
        selection.searching = true
        selection.chooseSubject(subject)
        return selection
    }

    var savedOnly: Bool { tab == .library && !projects }
    static let projectFilters: [PageFilter] = [.inProgress, .finished, .collections]
    private(set) var lastSubject: PageFilter = .all
    private(set) var lastLevel: PageFilter = .allLevels

    var byLevel: Bool { PageFilter.levels.contains(filter) }
    var choices: [PageFilter] { projects ? Self.projectFilters : (byLevel ? PageFilter.levels : tab.filters) }
    var hasQuery: Bool { !terms.isEmpty }
    var isHome: Bool { tab == .home && !searching }

    mutating func select(_ next: GalleryTab) {
        self = GallerySelection(tab: next, filter: next.filters.first ?? .all)
    }

    mutating func selectProjects(_ enabled: Bool = true) {
        select(.library)
        projects = enabled
        filter = enabled ? .inProgress : .allPages
    }

    // These are two views of the same row. Keep their selections local to
    // this browsing session.
    mutating func toggleLevels() {
        guard tab == .home else { return }
        if byLevel {
            chooseSubject(lastSubject)
        } else {
            lastSubject = filter
            filter = lastLevel
        }
    }

    // The Themes menu can leave the level row just like the inline button.
    mutating func chooseSubject(_ subject: PageFilter) {
        guard tab == .home, tab.filters.contains(subject) else { return }
        if byLevel { lastLevel = filter }
        filter = subject
    }

    mutating func resetSearch() {
        query = ""
        filter = choices.first ?? .all
        lastSubject = .all
        lastLevel = .allLevels
    }

    mutating func showAllMatches() {
        guard searching else { return }
        filter = byLevel ? .allLevels : .all
    }

    private var terms: [String] { DrawingSearch.words(query) }

    func pages(from catalog: GalleryCatalog) -> [Artwork] {
        guard tab != .studio else { return [] }
        let terms = terms
        let pins = catalog.kit.favorites
        let candidates = searching ? catalog.discoverable : catalog.available
        let pages = candidates.filter { page in
            guard !savedOnly || pins.contains(page.id),
                filter.includes(page, status: catalog[page])
            else { return false }
            guard !terms.isEmpty else { return true }
            return DrawingSearch.index[page.id]?.matches(terms) == true
        }
        if tab == .home {
            // Prefer the title, then the scene description, then incidental
            // details such as a few flowers in the corner of a window.
            // Both sorts are stable, so each level retains relevance order.
            let ranked =
                terms.isEmpty
                ? pages
                : pages.sorted {
                    DrawingSearch.relevance($0, terms) > DrawingSearch.relevance($1, terms)
                }
            return byLevel ? ranked.sorted { $0.difficulty.order < $1.difficulty.order } : ranked
        }
        func order(_ page: Artwork) -> Double {
            if savedOnly { return -Double(pins.firstIndex(of: page.id) ?? pins.count) }
            return catalog[page].updatedAt
        }
        return pages.sorted {
            switch sort {
            case .title: return $0.title.localizedStandardCompare($1.title) == .orderedAscending
            case .recent: return order($0) > order($1)
            case .oldest: return order($0) < order($1)
            }
        }
    }

    func sections(_ pages: [Artwork]) -> [GallerySection] {
        var groups: [GallerySection] = []
        for page in pages {
            let key = byLevel ? page.difficulty.rawValue : (filter == .collections ? page.groupName : "")
            if let existing = groups.firstIndex(where: { $0.id == key }) {
                groups[existing].pages.append(page)
            } else {
                groups.append(GallerySection(id: key, pages: [page]))
            }
        }
        return groups
    }
}

/// The fixed catalogue is indexed once. A query can span a title, a
/// collection and a subject, including punctuation and accented spelling.
private struct DrawingSearch: Sendable {
    let title: [String]
    let scene: [String]
    let words: [String]

    static let index = Dictionary(
        uniqueKeysWithValues: Artwork.all.map { page in
            let fields =
                [
                    page.title, page.artistCredit, page.groupName, page.category, page.description,
                    page.difficulty.rawValue,
                ] + page.keywords
            let entry = DrawingSearch(
                title: words(page.title), scene: words(page.description),
                words: words(fields.joined(separator: " ")))
            return (page.id, entry)
        })

    static func words(_ text: String) -> [String] {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
            .filter { $0 != "’" && $0 != "'" }
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
    }

    private static func matches(_ query: String, in words: [String]) -> Bool {
        words.contains { $0.hasPrefix(query) || (query.count > 3 && query == $0 + "s") }
    }

    func matches(_ terms: [String]) -> Bool {
        terms.allSatisfy { Self.matches($0, in: words) }
    }

    static func relevance(_ page: Artwork, _ terms: [String]) -> (title: Int, scene: Int) {
        guard let entry = index[page.id] else { return (0, 0) }
        return (
            terms.filter { matches($0, in: entry.title) }.count,
            terms.filter { matches($0, in: entry.scene) }.count
        )
    }
}

struct GallerySection: Identifiable, Equatable {
    let id: String
    var pages: [Artwork]
}

struct GalleryCatalog: Sendable {
    var kit = BrushKit()
    var status: [String: PageSummary] = [:]
    var unlocked = Set<Reward>()
    var access = CreativeAccess()
    var available: [Artwork] { Artwork.all.filter { permits($0) } }

    /// Search can preview the same two Premium prints as Home. Reward
    /// drawings remain exclusive to the daily offer until actually earned.
    var discoverable: [Artwork] { Artwork.all.filter { searchAccess(for: $0) != nil } }

    enum SearchAccess: String, Sendable {
        case free = "Free"
        case unlocked = "Unlocked"
        case premium = "Premium"
        case locked = "Premium, locked"

        var symbol: String {
            switch self {
            case .free: return "lock.open"
            case .unlocked: return "checkmark.seal"
            case .premium: return "crown.fill"
            case .locked: return "lock.fill"
            }
        }
    }

    func searchAccess(for page: Artwork) -> SearchAccess? {
        switch page.access {
        case .free: return .free
        case .rewarded: return permits(page) ? .unlocked : nil
        case .premium: return permits(page) ? .premium : .locked
        }
    }

    subscript(page: Artwork) -> PageSummary {
        get { status[page.id] ?? PageSummary(page) }
        set { status[page.id] = newValue }
    }

    /// Only real, resumable work belongs in Continue. A saved Redo counts,
    /// while an example, a cleared page and an unreviewed recovery do not.
    var feature: Artwork? {
        available.filter {
            let status = self[$0]
            return status.personal && !status.finished && !status.needsReview
        }.max { self[$0].updatedAt < self[$1].updatedAt }
    }

    /// Studio and the Journal use one link. Suggest today's free page only
    /// for an unlinked entry, never in place of an unavailable drawing.
    func journalDrawing(for entry: JournalEntry?, daily: Artwork) -> Artwork? {
        let id = entry?.pageID ?? daily.id
        guard let page = Artwork.page(id: id), permits(page) else { return nil }
        return page
    }

    /// These are suggestions only. A quick mood entry never acquires an
    /// artwork ID until the person explicitly picks or colors a drawing.
    func journalSuggestions(daily: Artwork) -> [Artwork] {
        let eligible = available.filter { !self[$0].needsReview }
        let recent = eligible.filter { self[$0].inStudio }
            .sorted { self[$0].updatedAt > self[$1].updatedAt }
        let favorites = eligible.filter { kit.favorites.contains($0.id) }
        var seen = Set<String>()
        let picks = eligible.filter { $0 == daily } + recent + favorites + eligible
        return Array(picks.filter { seen.insert($0.id).inserted }.prefix(6))
    }

    func permits(_ page: Artwork) -> Bool { page.access.permits(access, earned: unlocked.contains) }
    func permits(_ theme: Appearance) -> Bool { !theme.needsUnlock || unlocked.contains(.dawnAndDusk) }
}

enum DailyPage {
    static let rotation: [Artwork] = [
        .gardenAnemones, .hillsideCottages, .oliveGrove, .teaForTwo, .lunaMoth, .coastalWalk,
    ]
    static func page(on date: Date, zone: TimeZone = .current) -> Artwork {
        // Use the local civil day. Daylight-saving transitions cannot skip
        // or repeat a page. This never creates a second copy of the drawing.
        var local = Calendar(identifier: .gregorian)
        local.timeZone = zone
        let parts = local.dateComponents([.year, .month, .day], from: date)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0) ?? zone
        let day = Int(floor((utc.date(from: parts) ?? date).timeIntervalSince1970 / 86_400))
        let count = rotation.count
        return rotation[((day % count) + count) % count]
    }
}
