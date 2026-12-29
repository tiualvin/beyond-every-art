import SwiftUI

struct SettingsView: View {
    let shelf: Bookshelf
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.dappleTheme) private var theme
    @State private var about = false
    @State private var palettes = false

    private var appearances: [Appearance] {
        Appearance.allCases.filter { shelf.offersTestAds || shelf.catalog.permits($0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Appearance").font(.headline).accessibilityAddTraits(.isHeader)
                LazyVGrid(
                    columns: Array(
                        repeating: GridItem(.flexible(), spacing: 12, alignment: .top),
                        count: type.isAccessibilitySize ? 2 : 3),
                    spacing: 16
                ) {
                    ForEach(appearances, id: \.self) { choice in
                        ThemeButton(shelf: shelf, choice: choice)
                    }
                }
                if shelf.offersTestAds && !shelf.catalog.permits(Appearance.dawn) {
                    Button {
                        shelf.reward = .dawnAndDusk
                    } label: {
                        Label("Unlock Dawn & Dusk with a simulated ad", systemImage: "lock")
                            .font(.subheadline.weight(.medium))
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    }
                    .accessibilityIdentifier("offer-dawn-and-dusk")
                }
            }

            group("Drawing") {
                if type >= .xLarge {
                    VStack(alignment: .leading, spacing: 8) {
                        modeLabel; modePicker
                    }
                    .padding(.vertical, 8)
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            modeLabel.fixedSize(); Spacer(); modePicker.frame(width: 158)
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            modeLabel; modePicker
                        }
                    }
                    .frame(minHeight: 54)
                }
                Divider()
                Toggle(isOn: preference(\.tips)) {
                    Label("Gesture tips", systemImage: "hand.draw")
                }
                .frame(minHeight: 54)
                .accessibilityIdentifier("gesture-tips")
                Divider()
                Toggle(isOn: preference(\.haptics)) {
                    Label("Haptic feedback", systemImage: "waveform")
                }
                .frame(minHeight: 54)
                .accessibilityIdentifier("haptic-feedback")
            }

            group("Color tools") {
                NavigationLink(value: GalleryDestination.palettes) {
                    HStack {
                        Label("My palettes", systemImage: "swatchpalette")
                        Spacer()
                        Image(systemName: "chevron.forward").font(.footnote.bold())
                    }
                    .frame(minHeight: 54)
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("my-palettes")
                Divider()
                Button {
                    palettes = true
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Label("Starting palette", systemImage: "paintpalette")
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote.bold())
                        }
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 12) {
                                PaletteDots(index: shelf.kit.palette)
                                paletteName
                            }
                            paletteName
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Starting palette")
                .accessibilityValue(Palette.all[shelf.kit.palette].name)
                .accessibilityIdentifier("starting-palette")
                .popover(isPresented: $palettes) {
                    PaletteChoices(shelf: shelf)
                }
                Divider()
                LabeledContent {
                    Text("This device")
                } label: {
                    Label("Saved pages", systemImage: "folder")
                }
                .frame(minHeight: 54)
            }

            #if DEBUG
                group("Premium preview") {
                    Toggle(isOn: Binding(get: { shelf.previewPremium }, set: { shelf.previewPremium = $0 })) {
                        Label("Try Premium", systemImage: "paintbrush.pointed")
                    }
                    .frame(minHeight: 54)
                    .accessibilityIdentifier("preview-premium")
                    Text(
                        "Test for this session only, with no purchase. Free includes two books, three palettes, journal history and finished art. Turning this off keeps everything you made."
                    )
                    .font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true).padding(.bottom, 12)
                }
            #endif

            Button {
                about = true
            } label: {
                HStack {
                    Label("About Gleam", systemImage: "info.circle")
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.bold())
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 58)
                .background(theme.panel, in: RoundedRectangle(cornerRadius: 18))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("about-dapple")
            .sheet(isPresented: $about) {
                AboutGleam().presentationDetents([.medium, .large])
            }
        }
    }

    private func preference(_ path: WritableKeyPath<BrushKit, Bool>) -> Binding<Bool> {
        Binding(
            get: { shelf.kit[keyPath: path] },
            set: { value in shelf.editKit { $0[keyPath: path] = value } })
    }

    private var modeLabel: some View {
        Label("Default mode", systemImage: "rectangle.portrait.on.rectangle.portrait")
            .fixedSize(horizontal: false, vertical: true)
    }

    private var modePicker: some View {
        HStack(spacing: 0) {
            ForEach([false, true], id: \.self) { fixed in
                let selected = fixed == shelf.kit.fixed
                Button {
                    shelf.editKit { $0.fixed = fixed }
                } label: {
                    Text(fixed ? "Fixed" : "Paper")
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(selected ? theme.background : Color.clear, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier(fixed ? "default-fixed" : "default-paper")
            }
        }
        .padding(3)
        .background(theme.accent.opacity(0.10), in: Capsule())
    }

    private var paletteName: some View {
        Text(Palette.all[shelf.kit.palette].name).font(.subheadline).foregroundStyle(.secondary)
    }

    private func group<Content: View>(_ title: String, @ViewBuilder rows: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 2, content: rows)
                .padding(.horizontal, 16).padding(.vertical, 4)
                .background(theme.panel, in: RoundedRectangle(cornerRadius: 18))
        }
    }
}

