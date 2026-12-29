import SwiftUI

struct ColorJournalView: View {
    enum SectionChoice: String, CaseIterable {
        case entries = "Entries", calendar = "Calendar", memories = "Look back"
    }

    let shelf: Bookshelf
    @Environment(\.dappleTheme) private var theme
    @Environment(\.scenePhase) private var scene
    @Environment(\.dynamicTypeSize) private var type
    @State private var section = SectionChoice.entries
    @State private var selected = LocalDay()
    @State private var customStyle = false

    var body: some View {
        VStack(spacing: 0) {
            if type >= .xxLarge {
                Picker("Journal view", selection: $section) { choices }
                    .pickerStyle(.menu)
                    .frame(minHeight: 44)
            } else {
                Picker("Journal view", selection: $section) { choices }
                    .pickerStyle(.segmented)
                    .padding(.vertical, 12)
                    .padding(.horizontal, 16)
                    .frame(maxWidth: 520)
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 22) {
                    if shelf.journal.loaded {
                        switch section {
                        case .entries: entries
                        case .calendar: calendar
                        case .memories: JournalMemories(shelf: shelf)
                        }
                    }
                    if section != .entries || !shelf.journal.loaded {
                        StoreStatus(store: shelf.journal)
                    }
                }
                .frame(maxWidth: 800)
                .padding(.horizontal, 16).padding(.vertical, 12)
                .frame(maxWidth: .infinity)
            }
            .id(section)
            .scrollBounceBehavior(.basedOnSize)
            .accessibilityIdentifier("journal-scroll")
        }
        .creativePage("Color Journal", theme: theme)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    customStyle = true
                } label: {
                    Image(systemName: "paintpalette")
                }
                .accessibilityLabel("Journal appearance")
                .accessibilityIdentifier("journal-style")
            }
        }
        .popover(isPresented: $customStyle) {
            JournalStyles(shelf: shelf)
                .presentationCompactAdaptation(.sheet)
                .presentationDetents([.medium, .large])
        }
        .task(id: scene) {
            if scene == .active && !shelf.journal.loaded { await shelf.journal.load() }
        }
        .journalPrivacy()
    }

    private var choices: some View {
        ForEach(SectionChoice.allCases, id: \.self) { section in
            Text(section.rawValue).tag(section)
        }
    }

    @ViewBuilder private var entries: some View {
        TodayInColor(shelf: shelf, journalLink: false)
        let journal = shelf.journal.value
        if let link = journal.entries.first(where: { $0.day == shelf.localDay })?.pageID,
            link != shelf.today.id
        {
            // Home still features the daily page when the journal points at
            // a different creation. Keep both drawings within reach.
            DrawingLink(shelf: shelf, page: shelf.today, origin: "Color Journal") {
                HStack(spacing: 14) {
                    GalleryPaper(shelf: shelf, page: shelf.today, radius: 6, inset: 1)
                        .frame(width: 52, height: 68)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Today’s free page").font(.subheadline).foregroundStyle(.secondary)
                        Text(shelf.today.title).font(.system(.headline, design: .serif))
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "paintbrush")
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressFeedback())
            .accessibilityIdentifier("journal-daily-page")
        }
        if !journal.drafts.isEmpty {
            Text("Drafts").studioHeading()
            ForEach(journal.drafts) { draft in
                Button {
                    shelf.composing = draft
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "square.and.pencil").font(.title2)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(draft.original == nil ? "Continue writing" : "Continue editing").font(.headline)
                            Text(draft.value.day.date, style: .date).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.forward")
                    }
                    .frame(minHeight: 54).contentShape(Rectangle())
                }
                .buttonStyle(PressFeedback())
                .accessibilityIdentifier("journal-draft")
            }
        }
        if !journal.entries.isEmpty {
            Text("History").studioHeading()
            rows(journal.entries)
        } else {
            Label(
                "Your journal stays on this device. Only you choose what to write.",
                systemImage: "lock"
            )
            .font(.footnote).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var calendar: some View {
        let album = JournalAlbum(
            journal: shelf.journal.value, shelf: shelf.collection.value,
            year: selected.year, month: selected.month)
        JournalCalendar(today: shelf.localDay, selected: $selected, month: album)
        HStack {
            Text(selected.date, format: .dateTime.month(.wide).day().year()).studioHeading()
            Button {
                shelf.composing = JournalDraft(day: selected)
            } label: {
                Label("Add Entry", systemImage: "plus").labelStyle(.iconOnly)
                    .frame(width: 44, height: 44)
            }
            .controlSurface(Circle(), interactive: true)
            .accessibilityIdentifier("calendar-add")
        }
        let notes = album.entries.filter { $0.day == selected }
        let sessions = album.activity.first { $0.day == selected }
        if notes.isEmpty && sessions == nil {
            Text("Nothing recorded on this day.").foregroundStyle(.secondary)
        }
        rows(notes)
        if let sessions {
            JournalPrints(shelf: shelf, pages: sessions.pages.sorted(), finished: sessions.finished)
        }
    }

    private func rows(_ entries: [JournalEntry]) -> some View {
        ForEach(entries) { entry in
            NavigationLink {
                JournalDetail(shelf: shelf, id: entry.id)
            } label: {
                JournalLeaf(shelf: shelf, entry: entry, compact: true)
            }
            .buttonStyle(PressFeedback(pressedScale: 0.99))
            .accessibilityIdentifier("journal-entry")
            Divider()
        }
    }
}

