import SwiftUI

struct JournalComposer: View {
    let shelf: Bookshelf
    @State private var draft: JournalDraft
    @State private var picking = false
    @State private var reviewing = false
    @State private var confirming = false
    @State private var finishing = false
    @State private var prompt = 0
    @Environment(\.dappleTheme) private var theme
    @Environment(\.scenePhase) private var scene
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduced
    private enum Field: Hashable { case mood, thoughts }
    @FocusState private var writing: Field?
    private static let prompts = [
        "What stayed with you today?", "Where did you notice a little light?",
        "What would you like to leave on this page?", "What did this color bring to mind?",
    ]

    init(shelf: Bookshelf, seed: JournalDraft) {
        self.shelf = shelf
        _draft = State(initialValue: seed)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text(draft.value.day.date, format: .dateTime.weekday(.wide).month(.wide).day().year())
                        .font(.subheadline).foregroundStyle(.secondary)
                    feeling
                    painting
                    reflection
                    StoreStatus(store: shelf.journal)
                    StudioAction(title: "Review entry", symbol: "checkmark", primary: true) {
                        writing = nil
                        reviewing = true
                    }
                    .disabled(!draft.value.meaningful)
                    .accessibilityIdentifier("journal-review")
                }
                .frame(maxWidth: 650)
                .padding(18).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .accessibilityIdentifier("journal-compose-scroll")
            .creativePage(draft.original == nil ? "New entry" : "Edit entry", theme: theme)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { cancel() }.accessibilityIdentifier("journal-cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Review") { reviewing = true }
                        .disabled(!draft.value.meaningful)
                        .accessibilityIdentifier("journal-review-top")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { writing = nil }
                }
            }
            .navigationDestination(isPresented: $picking) {
                DrawingChoices(shelf: shelf, selected: draft.value.pageID) { id in
                    draft.value.pageID = id
                    picking = false
                }
            }
            .navigationDestination(isPresented: $reviewing) { review }
            .confirmationDialog("Keep your changes?", isPresented: $confirming, titleVisibility: .visible) {
                if draft.value.meaningful {
                    Button("Keep draft") { perform(.keep) }
                }
                Button("Discard changes", role: .destructive) { perform(.discard) }
                Button("Keep writing", role: .cancel) {}
            }
        }
        .disabled(finishing)
        .journalPrivacy()
        .onChange(of: scene) { _, phase in
            if phase == .inactive { Task { await saveDraftIfNeeded() } }
        }
        .task(id: draft.value) {
            do { try await Task.sleep(for: .milliseconds(800)) } catch { return }
            guard !Task.isCancelled else { return }
            await saveDraftIfNeeded()
        }
    }

    private var feeling: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("How do you feel?").studioHeading()
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: type.isAccessibilitySize ? 160 : 104), spacing: 8)],
                spacing: 8
            ) {
                ForEach(JournalEntry.moods.indices, id: \.self) { index in
                    moodButton(index)
                }
            }
            TextField("Describe your mood", text: $draft.value.mood, axis: .vertical)
                .lineLimit(1...3).padding(.horizontal, 14).frame(minHeight: 48)
                .background(theme.panel, in: RoundedRectangle(cornerRadius: 14))
                .focused($writing, equals: .mood)
                .accessibilityIdentifier("journal-mood")
            HStack {
                Text("Mood colors").font(.headline)
                Spacer()
                PaintDots(colors: draft.value.colors, diameter: 21)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 6)], spacing: 4) {
                ForEach(JournalEntry.pigments, id: \.self) { color in
                    let active = draft.value.colors.contains(color)
                    Button {
                        if active {
                            draft.value.colors.removeAll { $0 == color }
                        } else if draft.value.colors.count < 5 {
                            draft.value.colors.append(color)
                        }
                    } label: {
                        ColorDisc(color: color, selected: active)
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(PressFeedback())
                    .disabled(!active && draft.value.colors.count == 5)
                    .accessibilityLabel(SwatchName.describe(color))
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }
            .sensoryFeedback(.selection, trigger: draft.value.colors) { old, new in
                old != new && shelf.kit.haptics
            }
        }
    }

    private func moodButton(_ index: Int) -> some View {
        let choice = JournalEntry.moods[index]
        let selected = draft.value.mood == choice.name
        return Button {
            let previous = JournalEntry.moods.first { $0.name == draft.value.mood }
            if draft.value.colors.isEmpty || draft.value.colors == [previous?.color].compactMap({ $0 }) {
                draft.value.colors = selected ? [] : [choice.color]
            }
            draft.value.mood = selected ? "" : choice.name
        } label: {
            HStack(spacing: 5) {
                ColorDisc(color: choice.color, selected: selected, diameter: 18)
                Text(choice.name).font(.subheadline.weight(selected ? .bold : .medium))
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(selected ? Color(rgb: choice.color).opacity(0.21) : theme.panel, in: Capsule())
            .overlay {
                if selected { Capsule().strokeBorder(.primary, lineWidth: 1) }
            }
        }
        .buttonStyle(PressFeedback())
        .accessibilityLabel(choice.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("mood-" + choice.name.lowercased())
    }

    private var painting: some View {
        let id = draft.value.pageID ?? shelf.today.id
        let page = Artwork.page(id: id)
        let layout =
            type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 16))
        return VStack(alignment: .leading, spacing: 10) {
            Text("A drawing for this day").studioHeading()
            layout {
                LinkedPrint(shelf: shelf, id: id, radius: 10)
                    .frame(width: 104, height: 140)
                    .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
                VStack(alignment: .leading, spacing: 6) {
                    Text(page?.title ?? "Unavailable drawing").font(.headline)
                    if draft.value.pageID == nil {
                        Text("Suggested").font(.caption).foregroundStyle(.secondary)
                    }
                    if let page, shelf.catalog.permits(page) {
                        Button {
                            draft.value.pageID = page.id
                            perform(.color(page))
                        } label: {
                            Label("Tap to color", systemImage: "paintbrush")
                                .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                        }
                        .accessibilityIdentifier("entry-color")
                    }
                    Button(draft.value.pageID == nil ? "Choose artwork" : "Change artwork") {
                        writing = nil
                        picking = true
                    }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("entry-choose")
                }
            }
            if draft.value.pageID != nil {
                Button("Remove from entry") { draft.value.pageID = nil }.frame(minHeight: 44)
            }
        }
        .animation(reduced ? nil : GleamMotion.disclosure, value: draft.value.pageID)
    }

    private var reflection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Thoughts").studioHeading()
            if shelf.access.premium {
                Button {
                    prompt = (prompt + 1) % Self.prompts.count
                } label: {
                    Label(Self.prompts[prompt], systemImage: "arrow.triangle.2.circlepath")
                        .multilineTextAlignment(.leading).frame(minHeight: 44)
                }
                .accessibilityHint("Show another writing prompt.")
            }
            TextField("Write a thought, if you like", text: $draft.value.thoughts, axis: .vertical)
                .lineLimit(4...14).padding(16).focused($writing, equals: .thoughts)
                .background(theme.panel, in: RoundedRectangle(cornerRadius: 16))
                .accessibilityIdentifier("journal-thoughts")
            Label("Private to this device", systemImage: "lock").font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var review: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                JournalLeaf(shelf: shelf, entry: draft.value)
                StoreStatus(store: shelf.journal)
                StudioAction(title: "Save entry", symbol: "checkmark", primary: true) { perform(.save) }
                    .accessibilityIdentifier("journal-save")
                Button("Keep editing") { reviewing = false }.frame(minHeight: 44)
            }
            .frame(maxWidth: 560).padding(20).frame(maxWidth: .infinity)
        }
        .creativePage("Review entry", theme: theme)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { perform(.save) }.accessibilityIdentifier("journal-save-top")
            }
        }
    }

    private func cancel() {
        let saved = shelf.journal.value.drafts.contains { $0.id == draft.id }
        if saved || shelf.journal.saving || (draft.value.meaningful && draft.value != draft.original) {
            confirming = true
        } else {
            shelf.composing = nil
        }
    }

    private func saveDraftIfNeeded() async {
        guard !finishing, shelf.composing?.id == draft.id else { return }
        let copy = draft
        if copy.value.meaningful && copy.value != copy.original {
            if shelf.journal.value.drafts.contains(copy) && !shelf.journal.saving { return }
            await shelf.journal.change { try $0.keep(copy) }
        } else if shelf.journal.saving || shelf.journal.value.drafts.contains(where: { $0.id == copy.id }) {
            await shelf.journal.change { $0.discard(id: copy.id) }
        }
    }

    private enum Action: Sendable { case save, discard, keep, color(Artwork) }

    private func perform(_ action: Action) {
        guard !finishing else { return }
        finishing = true
        writing = nil
        let copy = draft
        Task {
            defer { finishing = false }
            let saved = await shelf.journal.change { journal in
                switch action {
                case .save: try journal.save(copy)
                case .discard: journal.discard(id: copy.id)
                case .color, .keep: try journal.keep(copy)
                }
            }
            guard saved else { return }
            if case .color(let page) = action {
                shelf.open(page, from: "Journal entry")
            } else {
                shelf.composing = nil
            }
        }
    }
}

private struct DrawingChoices: View {
    let shelf: Bookshelf
    let selected: String?
    let choose: (String) -> Void
    @Environment(\.dappleTheme) private var theme
    @State private var personal = false

    var body: some View {
        let pages = shelf.catalog.available.filter { !personal || shelf.catalog[$0].inStudio }
        ScrollView {
            VStack(spacing: 18) {
                Picker("Pages", selection: $personal) {
                    Text("All pages").tag(false)
                    Text("My drawings").tag(true)
                }
                .pickerStyle(.segmented)
                if pages.isEmpty {
                    Text("Drawings you start will appear here.").foregroundStyle(.secondary)
                }
                PrintPicker(shelf: shelf, pages: pages, selected: selected.map { [$0] } ?? [], select: choose)
            }
            .frame(maxWidth: 850).padding(16).frame(maxWidth: .infinity)
        }
        .creativePage("Choose artwork", theme: theme)
    }
}
