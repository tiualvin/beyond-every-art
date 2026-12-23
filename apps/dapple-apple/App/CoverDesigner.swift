import SwiftUI

struct CoverDesigner: View {
    enum Tool: String, CaseIterable { case material = "Material", color = "Color", type = "Type", art = "Art" }
    let shelf: Bookshelf
    @Binding var book: ArtBook
    @State private var tool = Tool.material
    @Environment(\.dappleTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width >= 720 && geo.size.width > geo.size.height && !type.isAccessibilitySize
            if wide {
                HStack(spacing: 0) {
                    worktable
                        .frame(width: geo.size.width * 0.52)
                    ScrollView { controls }
                        .frame(maxWidth: 520)
                }
                .frame(maxWidth: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        worktable.frame(height: min(510, max(240, geo.size.height * 0.52)))
                        controls
                    }
                    .frame(maxWidth: 680).frame(maxWidth: .infinity)
                }
            }
        }
        .creativePage("Design cover", theme: theme)
    }

    private var worktable: some View {
        BookJacket(shelf: shelf, book: book)
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.panel)
            .animation(reduced ? nil : GleamMotion.page, value: book.cover)
            .sensoryFeedback(.selection, trigger: book.cover) { old, new in
                old != new && shelf.kit.haptics
            }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 20) {
            ViewThatFits(in: .horizontal) {
                tools
                ScrollView(.horizontal) { tools }
            }
            switch tool {
            case .material: materials
            case .color: colors
            case .type: lettering
            case .art: artwork
            }
        }
        .padding(18)
    }

    private var tools: some View {
        HStack(spacing: 14) {
            ForEach(Tool.allCases, id: \.self) { option in
                Button {
                    tool = option
                } label: {
                    Text(option.rawValue)
                        .font(.subheadline.weight(option == tool ? .bold : .medium))
                        .fixedSize()
                        .frame(minWidth: 44, maxWidth: .infinity, minHeight: 44)
                        .overlay(alignment: .bottom) {
                            if tool == option { Capsule().fill(theme.accent).frame(height: 3) }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressFeedback())
                .accessibilityAddTraits(tool == option ? .isSelected : [])
                .accessibilityIdentifier("cover-" + option.rawValue.lowercased())
            }
        }
    }

    private var materials: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: type.isAccessibilitySize ? 140 : 78), spacing: 14)],
            spacing: 16
        ) {
            ForEach(CoverDesign.Paper.allCases, id: \.self) { paper in
                let active = book.cover.paper == paper
                Button {
                    book.cover.paper = paper
                } label: {
                    VStack(spacing: 8) {
                        BindingMaterial(design: CoverDesign(ink: book.cover.ink, paper: paper))
                            .frame(height: 76)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .padding(4)
                            .overlay {
                                if active {
                                    RoundedRectangle(cornerRadius: 16).strokeBorder(.primary, lineWidth: 2)
                                }
                            }
                        Text(paper.rawValue).font(.subheadline.weight(active ? .bold : .regular))
                    }
                }
                .accessibilityAddTraits(active ? .isSelected : [])
                .accessibilityIdentifier("cover-" + paper.rawValue.lowercased())
                .buttonStyle(PressFeedback())
            }
        }
    }

    private var colors: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 50), spacing: 8)], spacing: 12) {
            ForEach(CoverDesign.inks, id: \.self) { ink in
                Button {
                    book.cover.ink = ink
                } label: {
                    ColorDisc(color: ink, selected: ink == book.cover.ink, diameter: 46)
                        .frame(width: 48, height: 48)
                }
                .buttonStyle(PressFeedback())
                .accessibilityLabel(SwatchName.describe(ink))
                .accessibilityAddTraits(ink == book.cover.ink ? .isSelected : [])
            }
        }
    }

    @ViewBuilder private var lettering: some View {
        ForEach(CoverDesign.Typeface.allCases, id: \.self) { font in
            let face: Font.Design = font == .classic ? .serif : (font == .playful ? .rounded : .default)
            Button {
                book.cover.typeface = font
            } label: {
                HStack {
                    Text(font.rawValue).font(.system(.title2, design: face))
                    Spacer()
                    if book.cover.typeface == font { Image(systemName: "checkmark") }
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityAddTraits(font == book.cover.typeface ? .isSelected : [])
        }
        Toggle("Gold ornament", isOn: $book.cover.ornament).frame(minHeight: 44)
    }

    @ViewBuilder private var artwork: some View {
        Button {
            book.cover.artworkID = nil
        } label: {
            Label("Use the leaf motif", systemImage: "leaf").frame(minHeight: 44)
        }
        PrintPicker(
            shelf: shelf,
            pages: book.pages.compactMap { Artwork.page(id: $0) }.filter { shelf.catalog.permits($0) },
            selected: book.cover.artworkID.map { [$0] } ?? []
        ) { id in
            book.cover.artworkID = book.cover.artworkID == id ? nil : id
        }
    }
}