struct JournalLeaf: View {
    let shelf: Bookshelf
    let entry: JournalEntry
    var compact = false
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let inline = compact && !type.isAccessibilitySize
        let layout =
            inline
            ? AnyLayout(HStackLayout(alignment: .top, spacing: 18))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 18))
        layout {
            if let page = entry.pageID {
                LinkedPrint(shelf: shelf, id: page, radius: 10)
                    .aspectRatio(0.79, contentMode: .fit)
                    .frame(maxWidth: inline ? 82 : (compact ? 140 : 300))
                    .shadow(color: .black.opacity(0.10), radius: 7, y: 3)
            }
            VStack(alignment: .leading, spacing: compact ? 8 : 14) {
                HStack(alignment: .firstTextBaseline) {
                    Text(entry.day.date, format: .dateTime.weekday(.abbreviated).day().month().year())
                        .font(.subheadline.weight(.medium))
                    Spacer(minLength: 4)
                    if compact {
                        Image(systemName: "chevron.forward").font(.caption.bold())
                    }
                }
                .foregroundStyle(.secondary)
                if !entry.colors.isEmpty {
                    PaintDots(colors: entry.colors, diameter: compact ? 22 : 30)
                }
                if entry.mood.hasContent {
                    Text(entry.mood).font(.system(.title2, design: .serif, weight: .semibold))
                        .lineLimit(compact ? 2 : nil)
                }
                if entry.thoughts.hasContent {
                    Text(entry.thoughts).font(.body).lineSpacing(3).lineLimit(compact ? 3 : nil)
                }
                if let page = entry.pageID.flatMap({ Artwork.page(id: $0) }) {
                    Text(page.title).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .privacySensitive()
    }
}

/// Give an unlinked entry a finished color study of its own without
/// attaching a drawing or creating a file. The pigments stay unmodified.
private struct JournalColorStudy: View {
    let entry: JournalEntry
    @Environment(\.dappleTheme) private var theme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(spacing: 24) {
            VStack(spacing: 24) {
                Text(entry.day.date, format: .dateTime.weekday(.wide).day().month(.wide).year())
                    .font(.subheadline.weight(.medium))
                GeometryReader { geometry in
                    let count = CGFloat(entry.colors.count)
                    let width = geometry.size.width / (1 + max(0, count - 1) * 0.875)
                    PaintDots(colors: entry.colors, diameter: min(geometry.size.height, width))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(height: 166)
                if entry.mood.hasContent {
                    Text(entry.mood).font(.system(.largeTitle, design: .serif, weight: .semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .multilineTextAlignment(.center)
            .padding(.vertical, 36).padding(.horizontal, 24)
            .background {
                ZStack {
                    theme.panel
                    if contrast != .increased, let color = entry.colors.first {
                        RadialGradient(
                            colors: [Color(rgb: color).opacity(0.23), .clear],
                            center: .center, startRadius: 60, endRadius: 245)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            if entry.thoughts.hasContent {
                Text(entry.thoughts).font(.body).lineSpacing(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .privacySensitive()
    }
}

struct JournalDetail: View {
    let shelf: Bookshelf
    let id: UUID
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dappleTheme) private var theme
    @State private var confirming = false
    @State private var anchor = PrintAnchor()

    var body: some View {
        ScrollView {
            if let entry = shelf.journal.value.entries.first(where: { $0.id == id }) {
                VStack(alignment: .leading, spacing: 24) {
                    Group {
                        if entry.pageID == nil && !entry.colors.isEmpty {
                            JournalColorStudy(entry: entry)
                        } else {
                            JournalLeaf(shelf: shelf, entry: entry)
                                .environment(\.printAnchor, anchor)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("journal-detail")
                    if let page = entry.pageID.flatMap({ Artwork.page(id: $0) }), shelf.catalog.permits(page) {
                        StudioAction(title: "Tap to color", symbol: "paintbrush") {
                            shelf.open(page, from: "Journal entry", preview: anchor.snapshot(for: page))
                        }
                    }
                    StoreStatus(store: shelf.journal)
                }
                .frame(maxWidth: 590).padding(20).frame(maxWidth: .infinity)
                .toolbar {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button(role: .destructive) {
                            confirming = true
                        } label: {
                            Label("Delete entry", systemImage: "trash")
                                .labelStyle(.iconOnly)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("journal-delete")
                        .confirmationDialog(
                            "Delete this entry and its draft? Your drawing stays saved.",
                            isPresented: $confirming, titleVisibility: .visible
                        ) {
                            Button("Delete entry", role: .destructive) {
                                Task {
                                    if await shelf.journal.change({ try $0.delete(entry) }) { dismiss() }
                                }
                            }
                        }
                        Button("Edit") {
                            shelf.composing =
                                shelf.journal.value.drafts.first { $0.id == id }
                                ?? JournalDraft(entry: entry)
                        }
                        .accessibilityIdentifier("journal-edit")
                    }
                }
            }
        }
        .creativePage("Journal entry", theme: theme)
        .journalPrivacy()
    }
}

private struct JournalStyles: View {
    let shelf: Bookshelf
    @Environment(\.dismiss) private var dismiss
    @State private var selection: ColorJournal.Style = .classic

    private var premium: Bool {
        selection != shelf.journal.value.style && selection != .classic && !shelf.access.premium
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Journal appearance").studioHeading()
                let ink: UInt32 = selection == .classic ? 0xD88466 : selection == .orchard ? 0x6BA899 : 0x9984C9
                Text("Today")
                    .font(.system(.largeTitle, design: .serif, weight: .bold))
                    .padding(20).frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
                    .background(Color(rgb: ink).opacity(0.24), in: RoundedRectangle(cornerRadius: 18))
                Picker("Style", selection: $selection) {
                    ForEach(ColorJournal.Style.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                if premium { FeaturePreview(shelf: shelf, feature: .journal) }
                StoreStatus(store: shelf.journal)
                StudioAction(title: "Done", symbol: "checkmark", primary: true) {
                    if premium { dismiss(); return }
                    let style = selection, access = shelf.access
                    Task {
                        if await shelf.journal.change({ try $0.choose(style, access: access) }) { dismiss() }
                    }
                }
            }
            .padding(20)
        }
        .frame(idealWidth: 380, idealHeight: 480)
        .onAppear { selection = shelf.journal.value.style }
    }
}
