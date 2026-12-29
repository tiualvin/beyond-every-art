import SwiftUI

struct ExhibitionDraft: Identifiable {
    let original: Exhibition?
    let initial: Exhibition
    var id: UUID { initial.id }
}

extension Exhibition.Wall {
    var color: Color {
        switch self {
        case .gallery: return Color(rgb: 0xF2EEE6)
        case .dusk: return Color(rgb: 0x252832)
        case .rose: return Color(rgb: 0xECD7D5)
        case .moss: return Color(rgb: 0xCCD5C7)
        }
    }
}

extension Exhibition.Frame {
    var color: Color {
        switch self {
        case .none: return .clear
        case .charcoal: return Color(rgb: 0x2D2928)
        case .oak: return Color(rgb: 0xA07852)
        case .gold: return Color(rgb: 0xB19151)
        }
    }
}

struct FramedPrint: View {
    let shelf: Bookshelf
    let id: String
    let frame: Exhibition.Frame

    var body: some View {
        let page = Artwork.page(id: id)
        let ratio = (page?.paper.width ?? 360) / max(1, page?.paper.height ?? 480)
        LinkedPrint(shelf: shelf, id: id, radius: 0)
            .aspectRatio(ratio, contentMode: .fit)
            .padding(frame == .none ? 0 : 8)
            .background(Color(rgb: 0xFFFCF6))
            .padding(frame == .none ? 0 : 5)
            .background(frame.color)
            .shadow(color: .black.opacity(0.20), radius: 6, y: 5)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(page?.title ?? "Unavailable page")
    }
}

struct ExhibitionWall: View {
    let shelf: Bookshelf
    let show: Exhibition
    let pages: [String]

    var body: some View {
        GeometryReader { geo in
            let pair = pages.count == 2
            let vertical = pair && geo.size.height > geo.size.width * 1.38
            let columns = pages.count > 1 && !vertical ? 2 : 1
            let rows = max(1, (pages.count + columns - 1) / columns)
            let inset = min(26, min(geo.size.width, geo.size.height) * 0.06)
            let height = max(1, (geo.size.height - CGFloat(rows + 1) * inset) / CGFloat(rows))
            VStack(spacing: inset) {
                ForEach(0..<rows, id: \.self) { row in
                    HStack(spacing: inset) {
                        ForEach(Array(pages.dropFirst(row * columns).prefix(columns)), id: \.self) { id in
                            FramedPrint(shelf: shelf, id: id, frame: show.frame)
                                .frame(maxWidth: .infinity, maxHeight: height)
                        }
                    }
                    .frame(maxWidth: .infinity).frame(height: height)
                }
            }
            .padding(inset)
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .background(show.wall.color)
        .clipped()
    }
}

struct ExhibitionDesigner: View {
    let shelf: Bookshelf
    let original: Exhibition?
    @State private var work: Exhibition
    @State private var options = Options.style
    @State private var confirming = false
    @State private var reviewing = false
    @Environment(\.dappleTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.dynamicTypeSize) private var type

    enum Options: String, CaseIterable { case style = "Presentation", pages = "Artworks" }

    init(shelf: Bookshelf, original: Exhibition?, initial: Exhibition) {
        self.shelf = shelf
        self.original = original
        _work = State(initialValue: initial)
    }

    private var available: [Artwork] {
        shelf.catalog.available.filter { shelf.catalog[$0].finished || original?.pages.contains($0.id) == true }
    }

