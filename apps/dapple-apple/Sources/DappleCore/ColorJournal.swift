import Foundation

/// Keep the day a person chose, even after travel or a daylight-saving change.
/// The absolute creation time is stored separately for ordering entries.
struct LocalDay: Codable, Hashable, Sendable, Comparable, Identifiable {
    let year: Int
    let month: Int
    let day: Int
    var id: Self { self }

    static func calendar(zone: TimeZone = .autoupdatingCurrent) -> Calendar {
        var value = Calendar(identifier: .gregorian)
        value.locale = .autoupdatingCurrent
        value.timeZone = zone
        return value
    }

    init(_ date: Date = Date(), zone: TimeZone = .autoupdatingCurrent) {
        let parts = Self.calendar(zone: zone).dateComponents([.year, .month, .day], from: date)
        year = parts.year ?? 1970
        month = parts.month ?? 1
        day = parts.day ?? 1
    }

    var date: Date {
        Self.calendar().date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? .distantPast
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
}

struct CreativeDay: Codable, Equatable, Sendable {
    let day: LocalDay
    var pages: Set<String> = []
    var finished: Set<String> = []
}

struct JournalEntry: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var day = LocalDay()
    var created = Date()
    var mood = ""
    var colors: [UInt32] = []
    var pageID: String?
    var thoughts = ""

    var meaningful: Bool { mood.hasContent || thoughts.hasContent || pageID != nil || !colors.isEmpty }
    /// A mood suggests one pigment until someone chooses their own colors.
    /// Clearing it must never undo a hand-picked combination or the artwork.
    mutating func toggleMood(at index: Int) {
        let choice = Self.moods[index]
        let matching = Self.moods.first { $0.name == mood }
        let deselect = mood == choice.name
        if colors.isEmpty || matching.map({ colors == [$0.color] }) == true {
            colors = deselect ? [] : [choice.color]
        }
        mood = deselect ? "" : choice.name
    }

    static let colorLimit = 5
    mutating func togglePigment(_ color: UInt32) {
        if let index = colors.firstIndex(of: color) {
            colors.remove(at: index)
        } else if colors.count < Self.colorLimit && color <= 0xFF_FF_FF {
            colors.append(color)
        }
    }

    static let moods: [(name: String, color: UInt32)] = [
        ("Peaceful", 0x6BA899), ("Happy", 0xF4B545), ("Curious", 0x9592D5),
        ("Tired", 0x9A8790), ("Low", 0x557DAB), ("Restless", 0xD36651),
    ]
    static let pigments: [UInt32] = moods.map(\.color) + [0xE59DB2, 0x85995C, 0x6B5888, 0x3B4849]
}

/// A draft is separate from the saved version. A canceled edit never changes
/// history, even if the user switched away to color for a while.
struct JournalDraft: Identifiable, Codable, Sendable, Equatable {
    var id: UUID { value.id }
    let original: JournalEntry?
    var value: JournalEntry

    var needsDraft: Bool { value.meaningful && value != original }

    init(entry: JournalEntry? = nil, day: LocalDay = LocalDay()) {
        original = entry
        value = entry ?? JournalEntry(day: day)
    }
}

struct ColorJournal: Codable, Equatable, Sendable {
    enum Style: String, Codable, CaseIterable, Sendable {
        case classic = "Classic", orchard = "Orchard", lavender = "Twilight"
    }
    private(set) var style: Style = .classic
    private(set) var entries: [JournalEntry] = []
    private(set) var drafts: [JournalDraft] = []

    mutating func choose(_ new: Style, access: CreativeAccess) throws {
        if style != new && new != .classic { try access.require(.journal) }
        style = new
    }

    func entries(on day: LocalDay) -> [JournalEntry] { entries.filter { $0.day == day } }

    mutating func keep(_ draft: JournalDraft) throws {
        try check(draft)
        drafts.removeAll { $0.id == draft.id }
        drafts.insert(draft, at: 0)
    }

    mutating func discard(id: UUID) { drafts.removeAll { $0.id == id } }

    mutating func save(_ draft: JournalDraft) throws {
        try check(draft)
        try entries.replaceChecked(draft.value, old: draft.original)
        entries.sort { a, b in a.day == b.day ? a.created > b.created : a.day > b.day }
        discard(id: draft.id)
    }

    mutating func delete(_ item: JournalEntry) throws {
        try entries.removeChecked(item)
        discard(id: item.id)
    }

    private func check(_ draft: JournalDraft) throws {
        guard draft.value.meaningful else { throw CreativeError.emptyEntry }
        guard draft.value.colors.count <= JournalEntry.colorLimit, draft.value.colors.allSatisfy({ $0 <= 0xFFFFFF })
        else {
            throw CreativeError.invalid
        }
        guard entries.first(where: { $0.id == draft.id }) == draft.original else { throw CreativeError.changed }
    }
}

struct JournalAlbum: Equatable, Sendable {
    let entries: [JournalEntry]
    let activity: [CreativeDay]
    var days: Set<LocalDay> { Set(entries.map(\.day)).union(activity.map(\.day)) }
    var finished: Set<String> { Set(activity.flatMap(\.finished)) }
    var colors: [UInt32] { entries.flatMap(\.colors) }
    var pages: [String] {
        var seen = Set<String>()
        return (entries.compactMap(\.pageID) + activity.flatMap { $0.pages.sorted() })
            .filter { seen.insert($0).inserted }
    }

    init(journal: ColorJournal, shelf: CreativeShelf, year: Int, month: Int? = nil) {
        func includes(_ day: LocalDay) -> Bool { day.year == year && (month == nil || day.month == month) }
        entries = journal.entries.filter { includes($0.day) }
        activity = shelf.activity.filter { includes($0.day) }.sorted { $0.day > $1.day }
    }
}

struct JournalMonth: Equatable, Sendable {
    let dates: [LocalDay]
    let leadingBlanks: Int

    init(containing day: LocalDay, calendar: Calendar = LocalDay.calendar()) {
        let components = DateComponents(year: day.year, month: day.month, day: 1, hour: 12)
        let first = calendar.date(from: components) ?? day.date
        let weekdays = calendar.range(of: .day, in: .month, for: first) ?? (1..<2)
        leadingBlanks = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        dates = weekdays.compactMap {
            guard let value = calendar.date(byAdding: .day, value: $0 - 1, to: first) else { return nil }
            return LocalDay(value, zone: calendar.timeZone)
        }
    }
}
