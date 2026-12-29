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
            let workspace = CoverWorkspace(viewport: geo.size, accessibility: type.isAccessibilitySize)
            if let panel = workspace.panelWidth {
                HStack(spacing: 0) {
                    worktable(width: workspace.jacketWidth)
                    ScrollView {
                        VStack(spacing: 8) {
                            controls
                            if tool != .art, workspace.artworkHeight > 0 {
                                artPreview(height: workspace.artworkHeight)
                            }
                        }
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(width: panel)
                    .accessibilityIdentifier("cover-inspector")
                }
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        worktable(width: workspace.jacketWidth)
                            .frame(height: workspace.jacketWidth / 0.72 + 48)
                        controls
                    }
                    .frame(maxWidth: 680).frame(maxWidth: .infinity)
                }
            }
        }
        .creativePage("Design cover", theme: theme)
    }

    private func worktable(width: CGFloat) -> some View {
        BookJacket(shelf: shelf, book: book)
            .frame(width: width, height: width / 0.72)
            .accessibilityIdentifier("cover-preview")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.panel)
            .animation(reduced ? nil : GleamMotion.page, value: book.cover)
            .sensoryFeedback(.selection, trigger: book.cover) { old, new in
                old != new && shelf.kit.haptics
            }
    }

    private var availablePages: [Artwork] {
        book.pages.compactMap { Artwork.page(id: $0) }.filter { shelf.catalog.permits($0) }
    }

    /// A closer look at the print without changing the cover. A suggested
    /// page is only attached when explicitly chosen in Art.
    @ViewBuilder private func artPreview(height: CGFloat) -> some View {
        let assigned = availablePages.first { $0.id == book.cover.artworkID }
        if let page = assigned ?? availablePages.first {
            Button {
                tool = .art
            } label: {
                VStack(spacing: 14) {
                    LinkedPrint(shelf: shelf, id: page.id, radius: 8)
                        .frame(width: height * 0.76, height: height)
                        .shadow(color: .black.opacity(0.12), radius: 7, y: 4)
                    HStack(spacing: 6) {
                        Text(assigned == nil ? "Choose cover art" : page.title)
                            .font(.subheadline.weight(.medium))
                        Image(systemName: "chevron.forward").font(.caption.bold())
                    }
                    .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressFeedback(pressedScale: 0.985))
            .accessibilityLabel(assigned == nil ? "Choose cover art" : "Change cover art")
            .accessibilityValue(page.title)
            .accessibilityIdentifier("cover-art-preview")
            .padding(.horizontal, 18)
            .padding(.bottom, 22)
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
            pages: availablePages,
            selected: book.cover.artworkID.map { [$0] } ?? []
        ) { id in
            book.cover.artworkID = book.cover.artworkID == id ? nil : id
        }
    }
}
