import SwiftUI

struct MyPalettesView: View {
    let shelf: Bookshelf
    @Environment(\.dappleTheme) private var theme
    @State private var creating = false
    @State private var editing: PersonalPalette?
    @State private var deleting: PersonalPalette?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                StoreStatus(store: shelf.collection)
                if shelf.collection.loaded {
                    if shelf.collection.value.palettes.isEmpty {
                        PaletteStudy(colors: Palette.all[shelf.kit.palette].colors)
                            .frame(height: 230)
                        Text("Mix a palette of your own").studioHeading()
                        Text("Save up to seven colors together. Find them in the palette menu when you color.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(shelf.collection.value.palettes) { item in
                        VStack(alignment: .leading, spacing: 10) {
                            Button {
                                editing = item
                            } label: {
                                PaletteStudy(colors: item.colors).frame(height: 138)
                            }
                            .buttonStyle(PressFeedback(pressedScale: 0.985))
                            .accessibilityLabel("Edit " + item.title)
                            HStack {
                                Text(item.title).font(.system(.title3, design: .serif, weight: .bold))
                                Spacer()
                                Menu {
                                    Button("Edit") { editing = item }
                                    Button("Delete palette", role: .destructive) { deleting = item }
                                } label: {
                                    Image(systemName: "ellipsis").frame(width: 44, height: 44)
                                }
                                .accessibilityLabel("Options for " + item.title)
                            }
                            PaintDots(colors: item.colors)
                        }
                    }
                    StudioAction(title: "New palette", symbol: "plus", primary: true) { creating = true }
                        .accessibilityIdentifier("new-palette")
                }
            }
            .frame(maxWidth: 620).padding(18).frame(maxWidth: .infinity)
        }
        .creativePage("My palettes", theme: theme)
        .fullScreenCover(isPresented: $creating) { PaletteDesigner(shelf: shelf) }
        .fullScreenCover(item: $editing) { original in PaletteDesigner(shelf: shelf, original: original) }
        .confirmationDialog(
            "Remove this palette? Your drawings keep their colors.",
            isPresented: Binding(
                get: { deleting != nil }, set: { if !$0 { deleting = nil } }
            ), titleVisibility: .visible, presenting: deleting
        ) { item in
            Button("Delete palette", role: .destructive) {
                Task { await shelf.collection.change { try $0.remove(item) } }
            }
        }
    }
}

struct PaletteStudy: View {
    let colors: [UInt32]
    var body: some View {
        Canvas { context, size in
            guard let first = colors.first else { return }
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(rgb: first)))
            let step = size.width / CGFloat(max(1, colors.count))
            for (index, ink) in colors.enumerated().dropFirst() {
                let x = CGFloat(index) * step
                let h = size.height
                var band = Path()
                band.move(to: CGPoint(x: x, y: 0))
                band.addCurve(
                    to: CGPoint(x: x, y: h),
                    control1: CGPoint(x: x - step * 0.9, y: h * 0.34),
                    control2: CGPoint(x: x + step * 0.9, y: h * 0.66))
                band.addLine(to: CGPoint(x: size.width, y: h))
                band.addLine(to: CGPoint(x: size.width, y: 0))
                band.closeSubpath()
                context.fill(band, with: .color(Color(rgb: ink)))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityLabel(colors.map(SwatchName.describe).joined(separator: ", "))
    }
}

