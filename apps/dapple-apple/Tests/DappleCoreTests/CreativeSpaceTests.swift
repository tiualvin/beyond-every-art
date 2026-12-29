import Foundation
import XCTest
#if SWIFT_PACKAGE
    @testable import DappleCore
#else
    @testable import Dapple
#endif

final class CreativeSpaceTests: XCTestCase {
    private let free = CreativeAccess()
    private let plus = CreativeAccess(premium: true)
    func testTodayHonorsTheLinkedDrawingAndNeverSubstitutesALockedOrMissingPage() {
        var catalog = GalleryCatalog()
        let daily = Artwork.gardenAnemones
        var entry = JournalEntry()
        XCTAssertEqual(catalog.journalDrawing(for: nil, daily: daily), daily)
        XCTAssertEqual(catalog.journalDrawing(for: entry, daily: daily), daily)
        entry.pageID = Artwork.bakeryNap.id
        XCTAssertEqual(catalog.journalDrawing(for: entry, daily: daily), .bakeryNap)
        entry.pageID = "unavailable"
        XCTAssertNil(catalog.journalDrawing(for: entry, daily: daily))
        entry.pageID = Artwork.moonriseCove.id
        XCTAssertNil(catalog.journalDrawing(for: entry, daily: daily))
        catalog.unlocked.insert(.moonriseCove)
        XCTAssertEqual(catalog.journalDrawing(for: entry, daily: daily), .moonriseCove)
    }

    private func volume(_ name: String) -> ArtBook {
        ArtBook(title: name, pages: [Artwork.windowSeat.id, Artwork.bakeryNap.id])
    }

