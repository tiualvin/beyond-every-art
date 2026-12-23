import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct JournalCalendar: View {
    let today: LocalDay
    @Binding var selected: LocalDay
    let month: JournalAlbum
    @Environment(\.dappleTheme) private var theme
    private let calendar = LocalDay.calendar()

    private var latest: Bool { selected.year == today.year && selected.month == today.month }

    var body: some View {
        let grid = JournalMonth(containing: selected, calendar: calendar)
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        VStack(spacing: 12) {
            HStack {
                Button {
                    step(-1)
                } label: {
                    Image(systemName: "chevron.backward").frame(width: 44, height: 44)
                }
                .accessibilityLabel("Previous month")
                Spacer(minLength: 0)
                Text(selected.date, format: .dateTime.month(.wide).year())
                    .font(.system(.title3, design: .serif, weight: .bold))
                    .multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button {
                    step(1)
                } label: {
                    Image(systemName: "chevron.forward").frame(width: 44, height: 44)
                }
                .disabled(latest)
                .accessibilityLabel("Next month")
            }
            // Even on a 320 pt phone, seven targets have 44 pt columns.
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(minimum: 44), spacing: 0), count: 7),
                spacing: 4
            ) {
                ForEach(0..<7, id: \.self) { offset in
                    Text(symbols[(offset + calendar.firstWeekday - 1) % 7])
                        .font(.caption).foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                ForEach(0..<grid.leadingBlanks, id: \.self) { _ in Color.clear.frame(height: 44) }
                ForEach(grid.dates) { date in
                    cell(date)
                }
            }
            .padding(.horizontal, -10)
            if selected != today {
                Button("Back to today") { selected = today }.frame(minHeight: 44)
            }
        }
        .frame(maxWidth: 540).frame(maxWidth: .infinity)
        .accessibilityIdentifier("journal-calendar")
    }

    private func cell(_ date: LocalDay) -> some View {
        let notes = month.entries.filter { $0.day == date }
        let colors = notes.flatMap(\.colors)
        let art = month.activity.contains { $0.day == date }
        let isSelected = date == selected
        return Button {
            selected = date
        } label: {
            VStack(spacing: 3) {
                Text(String(date.day)).font(.body.weight(isSelected ? .bold : .regular))
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .lineLimit(1).minimumScaleFactor(0.85)
                HStack(spacing: 1) {
                    if let ink = colors.first {
                        Capsule().fill(Color(rgb: ink)).frame(width: 14, height: 6)
                            .overlay(Capsule().strokeBorder(.primary.opacity(0.3)))
                    } else if !notes.isEmpty {
                        Circle().fill(.primary).frame(width: 6, height: 6)
                    }
                    if art {
                        Rectangle().fill(.primary).frame(width: 5, height: 5)
                    }
                }
                .frame(height: 6)
            }
            .frame(minWidth: 44, maxWidth: .infinity, minHeight: 44)
            .background(isSelected ? theme.accent.opacity(0.12) : Color.clear, in: Capsule())
            .overlay {
                if isSelected { Capsule().strokeBorder(theme.accent, lineWidth: 1.5) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(date > today)
        .accessibilityLabel(Text(date.date, style: .date))
        .accessibilityValue("\(notes.count) entries" + (art ? ", drawing activity" : ""))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func step(_ count: Int) {
        if let date = calendar.date(byAdding: .month, value: count, to: selected.date) {
            selected = min(today, LocalDay(date))
        }
    }
}

struct JournalPrints: View {
    let shelf: Bookshelf
    let pages: [String]
    let finished: Set<String>

    var body: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 16) {
                ForEach(pages, id: \.self) { id in
                    if let page = Artwork.page(id: id), shelf.catalog.permits(page) {
                        Button {
                            shelf.open(page, from: "Color Journal")
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                GalleryPaper(shelf: shelf, page: page, radius: 9, inset: 2)
                                    .frame(width: 132, height: 166)
                                Text(page.title).font(.subheadline.weight(.medium))
                                if finished.contains(id) {
                                    Label("Finished", systemImage: "checkmark")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            .frame(width: 132, alignment: .leading)
                            .multilineTextAlignment(.leading)
                        }
                        .buttonStyle(PressFeedback())
                    }
                }
            }
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
    }
}

struct JournalMemories: View {
    let shelf: Bookshelf
    @State private var year = LocalDay().year
    @State private var showPrint = false
    private var years: [Int] {
        let dates = shelf.journal.value.entries.map(\.day) + shelf.collection.value.activity.map(\.day)
        return Set(dates.map(\.year) + [shelf.localDay.year]).sorted(by: >)
    }

    var body: some View {
        let archive = shelf.collection.value, journal = shelf.journal.value
        let album = JournalAlbum(journal: journal, shelf: archive, year: year)
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                Text("A Year in Color").studioHeading()
                Picker("Year", selection: $year) {
                    ForEach(years, id: \.self) { y in Text(String(y)).tag(y) }
                }
                .pickerStyle(.menu).frame(minHeight: 44)
            }
            if album.days.isEmpty {
                Text("As you color and write, your months will gather here.")
                    .font(.body).foregroundStyle(.secondary)
            } else {
                if !album.colors.isEmpty {
                    ColorRibbon(colors: album.colors)
                }
                if let first = album.activity.last(where: { !$0.finished.isEmpty }),
                    let id = first.finished.sorted().first, let page = Artwork.page(id: id)
                {
                    Text(
                        "On \(first.day.date.formatted(.dateTime.month(.wide).day())), you finished \(page.title)."
                    )
                    .font(.system(.title3, design: .serif)).fixedSize(horizontal: false, vertical: true)
                }
                Button {
                    showPrint = true
                } label: {
                    Label("Preview year print", systemImage: "photo.artframe")
                        .frame(minHeight: 44)
                }
                .fullScreenCover(isPresented: $showPrint) {
                    YearPrint(shelf: shelf, year: year, album: album)
                }
                ForEach((1...12).reversed(), id: \.self) { month in
                    let group = JournalAlbum(journal: journal, shelf: archive, year: year, month: month)
                    if let date = group.days.min()?.date {
                        Divider()
                        Text(date, format: .dateTime.month(.wide)).studioHeading()
                        if !group.colors.isEmpty { ColorRibbon(colors: group.colors) }
                        if let note = group.entries.first(where: { $0.thoughts.hasContent }) {
                            NavigationLink {
                                JournalDetail(shelf: shelf, id: note.id)
                            } label: {
                                Text(note.thoughts).lineLimit(3)
                                    .font(.system(.body, design: .serif)).italic()
                                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                    .multilineTextAlignment(.leading)
                            }
                        }
                        JournalPrints(shelf: shelf, pages: group.pages, finished: group.finished)
                    }
                }
                Text("Drawings show their current colors. Earlier saves keep their place in Library.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .accessibilityIdentifier("journal-lookback")
    }
}

private struct ColorRibbon: View {
    let colors: [UInt32]
    var body: some View {
        Canvas { context, size in
            let width = size.width / CGFloat(max(1, colors.count))
            for (index, ink) in colors.reversed().enumerated() {
                let rect = CGRect(x: CGFloat(index) * width, y: 0, width: width + 0.5, height: size.height)
                context.fill(Path(rect), with: .color(Color(rgb: ink)))
            }
        }
        .frame(height: 44)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .accessibilityLabel("Colors chosen in this period")
    }
}

private struct YearPrint: View {
    let shelf: Bookshelf
    let year: Int
    let album: JournalAlbum
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dappleTheme) private var theme
    @State private var style: Exhibition.Wall = .gallery
    @State private var artwork: YearDocument?
    @State private var exporting = false
    @State private var preparing = false
    @State private var failed = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    YearPoster(shelf: shelf, year: year, colors: album.colors, pages: album.pages, style: style)
                        .shadow(color: .black.opacity(0.12), radius: 10, y: 5)
                    Picker("Paper", selection: $style) {
                        ForEach(Exhibition.Wall.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    if !shelf.access.premium {
                        FeaturePreview(shelf: shelf, feature: .recap)
                    } else {
                        Text("Export just the visible artwork and colors. Written entries stay private.")
                            .font(.footnote).foregroundStyle(.secondary)
                        StudioAction(title: "Save print to Files", symbol: "doc", primary: true) {
                            preparing = true
                            Task { await makePrint() }
                        }
                        .disabled(preparing)
                        if failed { Text("This print couldn’t be prepared. Check your drawings and try again.") }
                    }
                }
                .frame(maxWidth: 540).padding(20).frame(maxWidth: .infinity)
            }
            .creativePage("Year print", theme: theme)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .fileExporter(
            isPresented: $exporting, document: artwork, contentType: .png,
            defaultFilename: "Gleam \(year)"
        ) { result in
            if case .failure = result { failed = true }
            artwork = nil
        }
        .journalPrivacy()
    }

    @MainActor private func makePrint() async {
        defer { preparing = false }
        guard shelf.access.premium else { return }
        var proofs: [String: CGImage] = [:]
        for id in album.pages.prefix(12) {
            guard let page = Artwork.page(id: id), shelf.catalog.permits(page),
                !shelf.catalog[page].needsReview,
                let image = await shelf.previews.thumbnail(for: page, summary: shelf.catalog[page])
            else {
                failed = true
                return
            }
            proofs[id] = image
        }
        let content = YearPoster(shelf: shelf, year: year, colors: album.colors, pages: album.pages, style: style)
            .frame(width: 530)
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.printProofs, proofs)
            .environment(\.dynamicTypeSize, .large)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 3
        guard let data = renderer.uiImage?.pngData() else { failed = true; return }
        artwork = YearDocument(data: data)
        failed = false
        exporting = true
    }
}

private struct YearDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.png] }
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw CreativeError.invalid }
        data = bytes
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private struct YearPoster: View {
    let shelf: Bookshelf
    let year: Int
    let colors: [UInt32]
    let pages: [String]
    let style: Exhibition.Wall

    var body: some View {
        VStack(spacing: 18) {
            Text(String(year)).font(.system(size: 50, weight: .light, design: .serif))
            if !pages.isEmpty {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3),
                    spacing: 10
                ) {
                    ForEach(Array(pages.prefix(12)), id: \.self) { id in
                        LinkedPrint(shelf: shelf, id: id, radius: 1)
                            .aspectRatio(0.76, contentMode: .fit)
                    }
                }
            }
            if !colors.isEmpty { ColorRibbon(colors: colors) }
            Text("A Year in Color").font(.system(.title, design: .serif))
        }
        .padding(24)
        .foregroundStyle(style == .dusk ? Color.white : .black)
        .background(style.color)
    }
}