private struct PaletteDesigner: View {
    let shelf: Bookshelf
    let original: PersonalPalette?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dappleTheme) private var theme
    @Environment(\.self) private var environment
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var work: PersonalPalette
    @State private var selected = 0
    @State private var busy = false
    @State private var failed = false
    @State private var extra: CreativeAccess.Extra?
    @State private var previous: [UInt32]?
    @State private var confirming = false

    init(shelf: Bookshelf, original: PersonalPalette? = nil) {
        self.shelf = shelf
        self.original = original
        let initial = PersonalPalette(colors: Array(Palette.all[shelf.kit.palette].colors.prefix(4)))
        _work = State(initialValue: original ?? initial)
    }

    private var limit: CreativeAccess.Extra? {
        guard !shelf.access.premium else { return nil }
        if original == nil && shelf.collection.value.palettes.count >= CreativeAccess.freePalettes {
            return .palettes
        }
        return extra
    }

    private var finished: [Artwork] {
        shelf.catalog.available.filter { shelf.catalog[$0].finished && !shelf.catalog[$0].needsReview }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    TextField("Palette name", text: $work.title)
                        .font(.system(.title, design: .serif, weight: .bold))
                        .frame(minHeight: 50).accessibilityIdentifier("palette-title")
                    PaletteStudy(colors: work.colors).frame(height: 206)
                    swatches
                    if work.colors.indices.contains(selected) {
                        controls
                        if Set(work.colors).count < work.colors.count {
                            Text("Choose a different shade for each swatch.").foregroundStyle(.secondary)
                        }
                    }
                    Divider()
                    inspiration
                    if let limit { FeaturePreview(shelf: shelf, feature: limit) }
                    StoreStatus(store: shelf.collection)
                }
                .frame(maxWidth: 580).padding(18).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .creativePage(original == nil ? "New palette" : "Edit palette", theme: theme)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { confirming = true } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(
                            limit != nil || !work.title.hasContent || busy || shelf.collection.saving
                                || Set(work.colors).count != work.colors.count
                        )
                        .accessibilityIdentifier("palette-save")
                }
            }
        }
        .interactiveDismissDisabled()
        .confirmationDialog("Discard palette changes?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Discard changes", role: .destructive) { dismiss() }
        }
    }

    private var swatches: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 6)], spacing: 8) {
            ForEach(work.colors.indices, id: \.self) { position in
                Button {
                    selected = position
                } label: {
                    ColorDisc(color: work.colors[position], selected: selected == position, diameter: 40)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(SwatchName.describe(work.colors[position]))
                .accessibilityAddTraits(position == selected ? .isSelected : [])
            }
            if work.colors.count < PersonalPalette.maximum {
                Button {
                    var shade = Mixer(work.colors.last ?? 0xFA7088)
                    shade.hue += 0.08
                    shade.saturation = max(0.38, shade.saturation)
                    shade.brightness = max(0.5, shade.brightness)
                    work.colors.append(shade.color)
                    selected = work.colors.count - 1
                } label: {
                    Image(systemName: "plus").frame(width: 44, height: 44)
                        .background(theme.panel, in: Circle())
                }
                .accessibilityLabel("Add swatch")
            }
        }
        .buttonStyle(PressFeedback())
        .sensoryFeedback(.selection, trigger: selected) { old, new in old != new && shelf.kit.haptics }
    }

    private var pigment: Binding<Color> {
        Binding {
            Color(rgb: work.colors.indices.contains(selected) ? work.colors[selected] : 0)
        } set: { value in
            guard work.colors.indices.contains(selected) else { return }
            let resolved = value.resolve(in: environment)
            func byte(_ v: Float) -> UInt32 {
                guard v.isFinite else { return 0 }
                return UInt32((min(1, max(0, v)) * 255).rounded())
            }
            work.colors[selected] = (byte(resolved.red) << 16) | (byte(resolved.green) << 8) | byte(resolved.blue)
        }
    }

    private var controls: some View {
        VStack(spacing: 12) {
            ColorPicker("Mix color", selection: pigment, supportsOpacity: false).frame(minHeight: 48)
            HStack {
                Button {
                    shift(-1)
                } label: {
                    Image(systemName: "arrow.left").frame(width: 44, height: 44)
                }
                .disabled(selected == 0).accessibilityLabel("Move earlier")
                Button {
                    shift(1)
                } label: {
                    Image(systemName: "arrow.right").frame(width: 44, height: 44)
                }
                .disabled(selected == work.colors.count - 1).accessibilityLabel("Move later")
                Spacer()
                Button(role: .destructive) {
                    guard work.colors.count > 1 else { return }
                    work.colors.remove(at: selected)
                    selected = min(selected, work.colors.count - 1)
                } label: {
                    Image(systemName: "minus.circle").frame(width: 44, height: 44)
                }
                .disabled(work.colors.count < 2).accessibilityLabel("Remove swatch")
            }
        }
    }

    private var inspiration: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Explore colors").studioHeading()
            Menu {
                Button("Neighboring hues") { harmonize(false) }
                Button("Complementary hues") { harmonize(true) }
            } label: {
                Label("Try a harmony", systemImage: "circle.hexagongrid").frame(minHeight: 44)
            }
            if !finished.isEmpty {
                Menu {
                    ForEach(finished) { page in Button(page.title) { extract(page) } }
                } label: {
                    Label("Sample a finished drawing", systemImage: "eyedropper").frame(minHeight: 44)
                }
            }
            if busy { ProgressView() }
            if failed { Text("No distinct colors found. Try a different drawing.").font(.subheadline) }
            if let previous {
                Button("Restore my colors") {
                    work.colors = previous
                    selected = 0
                    self.previous = nil
                    extra = nil
                }.frame(minHeight: 44)
            }
        }
        .disabled(busy)
    }

    private func shift(_ offset: Int) {
        let next = selected + offset
        guard work.colors.indices.contains(next) else { return }
        withAnimation(reduced ? nil : GleamMotion.selection) {
            work.colors.swapAt(selected, next)
            selected = next
        }
    }

    private func harmonize(_ complementary: Bool) {
        guard work.colors.indices.contains(selected) else { return }
        apply(PaletteWorkshop.harmony(from: work.colors[selected], complementary: complementary), feature: .harmony)
    }

    private func extract(_ page: Artwork) {
        busy = true
        Task {
            let colors = await shelf.previews.palette(for: page, summary: shelf.catalog[page], access: shelf.access)
            busy = false
            failed = colors.isEmpty
            if !failed { apply(colors, feature: .extraction) }
        }
    }

    private func apply(_ colors: [UInt32], feature: CreativeAccess.Extra) {
        if previous == nil { previous = work.colors }
        failed = false
        work.colors = colors
        selected = 0
        extra = feature
    }

    private func save() {
        let value = work, old = original, access = shelf.access, feature = extra
        Task {
            if await shelf.collection.change({ data in
                try data.save(
                    value, replacing: old, access: access, extracted: feature == .extraction,
                    harmony: feature == .harmony)
            }) {
                dismiss()
            }
        }
    }
}
