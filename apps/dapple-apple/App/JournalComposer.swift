import SwiftUI

struct JournalComposer: View {
    let shelf: Bookshelf
    @State private var draft: JournalDraft
    @State private var anchor = PrintAnchor()
    @State private var picking = false
    @State private var reflecting = false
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
                VStack(alignment: .leading, spacing: 22) {
                    feeling
                    painting
                    reflectionLink
                }
                .frame(maxWidth: 650)
                .padding(.horizontal, 18).padding(.vertical, 16)
                .frame(maxWidth: .infinity)
            }
            .accessibilityIdentifier("journal-compose-scroll")
            .safeAreaInset(edge: .bottom, spacing: 0) { saveBar }
            .creativePage(draft.original == nil ? "New entry" : "Edit entry", theme: theme)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { cancel() }.accessibilityIdentifier("journal-cancel")
                }
            }
            .navigationDestination(isPresented: $picking) {
                DrawingChoices(shelf: shelf, selected: draft.value.pageID) { id in
                    draft.value.pageID = id
                    picking = false
                }
            }
            .navigationDestination(isPresented: $reflecting) { reflection }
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

    // Only the current screen has a save action. Neither navigating back from
    // a reflection nor returning from a drawing publishes a draft to history.
    private var saveBar: some View {
        VStack(spacing: 10) {
            StoreStatus(store: shelf.journal)
            StudioAction(
                title: draft.original == nil ? "Save entry" : "Save changes",
                symbol: "checkmark", primary: true
            ) { perform(.save) }
            .disabled(!draft.value.meaningful || finishing)
            .accessibilityIdentifier("journal-save")
        }
        .frame(maxWidth: 490)
        .padding(.horizontal, 18).padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(theme.background)
    }

    private var feeling: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(draft.value.day.date, format: .dateTime.weekday(.wide).month(.wide).day().year())
                    .font(.subheadline).foregroundStyle(.secondary)
                Text("How do you feel?")
                    .font(.system(.largeTitle, design: .serif, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
            }
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: type >= .xxLarge ? 152 : 102), spacing: 8)],
                spacing: 8
            ) {
                ForEach(JournalEntry.moods.indices, id: \.self) { index in
                    moodButton(index)
                }
            }
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(JournalEntry.pigments, id: \.self) { pigment($0) }
                }
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Mood colors")
        }
        .sensoryFeedback(.selection, trigger: draft.value.colors) { old, new in
            old != new && shelf.kit.haptics
        }
    }

    private func pigment(_ color: UInt32) -> some View {
        let active = draft.value.colors.contains(color)
        return Button {
            draft.value.togglePigment(color)
        } label: {
            ColorDisc(color: color, selected: active)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(PressFeedback())
        .disabled(!active && draft.value.colors.count >= JournalEntry.colorLimit)
        .accessibilityLabel(SwatchName.describe(color))
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityIdentifier("journal-color-\(color)")
    }

    private func moodButton(_ index: Int) -> some View {
        let choice = JournalEntry.moods[index]
        let selected = draft.value.mood == choice.name
        return Button {
            draft.value.toggleMood(at: index)
        } label: {
            HStack(spacing: 6) {
                ColorDisc(color: choice.color, selected: selected, diameter: 18)
                Text(choice.name).font(.subheadline.weight(selected ? .bold : .medium))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(selected ? Color(rgb: choice.color).opacity(0.21) : theme.panel, in: Capsule())
            .overlay {
                if selected { Capsule().strokeBorder(.primary, lineWidth: 1.5) }
            }
        }
        .buttonStyle(PressFeedback())
        .accessibilityLabel(choice.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("mood-" + choice.name.lowercased())
    }

    private var painting: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                picking = true
            } label: {
                HStack(spacing: 6) {
                    Text(draft.value.pageID == nil ? "Choose artwork" : "Change artwork")
                        .font(.system(.title2, design: .serif, weight: .bold))
                    Image(systemName: "chevron.forward").font(.caption.bold()).foregroundStyle(.secondary)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("entry-choose")
            if let id = draft.value.pageID {
                linkedDrawing(id)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 12) {
                        ForEach(shelf.catalog.journalSuggestions(daily: shelf.today)) { page in
                            Button {
                                draft.value.pageID = page.id
                            } label: {
                                LinkedPrint(shelf: shelf, id: page.id, radius: 10)
                                    .frame(width: 98, height: 124)
                            }
                            .buttonStyle(PressFeedback())
                            .accessibilityLabel("Attach " + page.title)
                            .accessibilityIdentifier("journal-attach-" + page.id)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            }
        }
        .animation(reduced ? nil : GleamMotion.disclosure, value: draft.value.pageID)
    }

    private func linkedDrawing(_ id: String) -> some View {
        let page = Artwork.page(id: id)
        let layout =
            type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 16))
        return layout {
            LinkedPrint(shelf: shelf, id: id, radius: 10)
                .frame(width: 104, height: 132)
                .environment(\.printAnchor, anchor)
                .shadow(color: .black.opacity(0.10), radius: 6, y: 3)
            VStack(alignment: .leading, spacing: 4) {
                Text(page?.title ?? "Unavailable drawing").font(.headline)
                if let page, shelf.catalog.permits(page) {
                    Button {
                        perform(.color(page))
                    } label: {
                        Label("Tap to color", systemImage: "paintbrush")
                            .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("entry-color")
                }
                Button {
                    draft.value.pageID = nil
                } label: {
                    Text("Remove from entry")
                        .font(.subheadline).frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("entry-remove")
            }
        }
    }

    private var reflectionLink: some View {
        let custom = draft.value.mood.hasContent && !JournalEntry.moods.contains { $0.name == draft.value.mood }
        let hasNote = draft.value.thoughts.hasContent
        return Button {
            reflecting = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "square.and.pencil").font(.title3)
                VStack(alignment: .leading, spacing: 5) {
                    Text(custom ? draft.value.mood : hasNote ? "Edit reflection" : "Add a reflection")
                        .font(.headline).lineLimit(2)
                    if hasNote {
                        Text(draft.value.thoughts).font(.body).lineLimit(2).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.forward").font(.caption.bold()).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.leading)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressFeedback())
        .accessibilityHint("Write a thought or describe your mood in your own words.")
        .accessibilityIdentifier("journal-reflect")
    }

    private var reflection: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if !draft.value.colors.isEmpty { PaintDots(colors: draft.value.colors, diameter: 26) }
                TextField("Describe your mood", text: $draft.value.mood, axis: .vertical)
                    .lineLimit(1...3).font(.system(.title, design: .serif, weight: .semibold))
                    .frame(minHeight: 48)
                    .focused($writing, equals: .mood)
                    .accessibilityIdentifier("journal-mood")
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
                    .lineLimit(7...20).lineSpacing(4)
                    .padding(16).focused($writing, equals: .thoughts)
                    .background(theme.panel, in: RoundedRectangle(cornerRadius: 16))
                    .accessibilityIdentifier("journal-thoughts")
                Label("Private to this device", systemImage: "lock")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .frame(maxWidth: 600)
            .padding(20).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) { saveBar }
        .creativePage("Reflection", theme: theme)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { writing = nil }
            }
        }
    }

    private func cancel() {
        let saved = shelf.journal.value.drafts.contains { $0.id == draft.id }
        if saved || shelf.journal.saving || draft.needsDraft {
            confirming = true
        } else {
            shelf.composing = nil
        }
    }

    private func saveDraftIfNeeded() async {
        guard !finishing, shelf.composing?.id == draft.id else { return }
        let copy = draft
        if copy.needsDraft {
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
                shelf.open(page, from: "Journal entry", preview: anchor.snapshot(for: page))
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