private struct ThemeButton: View {
    let shelf: Bookshelf
    let choice: Appearance
    @Environment(\.dappleTheme) private var theme

    var body: some View {
        let selected = shelf.kit.appearance == choice
        let locked = !shelf.catalog.permits(choice)
        Button {
            if locked { shelf.reward = .dawnAndDusk } else { shelf.editKit { $0.appearance = choice } }
        } label: {
            VStack(spacing: 7) {
                ThemePreview(shelf: shelf, choice: choice)
                    .overlay(
                        RoundedRectangle(cornerRadius: 15).strokeBorder(
                            selected ? theme.accent : Color.primary.opacity(0.18), lineWidth: selected ? 3 : 1))
                HStack(spacing: 4) {
                    if locked { Image(systemName: "lock.fill") }
                    if selected { Image(systemName: "checkmark") }
                    Text(choice.rawValue)
                }
                .font(.subheadline.weight(selected ? .bold : .medium))
                .foregroundStyle(selected ? theme.accent : Color.primary)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .buttonStyle(PressFeedback())
        .accessibilityLabel(choice.rawValue)
        .accessibilityValue(locked ? "Locked. Simulated ad unlocks Dawn and Dusk." : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("theme-" + choice.rawValue.lowercased())
    }
}

struct ThemePreview: View {
    let shelf: Bookshelf
    let choice: Appearance

    var body: some View {
        Color.clear.aspectRatio(1.04, contentMode: .fit)
            .overlay {
                if choice == .system {
                    sample(.light).overlay {
                        sample(.dark).mask {
                            HStack(spacing: 0) {
                                Color.clear
                                Color.black
                            }
                        }
                    }
                } else {
                    sample(choice)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 15))
            .accessibilityHidden(true)
    }

    // Resolve semantic colors inside the candidate scheme, independently of
    // the currently selected appearance. System shows both halves together.
    private func sample(_ theme: Appearance) -> some View {
        VStack(spacing: 5) {
            Image(systemName: "house.fill")
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(theme.accent)
                .padding(.leading, 5)
                .frame(maxWidth: .infinity, minHeight: 12, alignment: .leading)
                .background(theme.panel, in: Capsule())
            PageImage(shelf: shelf, page: .bakeryNap)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            HStack(spacing: 4) {
                ForEach(Palette.all[shelf.kit.palette].colors.prefix(4), id: \.self) { color in
                    Circle().fill(Color(rgb: color)).frame(width: 8, height: 8)
                }
            }
            .frame(maxWidth: .infinity).padding(.vertical, 3)
            .background(theme.deskColor.map { Color(rgb: $0) } ?? theme.panel, in: Capsule())
        }
        .padding(8)
        .background(theme.background)
        .environment(\.colorScheme, theme.scheme ?? .light)
    }
}

private struct PaletteDots: View {
    let index: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Palette.all[index].colors, id: \.self) { rgb in
                Circle().fill(Color(rgb: rgb)).frame(width: 14, height: 14)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct PaletteChoices: View {
    let shelf: Bookshelf
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text("Starting palette").font(.headline).accessibilityAddTraits(.isHeader)
                ForEach(Palette.all.indices, id: \.self) { index in
                    let selected = index == shelf.kit.palette
                    Button {
                        shelf.editKit { $0.startingPalette(index) }
                        dismiss()
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(Palette.all[index].name)
                                PaletteDots(index: index)
                            }
                            Spacer()
                            if selected { Image(systemName: "checkmark") }
                        }
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("starting-palette-\(index)")
                }
                SecondaryAction(title: "Done") { dismiss() }
            }
            .padding(20)
        }
        .frame(idealWidth: 340, idealHeight: 350)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

private struct AboutGleam: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    GleamMark()
                    Text("Gleam is a coloring book from Beyond Every Art.")
                        .font(.system(.title2, design: .serif, weight: .bold))
                    Text(
                        "Drawings, favorites and test unlocks stay on this device. Removing Gleam can remove your work."
                    )
                    Text("Your Library").font(.headline).accessibilityAddTraits(.isHeader)
                    Text(
                        "Choose Levels to browse by difficulty. Hold a drawing or tap its three dots to save it to Library, hide starter colors or mark it finished. Find unfinished and completed work under Library → Projects."
                    )
                    Text("On the page").font(.headline).accessibilityAddTraits(.isHeader)
                    Text(
                        "Tap the selected brush or hold it to choose a brush. Adjust remembers size and opacity for each brush. Pressure and Stay inside the lines apply across brushes."
                    )
                    Text(
                        "In Paper mode, pinch or twist with two fingers. Use Move to drag with one. Fill hides the controls. Tap the floating brush or tap with two fingers to bring them back, then choose Fit to see the whole page."
                    )
                    Text("Artwork").font(.headline).accessibilityAddTraits(.isHeader)
                    Text(
                        "Illustrations and line drawings from Beyond Every Art’s Dapple collection. Window Seat and Moonlit Story use covers reconstructed from the original design references."
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(22)
            }
            .navigationTitle("About Gleam")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