    private var premium: Bool {
        !shelf.access.premium
            && (original?.frame != work.frame || original?.wall != work.wall || original?.layout != work.layout)
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                if geo.size.width >= 800 && geo.size.width > geo.size.height && !type.isAccessibilitySize {
                    HStack(spacing: 0) {
                        presentation
                        ScrollView { tools }.frame(width: min(410, geo.size.width * 0.44))
                    }
                } else {
                    ScrollView {
                        VStack(spacing: 0) {
                            presentation.frame(height: min(465, max(240, geo.size.height * 0.42)))
                            tools
                        }
                        .frame(maxWidth: 750).frame(maxWidth: .infinity)
                    }
                    .scrollDismissesKeyboard(.interactively)
                }
            }
            .creativePage("Design exhibition", theme: theme)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { confirming = true } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Preview") { reviewing = true }
                        .disabled(work.pages.isEmpty)
                        .accessibilityIdentifier("exhibition-preview")
                }
            }
            .navigationDestination(isPresented: $reviewing) {
                VStack(spacing: 12) {
                    PrintReader(shelf: shelf, item: .exhibit(work), paint: nil)
                    if premium {
                        FeaturePreview(shelf: shelf, feature: .exhibition).padding(.horizontal, 18)
                    } else {
                        if !work.title.hasContent {
                            Text("Give your exhibition a title to save it.").font(.footnote)
                        }
                        StudioAction(title: "Save exhibition", symbol: "checkmark", primary: true, perform: save)
                            .disabled(!work.title.hasContent || shelf.collection.saving)
                            .frame(maxWidth: 430).padding(.horizontal, 16)
                            .accessibilityIdentifier("save-exhibition")
                    }
                    StoreStatus(store: shelf.collection).padding(.horizontal, 16)
                }
                .padding(.bottom, 12)
                .creativePage(work.title.hasContent ? work.title : "Preview", theme: theme)
            }
        }
        .interactiveDismissDisabled()
        .confirmationDialog(
            "Discard these exhibition changes?", isPresented: $confirming, titleVisibility: .visible
        ) {
            Button("Discard changes", role: .destructive) { dismiss() }
        }
    }

    private var presentation: some View {
        ExhibitionWall(shelf: shelf, show: work, pages: Array(work.pages.prefix(work.layout.size)))
            .animation(reduced ? nil : GleamMotion.disclosure, value: work.layout)
            .sensoryFeedback(.selection, trigger: work.frame) { old, new in old != new && shelf.kit.haptics }
            .overlay {
                if work.pages.isEmpty {
                    Text("Choose artwork below").foregroundStyle(work.wall == .dusk ? Color.white : .black)
                }
            }
    }

    private var tools: some View {
        VStack(alignment: .leading, spacing: 20) {
            TextField("Exhibition title", text: $work.title)
                .font(.system(.title2, design: .serif, weight: .bold))
                .frame(minHeight: 48)
                .accessibilityIdentifier("exhibition-title")
            Picker("Design", selection: $options) {
                ForEach(Options.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            if options == .style {
                Text("Arrangement").font(.headline)
                Picker("Arrangement", selection: $work.layout) {
                    ForEach(Exhibition.Layout.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                Text("Wall").font(.headline)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 8)], spacing: 10) {
                    ForEach(Exhibition.Wall.allCases, id: \.self) { wall in
                        Button {
                            work.wall = wall
                        } label: {
                            VStack(spacing: 7) {
                                Circle().fill(wall.color).frame(width: 42, height: 42)
                                    .overlay(Circle().strokeBorder(.primary.opacity(0.22)))
                                    .padding(3)
                                    .overlay {
                                        if work.wall == wall { Circle().strokeBorder(.primary, lineWidth: 2) }
                                    }
                                Text(wall.rawValue).font(.caption)
                            }
                        }
                        .accessibilityAddTraits(work.wall == wall ? .isSelected : [])
                    }
                }
                HStack {
                    Text("Frame").font(.headline)
                    Spacer()
                    Picker("Frame", selection: $work.frame) {
                        ForEach(Exhibition.Frame.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.menu).frame(minHeight: 44)
                }
            } else {
                NavigationLink {
                    ArrangePages(shelf: shelf, pages: $work.pages)
                } label: {
                    Label("Arrange artworks", systemImage: "arrow.up.arrow.down").frame(minHeight: 44)
                }
                PrintPicker(shelf: shelf, pages: available, selected: work.pages) { id in
                    if work.pages.contains(id) { work.pages.removeAll { $0 == id } } else { work.pages.append(id) }
                }
            }
        }
        .padding(18)
    }

    private func save() {
        let value = work, old = original, access = shelf.access
        Task {
            if await shelf.collection.change({ try $0.save(value, replacing: old, access: access) }) {
                dismiss()
            }
        }
    }
}