    private func temp() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        return directory
    }

    func testLibraryIncludesUnpinnedRedoOnlyAndFinishedSeparatelyWithoutChangingPins() {
        var catalog = GalleryCatalog()
        catalog.kit.favorites = [Artwork.windowSeat.id]
        catalog[.gardenAnemones].history = 1
        catalog[.bakeryNap].finished = true
        var selection = GallerySelection()
        XCTAssertEqual(selection.tab, .home)
        XCTAssertEqual(GalleryTab.allCases.map(\.rawValue), ["Home", "Library", "Studio"])
        selection.select(.library)
        XCTAssertEqual(selection.pages(from: catalog), [.windowSeat])
        selection.filter = .inProgress
        XCTAssertEqual(selection.pages(from: catalog), [])
        selection.selectProjects()
        XCTAssertEqual(selection.pages(from: catalog), [.gardenAnemones])
        selection.filter = .finished
        XCTAssertEqual(selection.pages(from: catalog), [.bakeryNap])
        selection.filter = .collections
        XCTAssertEqual(Set(selection.pages(from: catalog)), [.gardenAnemones, .bakeryNap])
        selection.select(.studio)
        XCTAssertTrue(selection.pages(from: catalog).isEmpty)
        selection.select(.library)
        XCTAssertEqual(selection.pages(from: catalog), [.windowSeat])
        catalog.kit.favorites = []
        XCTAssertTrue(selection.pages(from: catalog).isEmpty)
    }

    func testShelfLimitsHighlightOrderAndNoAccessLossWhenPremiumEnds() throws {
        var shelf = CreativeShelf()
        let books = (1...4).map { volume("Book \($0)") }
        try shelf.save(books[0], replacing: nil, access: free)
        try shelf.save(books[1], replacing: nil, access: free)
        XCTAssertThrowsError(try shelf.save(books[2], replacing: nil, access: free)) {
            XCTAssertEqual($0 as? CreativeAccess.Extra, .books)
        }
        for book in books.suffix(2) { try shelf.save(book, replacing: nil, access: plus) }
        for i in [2, 0, 3] { try shelf.highlight(books[i].id, enabled: true) }
        XCTAssertEqual(shelf.featured, [books[2], books[0], books[3]])
        try shelf.highlight(books[1].id, enabled: true)
        XCTAssertEqual(shelf.featured, [books[2], books[0], books[3], books[1]])
        let fifth = volume("Another book")
        try shelf.save(fifth, replacing: nil, access: plus)
        XCTAssertThrowsError(try shelf.highlight(fifth.id, enabled: true)) { error in
            XCTAssertEqual(error as? CreativeError, .highlightLimit)
        }
        try shelf.remove(fifth)
        try shelf.highlight(books[1].id, enabled: false)
        try shelf.highlight(books[2].id, enabled: true)
        try shelf.replaceHighlight(books[0].id, with: books[1].id)
        XCTAssertEqual(shelf.featured, [books[2], books[1], books[3]])
        try shelf.replaceHighlight(books[1].id, with: books[0].id)
        XCTAssertThrowsError(try shelf.replaceHighlight(books[2].id, with: books[3].id))
        try shelf.moveBook(books[2].id, by: -1)
        XCTAssertEqual(shelf.books.first, books[2])
        XCTAssertThrowsError(try shelf.moveBook(books[2].id, by: -1))
        var custom = books[2]
        custom.cover.paper = .linen
        custom.cover.artworkID = custom.pages[1]
        XCTAssertThrowsError(try shelf.save(custom, replacing: books[2], access: free))
        try shelf.save(custom, replacing: books[2], access: plus)
        var edited = custom
        edited.title = "Before bed"
        edited.pages.reverse()
        try shelf.save(edited, replacing: custom, access: free)
        XCTAssertEqual(shelf.featured.first, edited)
        XCTAssertThrowsError(try shelf.remove(custom))
        try shelf.remove(edited)
        XCTAssertEqual(shelf.featured, [books[0], books[3]])
        XCTAssertEqual(shelf.books.count, 3)
        XCTAssertThrowsError(try shelf.save(ArtBook(title: " ", pages: ["a"]), replacing: nil, access: plus))
        XCTAssertThrowsError(try shelf.save(ArtBook(title: "A", pages: ["a", "a"]), replacing: nil, access: plus))
    }

    func testPaletteAndExhibitionPreviewAndExistingEdits() throws {
        var shelf = CreativeShelf()
        let colors: [UInt32] = [0xFFAA12, 0xF39D4A]
        for i in 1...CreativeAccess.freePalettes {
            try shelf.save(PersonalPalette(title: "Set \(i)", colors: colors), replacing: nil, access: free)
        }
        let extra = PersonalPalette(title: "Saffron", colors: colors)
        XCTAssertThrowsError(try shelf.save(extra, replacing: nil, access: free))
        try shelf.save(extra, replacing: nil, access: plus, extracted: true)
        var revised = extra
        revised.colors.reverse()
        try shelf.save(revised, replacing: extra, access: free)
        XCTAssertThrowsError(try shelf.save(revised, replacing: revised, access: free, extracted: true))
        XCTAssertEqual(shelf.palettes.first, revised)
        XCTAssertThrowsError(
            try shelf.save(PersonalPalette(title: "Bad", colors: [.max]), replacing: nil, access: plus))
        try shelf.remove(revised)

        let show = Exhibition(title: "Still life", pages: [Artwork.breadDay.id])
        XCTAssertThrowsError(try shelf.save(show, replacing: nil, access: free))
        try shelf.save(show, replacing: nil, access: plus)
        var updated = show
        updated.title = "Sunday"
        try shelf.save(updated, replacing: show, access: free)
        updated.frame = .gold
        XCTAssertThrowsError(try shelf.save(updated, replacing: shelf.exhibitions.first, access: free))
        try shelf.remove(XCTUnwrap(shelf.exhibitions.first))
        XCTAssertTrue(shelf.exhibitions.isEmpty)
        XCTAssertThrowsError(try shelf.choose(.walnut, access: free))
        try shelf.choose(.ash, access: plus)
        try shelf.choose(.natural, access: free)
    }

    func testOneTapMoodOrColorSavesOnlyAnExplicitEntry() throws {
        let disk = CreativeFiles(root: try temp()).journal
        var mood = JournalDraft()
        XCTAssertFalse(mood.needsDraft)
        XCTAssertFalse(mood.value.meaningful)
        mood.value.toggleMood(at: 1)
        XCTAssertEqual(mood.value.mood, "Happy")
        XCTAssertEqual(mood.value.colors, [JournalEntry.moods[1].color])
        XCTAssertTrue(mood.needsDraft)
        XCTAssertNil(mood.value.pageID)
        try disk.update { try $0.keep(mood) }
        XCTAssertTrue(try disk.load().value.entries.isEmpty)
        try disk.update { try $0.save(mood) }
        let saved = try disk.load().value
        XCTAssertEqual(saved.entries, [mood.value])
        XCTAssertTrue(saved.drafts.isEmpty)
        XCTAssertFalse(JournalDraft(entry: saved.entries[0]).needsDraft)
        XCTAssertThrowsError(try disk.update { try $0.save(mood) })

        var color = JournalDraft()
        color.value.togglePigment(0x0088AA)
        XCTAssertTrue(color.value.meaningful)
        XCTAssertNil(color.value.pageID)
        XCTAssertTrue(color.value.mood.isEmpty)
        try disk.update { try $0.save(color) }
        XCTAssertEqual(Set(try disk.load().value.entries.map(\.id)), [mood.id, color.id])
        color.value.togglePigment(0x0088AA)
        XCTAssertFalse(color.needsDraft)
    }

    func testJournalPigmentSuggestionsYieldToPersonalChoices() {
        var entry = JournalEntry()
        entry.toggleMood(at: 1)
        entry.toggleMood(at: 2)
        XCTAssertEqual(entry.colors, [JournalEntry.moods[2].color])
        entry.toggleMood(at: 2)
        XCTAssertFalse(entry.meaningful)
        entry.togglePigment(.max)
        XCTAssertTrue(entry.colors.isEmpty)
        entry.pageID = Artwork.pondPals.id
        entry.thoughts = "A note"
        let choices = JournalEntry.pigments
        for color in choices { entry.togglePigment(color) }
        XCTAssertEqual(entry.colors, Array(choices.prefix(5)))
        entry.toggleMood(at: 4)
        entry.toggleMood(at: 4)
        XCTAssertEqual(entry.colors, Array(choices.prefix(5)))
        entry.togglePigment(choices[1])
        entry.togglePigment(choices[6])
        XCTAssertEqual(entry.colors, [choices[0], choices[2], choices[3], choices[4], choices[6]])
        XCTAssertEqual(entry.pageID, Artwork.pondPals.id)
        XCTAssertEqual(entry.thoughts, "A note")
    }

    func testQuickArtworkSkipsDuplicatesLockedAndUnreviewedPages() {
        var catalog = GalleryCatalog()
        let daily = Artwork.gardenAnemones
        catalog[.breadDay].history = 1
        catalog[.breadDay].updatedAt = 700
        catalog[.pondPals].finished = true
        catalog[.pondPals].updatedAt = 650
        catalog[.bakeryNap].needsReview = true
        catalog[.moonriseCove].updatedAt = 900
        catalog[.moonriseCove].history = 1
        let choices = catalog.journalSuggestions(daily: daily)
        XCTAssertEqual(choices.count, 6)
        XCTAssertEqual(Set(choices).count, choices.count)
        XCTAssertEqual(Array(choices.prefix(3)), [daily, .breadDay, .pondPals])
        XCTAssertFalse(choices.contains(.bakeryNap))
        XCTAssertFalse(choices.contains(.moonriseCove))
        catalog.unlocked.insert(.moonriseCove)
        XCTAssertEqual(catalog.journalSuggestions(daily: daily)[1], .moonriseCove)
    }

    func testPrivateDraftRoundTripEditCancelAndDelete() throws {
        let root = try temp()
        let files = CreativeFiles(root: root)
        let revisions = try files.journal.load()
        XCTAssertEqual(revisions.revision, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: files.journal.url.path))
        var draft = JournalDraft()
        XCTAssertThrowsError(try files.journal.update { try $0.save(draft) })
        draft.value.mood = "Ready"
        draft.value.colors = [0x66ABAB, 0xF7E0C1]
        draft.value.thoughts = "A private thought"
        draft.value.pageID = Artwork.windowSeat.id
        try files.journal.update { try $0.keep(draft) }
        let restored = try CreativeFiles(root: root).journal.load().value
        XCTAssertEqual(restored.drafts, [draft])
        XCTAssertEqual(restored.entries.count, 0)
        try files.journal.update { try $0.save(draft) }
        let entry = draft.value
        var edit = JournalDraft(entry: entry)
        edit.value.thoughts = "Changed"
        try files.journal.update { try $0.keep(edit) }
        XCTAssertEqual(try files.journal.load().value.entries.first, entry)
        try files.journal.update { $0.discard(id: edit.id) }
        XCTAssertEqual(try files.journal.load().value.entries.first, entry)
        try files.journal.update { try $0.save(edit) }
        XCTAssertThrowsError(try files.journal.update { try $0.save(edit) })
        XCTAssertThrowsError(try files.journal.update { try $0.delete(entry) })
        XCTAssertEqual(try files.journal.load().value.entries, [edit.value])
        try files.journal.update { try $0.delete(edit.value) }
        XCTAssertEqual(try files.journal.load().value, ColorJournal())
        XCTAssertFalse(FileManager.default.fileExists(atPath: files.shelf.url.path))
    }

    func testMultipleEntriesLocalDatesAndAccurateAlbums() throws {
        var journal = ColorJournal()
        var shelf = CreativeShelf()
        let moment = Date(timeIntervalSince1970: 1_735_689_600)
        let here = LocalDay(moment, zone: try XCTUnwrap(TimeZone(secondsFromGMT: 3600)))
        let there = LocalDay(moment, zone: try XCTUnwrap(TimeZone(secondsFromGMT: -3600)))
        XCTAssertEqual(here.year, 2025)
        XCTAssertEqual(there.year, 2024)
        var draft = JournalDraft(day: here)
        draft.value.colors = [0xADD00D]
        draft.value.created = moment
        try journal.save(draft)
        var later = JournalDraft(day: here)
        later.value.thoughts = "Thoughts only"
        later.value.created = moment.addingTimeInterval(10)
        try journal.save(later)
        var old = JournalDraft(day: there)
        old.value.mood = "Calm"
        try journal.save(old)
        XCTAssertEqual(journal.entries(on: here), [later.value, draft.value])
        XCTAssertEqual(journal.entries.last, old.value)
        let starter = PageSummary(.bakeryNap)
        var active = starter
        active.history = 1
        active.revision = 1
        var completed = active
        completed.finished = true
        completed.revision = 2
        shelf.record(.bakeryNap, before: starter, after: starter, day: there)
        XCTAssertTrue(shelf.activity.isEmpty)
        shelf.record(.bakeryNap, before: starter, after: active, day: here)
        shelf.record(.bakeryNap, before: active, after: completed, day: here)
        XCTAssertEqual(shelf.activity.count, 1)
        let year = JournalAlbum(journal: journal, shelf: shelf, year: 2025)
        XCTAssertEqual(year.days, [here])
        XCTAssertEqual(year.pages, [Artwork.bakeryNap.id])
        XCTAssertEqual(year.finished, [Artwork.bakeryNap.id])
        XCTAssertEqual(year.colors, draft.value.colors)
        XCTAssertTrue(JournalAlbum(journal: journal, shelf: shelf, year: 2025, month: 2).days.isEmpty)
        XCTAssertEqual(JournalAlbum(journal: journal, shelf: shelf, year: 2024).entries, [old.value])
    }

    func testNewerCorruptAndStaleFilesAreNotOverwrittenOrMixedWithArt() throws {
        let root = try temp()
        let files = CreativeFiles(root: root)
        let marker = Data("untouched".utf8)
        let legacy = root.appendingPathComponent("tools-v1.json")
        let folder = root.appendingPathComponent(Artwork.bakeryNap.id)
        let drawing = folder.appendingPathComponent("page.json")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try marker.write(to: legacy)
        try marker.write(to: drawing)
        let book = volume("Autumn")
        try files.shelf.update(expected: 0) { try $0.save(book, replacing: nil, access: free) }
        XCTAssertThrowsError(try files.shelf.update(expected: 0) { try $0.remove(book) })
        XCTAssertEqual(try files.shelf.load().value.books, [book])
        try files.shelf.update { try $0.remove(book) }
        for invalid in [Data(#"{"version":999}"#.utf8), Data([0xFF])] {
            try invalid.write(to: files.shelf.url)
            XCTAssertThrowsError(try files.shelf.load())
            XCTAssertThrowsError(try files.shelf.update { try $0.save(book, replacing: nil, access: free) })
            XCTAssertEqual(try Data(contentsOf: files.shelf.url), invalid)
        }
        var note = JournalDraft()
        note.value.thoughts = "Private"
        try files.journal.update { try $0.save(note) }
        XCTAssertEqual(try files.journal.load().value.entries, [note.value])
        XCTAssertEqual(try Data(contentsOf: drawing), marker)
        XCTAssertEqual(try Data(contentsOf: legacy), marker)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["page.json"])
    }

    func testCalendarObeysLocalWeekStartLeapDayAndDST() throws {
        var calendar = LocalDay.calendar(zone: try XCTUnwrap(TimeZone(identifier: "America/New_York")))
        calendar.firstWeekday = 2
        let leap = try XCTUnwrap(calendar.date(from: DateComponents(year: 2024, month: 2, day: 9, hour: 10)))
        let february = JournalMonth(containing: LocalDay(leap, zone: calendar.timeZone), calendar: calendar)
        XCTAssertEqual(february.leadingBlanks, 3)
        XCTAssertEqual(february.dates.map(\.day), Array(1...29))
        let next = try XCTUnwrap(calendar.date(byAdding: .month, value: 1, to: leap))
        calendar.firstWeekday = 1
        let march = JournalMonth(containing: LocalDay(next, zone: calendar.timeZone), calendar: calendar)
        XCTAssertEqual(march.leadingBlanks, 5)
        XCTAssertEqual(march.dates.map(\.day), Array(1...31))
        XCTAssertEqual(Set(march.dates).count, 31)
    }

    func testEveryPageKeptInOrderAcrossSpreadsLayoutsAndRotation() {
        for count in 0...Artwork.all.count {
            let ids = Artwork.all.prefix(count).map(\.id)
            for pad in [false, true] {
                let book = PageSpreads(pages: ids, bookOnPad: pad)
                XCTAssertEqual(book.size, pad ? 2 : 1)
                XCTAssertEqual(book.groups.flatMap { $0 }, ids)
                XCTAssertEqual(book.count, pad ? (count + 1) / 2 : count)
                XCTAssertEqual(book.leafCount, count + (pad ? count % 2 : 0))
                XCTAssertTrue(book.leaves(at: -1).isEmpty)
                XCTAssertTrue(book.leaves(at: book.count).isEmpty)
                XCTAssertNil(book.page(at: -1))
                XCTAssertNil(book.page(at: count))
                for id in ids {
                    XCTAssertTrue(book.groups[book.index(containing: id)].contains(id))
                }
                for index in 0..<book.count {
                    let leaves = book.leaves(at: index)
                    XCTAssertEqual(leaves.count, pad ? 2 : 1)
                    XCTAssertEqual(leaves.compactMap(book.page(at:)), book.groups[index])
                }
                for (width, height): (CGFloat, CGFloat) in [
                    (320, 480), (390, 726), (800, 290), (834, 1100), (1194, 764), (350, 850),
                ] {
                    let size = book.paperSize(in: CGSize(width: width, height: height))
                    XCTAssertLessThanOrEqual(size.width, width + 0.001)
                    XCTAssertLessThanOrEqual(size.height, height + 0.001)
                    XCTAssertEqual(size.width / CGFloat(book.size) / size.height, 0.78, accuracy: 0.001)
                }
            }
            for layout in Exhibition.Layout.allCases {
                let result = PageSpreads(pages: ids, layout: layout)
                XCTAssertEqual(result.groups.flatMap { $0 }, ids)
                XCTAssertTrue(result.groups.allSatisfy { !$0.isEmpty && $0.count <= layout.size })
                for id in ids {
                    XCTAssertTrue(result.groups[result.index(containing: id)].contains(id))
                }
            }
        }
    }

    func testInteractiveAndButtonTurnsIgnoreRepeatsAndRecoverAfterCancellation() {
        for pad in [false, true] {
            let book = PageSpreads(pages: ["a", "b", "c", "d", "e"], bookOnPad: pad)
            var position = BookPosition()
            XCTAssertFalse(position.canTurn(-1, in: book))
            XCTAssertFalse(position.canTurn(2, in: book))
            XCTAssertEqual(book.progress(at: 0), pad ? "1–2 of 5" : "1 of 5")
            position.startGesture()
            position.request(1, in: book, animated: true)
            XCTAssertEqual(position.turn, .gesture)
            position.settle(firstLeaf: 0, in: book)
            XCTAssertEqual(position.index, 0)
            position.startGesture()
            position.settle(firstLeaf: book.size, in: book)
            XCTAssertEqual(position.index, 1)
            position.request(1, in: book, animated: true)
            position.request(-1, in: book, animated: true)
            XCTAssertEqual(position.turn, .button(2))
            XCTAssertEqual(position.index, 1)
            position.settle(firstLeaf: nil, in: book)
            XCTAssertEqual(position.index, 1)
            for target in 2..<book.count {
                position.request(1, in: book, animated: true)
                XCTAssertEqual(position.turn, .button(target))
                position.settle(firstLeaf: target * book.size, in: book)
                XCTAssertEqual(position.index, target)
                XCTAssertEqual(position.turn, .idle)
            }
            XCTAssertEqual(book.progress(at: position.index), "5 of 5")
            XCTAssertFalse(position.canTurn(1, in: book))
            XCTAssertEqual(book.leaves(at: position.index).compactMap(book.page(at:)), ["e"])
            position.settle(firstLeaf: book.leafCount, in: book)
            XCTAssertEqual(position.index, book.count - 1)
            for target in (0..<(book.count - 1)).reversed() {
                position.request(-1, in: book, animated: false)
                XCTAssertEqual(position.index, target)
                XCTAssertEqual(position.turn, .idle)
            }
            XCTAssertFalse(position.canTurn(-1, in: book))
            let empty = PageSpreads(pages: [], bookOnPad: pad)
            XCTAssertFalse(position.canTurn(1, in: empty))
            XCTAssertEqual(empty.progress(at: 0), "")
        }
    }

    func testColorSampleAvoidsPaperOutlinesAndNearDuplicates() throws {
        let paper: [UInt32] = [0xFFFFFF, 0xFFFBF2, 0x1C1D1D, 0x000000]
        XCTAssertTrue(PaletteWorkshop.extract(paper).isEmpty)
        let marks: [UInt32] = [0xFC4444, 0xFC4444, 0xFC4444, 0xFD4444, 0xFE3333, 0x3588FE, 0x3588FE]
        let sampled = PaletteWorkshop.extract(paper + marks)
        XCTAssertEqual(sampled, [0xFC4444, 0x3588FE])
        XCTAssertEqual(sampled, PaletteWorkshop.extract((paper + marks).reversed()))
        for base: UInt32 in [0, 0xFF0000, 0x667744, 0xFFFFFF, 0x000100, 0x0504E0] {
            for complementary in [true, false] {
                let colors = PaletteWorkshop.harmony(from: base, complementary: complementary)
                XCTAssertEqual(colors.first, base)
                XCTAssertEqual(Set(colors).count, colors.count)
                XCTAssertLessThanOrEqual(colors.count, PersonalPalette.maximum)
                XCTAssertTrue(colors.allSatisfy { $0 <= 0xFFFFFF })
            }
        }
        var shelf = CreativeShelf()
        XCTAssertThrowsError(
            try shelf.save(
                PersonalPalette(title: "Mix", colors: sampled), replacing: nil,
                access: free, harmony: true))
    }

    func testConcurrentIndependentTransactionsSerializeAndReopen() throws {
        let files = CreativeFiles(root: try temp())
        let values = (0..<25).map { volume("Book \($0)") }
        let access = plus
        DispatchQueue.concurrentPerform(iterations: values.count) { index in
            _ = try? files.shelf.update { try $0.save(values[index], replacing: nil, access: access) }
        }
        let snapshot = try files.shelf.load()
        XCTAssertEqual(snapshot.revision, UInt64(values.count))
        XCTAssertEqual(Set(snapshot.value.books.map(\.id)), Set(values.map(\.id)))
    }

    func testFourCoversAreRealCollectionsOrExplicitHighlights() throws {
        var catalog = GalleryCatalog()
        var shelf = CreativeShelf()
        let titles = ["Little Companions", "In Bloom", "Small Rituals", "After Hours"]
        let defaults = shelf.studioBooks(in: catalog)
        XCTAssertEqual(defaults.map(\.title), titles)
        XCTAssertEqual(defaults.count, 4)
        XCTAssertTrue(shelf.books.isEmpty)
        XCTAssertEqual(
            catalog.collections.prefix(4).compactMap { $0.pages.first },
            [.bakeryNap, .flowerShop, .breadDay, .moonlitStory])
        for level in [false, true, false] {
            catalog.access.premium = level
            let pages = catalog.collections.flatMap(\.pages)
            XCTAssertEqual(Set(pages), Set(catalog.available))
            XCTAssertEqual(pages.count, Set(pages).count)
            XCTAssertEqual(pages.contains(.starGarden), level)
            XCTAssertFalse(pages.contains(.moonriseCove))
            XCTAssertEqual(shelf.studioBooks(in: catalog).map(\.title), titles)
        }
        catalog.unlocked.insert(.moonriseCove)
        XCTAssertTrue(catalog.collections.flatMap(\.pages).contains(.moonriseCove))
        let books = (0..<4).map { volume("Private \($0)") }
        for book in books { try shelf.save(book, replacing: nil, access: plus) }
        XCTAssertEqual(shelf.studioBooks(in: catalog).map(\.title), titles)
        for i in books.indices {
            try shelf.highlight(books[i].id, enabled: true)
            let grid = shelf.studioBooks(in: catalog)
            XCTAssertEqual(grid.count, 4)
            XCTAssertEqual(grid.map(\.title), books.prefix(i + 1).map(\.title) + titles.prefix(3 - i))
        }
        let restored = try JSONDecoder().decode(CreativeShelf.self, from: JSONEncoder().encode(shelf))
        XCTAssertEqual(restored.studioBooks(in: catalog), books.map(ShelfVolume.personal))
        try shelf.remove(books[0])
        XCTAssertEqual(shelf.studioBooks(in: catalog).last?.title, titles[0])
    }

    func testStudioPreviewSizingOnSmallPhonesSplitViewAndFullPads() {
        for (w, h): (CGFloat, CGFloat) in [
            (320, 410), (375, 620), (390, 630), (430, 727), (760, 244),
            (507, 670), (834, 990), (1194, 662), (1366, 850),
        ] {
            for accessibility in [false, true] {
                let metrics = StudioLayout(viewport: CGSize(width: w, height: h), accessibility: accessibility)
                XCTAssertEqual(metrics.bookColumns, metrics.contentWidth >= 700 && !accessibility ? 4 : 2)
                XCTAssertEqual(4 % metrics.bookColumns, 0)
                let count = CGFloat(metrics.bookColumns)
                let cover = (metrics.contentWidth - metrics.bookSpacing * (count - 1)) / count
                XCTAssertGreaterThanOrEqual(cover, 138)
                XCTAssertLessThan(cover, cover / StudioLayout.coverRatio)
                XCTAssertLessThanOrEqual(metrics.contentWidth, w - 32)
                XCTAssertGreaterThanOrEqual(metrics.drawingWidth, 90)
            }
        }
    }

    func testStudioUsesTheLandscapePaperBudgetAndReflowsForSplitView() {
        let landscape = CGSize(width: 1194, height: 664)
        let wide = StudioLayout(viewport: landscape, accessibility: false)
        XCTAssertTrue(wide.sideBySide)
        XCTAssertEqual(wide.drawingWidth, 175)
        XCTAssertEqual(wide.bookColumns, 4)
        XCTAssertEqual(wide.bookSpacing, 18)
        XCTAssertEqual(wide.todayWidth, 850)
        XCTAssertEqual(wide.todaySpacing, 64)
        for (width, height) in [(900, 899), (1024, 598), (1194, 664), (1366, 854)] {
            let size = CGSize(width: width, height: height)
            let layout = StudioLayout(viewport: size, accessibility: false)
            XCTAssertTrue(layout.sideBySide)
            let reflectionWidth =
                layout.todayWidth - 2 * layout.todaySpacing
                - layout.drawingWidth - StudioLayout.actionWidth
            XCTAssertGreaterThanOrEqual(reflectionWidth, 238)
            XCTAssertGreaterThanOrEqual(layout.contentWidth - layout.todayWidth, 72)
            XCTAssertGreaterThan(layout.drawingWidth, 142)
            XCTAssertEqual(layout.bookColumns, 4)
            XCTAssertFalse(StudioLayout(viewport: size, accessibility: true).sideBySide)
        }
        for (width, height) in [(390, 610), (507, 660), (834, 974), (932, 265)] {
            let size = CGSize(width: width, height: height)
            XCTAssertFalse(StudioLayout(viewport: size, accessibility: false).sideBySide)
        }
    }

    func testCoverInspectorKeepsTheJacketOnScreenAcrossResizing() throws {
        for (width, height) in [(720, 311), (1024, 678), (1194, 734), (1366, 924)] {
            let size = CGSize(width: width, height: height)
            let design = CoverWorkspace(viewport: size, accessibility: false)
            let panel = try XCTUnwrap(design.panelWidth)
            XCTAssertTrue((300...364).contains(panel))
            XCTAssertLessThanOrEqual(design.jacketWidth + panel + 48, size.width)
            XCTAssertEqual(design.jacketWidth / 0.72 + 28, size.height, accuracy: 0.001)
            XCTAssertLessThanOrEqual(design.artworkHeight * 0.76 + 36, panel)
            XCTAssertEqual(design.artworkHeight == 0, height < 490)
            XCTAssertNil(CoverWorkspace(viewport: size, accessibility: true).panelWidth)
        }
        for (width, height) in [(320, 548), (507, 709), (834, 1100)] {
            let size = CGSize(width: width, height: height)
            let stacked = CoverWorkspace(viewport: size, accessibility: false)
            XCTAssertNil(stacked.panelWidth)
            XCTAssertGreaterThan(stacked.jacketWidth, 130)
            XCTAssertLessThanOrEqual(stacked.jacketWidth + 48, size.width)
        }
    }
}
