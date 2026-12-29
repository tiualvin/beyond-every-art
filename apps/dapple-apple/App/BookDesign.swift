import SwiftUI

/// A narrow reflected highlight and a recessed hinge bind the print on its
/// left edge. The right corners keep the softer curve of a closed book.
private struct CoverBinding: ViewModifier {
    let finish: CreativeShelf.Finish

    private var tint: Color {
        switch finish {
        case .natural: return .clear
        case .walnut: return Color(rgb: 0x633B27).opacity(0.60)
        case .ash: return Color(rgb: 0xD3D3D9).opacity(0.55)
        }
    }

    func body(content: Content) -> some View {
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: 3, bottomLeadingRadius: 3, bottomTrailingRadius: 14, topTrailingRadius: 14,
            style: .continuous)
        content
            .overlay {
                GeometryReader { geo in
                    let binding = min(26, geo.size.width * 0.11)
                    ZStack(alignment: .leading) {
                        tint.frame(width: binding * 0.72)
                        LinearGradient(
                            stops: [
                                .init(color: .black.opacity(0.25), location: 0),
                                .init(color: .white.opacity(0.38), location: 0.24),
                                .init(color: .white.opacity(0.09), location: 0.52),
                                .init(color: .black.opacity(0.36), location: 0.72),
                                .init(color: .white.opacity(0.13), location: 0.82),
                                .init(color: .clear, location: 1),
                            ], startPoint: .leading, endPoint: .trailing
                        )
                        .frame(width: binding)
                    }
                }
                .allowsHitTesting(false)
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(.primary.opacity(0.12), lineWidth: 0.7).allowsHitTesting(false))
            .shadow(color: .black.opacity(0.16), radius: 5, x: 1, y: 4)
    }
}

/// Use the actual first print for a collection and the saved jacket for a
/// personal book. Every cover occupies the same portrait rectangle.
struct VolumeCover: View {
    let shelf: Bookshelf
    let volume: ShelfVolume
    var finish: CreativeShelf.Finish? = nil

    var body: some View {
        let style = finish ?? shelf.collection.value.finish
        Group {
            switch volume {
            case .personal(let book):
                BookJacket(shelf: shelf, book: book, ratio: StudioLayout.coverRatio, finish: style)
            case .collection(let group):
                if let page = group.pages.first {
                    PageImage(shelf: shelf, page: page)
                        .aspectRatio(StudioLayout.coverRatio, contentMode: .fit)
                        .modifier(CoverBinding(finish: style))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

struct VolumeLabel: View {
    let shelf: Bookshelf
    let volume: ShelfVolume

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VolumeCover(shelf: shelf, volume: volume)
            Text(volume.title)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.leading)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
    }
}

/// Keep the type and the spine proportional to the actual book. The shelf also
/// exposes the full title as native accessible text independently of this art.
struct BookJacket: View {
    let shelf: Bookshelf
    let book: ArtBook
    var ratio: CGFloat = 0.72
    var finish: CreativeShelf.Finish = .natural
    private var typeface: Font.Design {
        switch book.cover.typeface {
        case .classic: return .serif
        case .modern: return .default
        case .playful: return .rounded
        }
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let foil = Color(rgb: 0xFFF0C8)
            let cover = RoundedRectangle(cornerRadius: w * 0.035, style: .continuous)
            ZStack(alignment: .topLeading) {
                cover.fill(Color(rgb: book.cover.ink))
                cover.fill(Color(rgb: 0xF1E4CF)).padding(.vertical, h * 0.009)
                ZStack {
                    BindingMaterial(design: book.cover)
                    RoundedRectangle(cornerRadius: w * 0.017)
                        .strokeBorder(foil.opacity(0.58), lineWidth: max(0.65, w * 0.005))
                        .padding(.leading, w * 0.116).padding(.trailing, w * 0.073).padding(.vertical, h * 0.06)
                    VStack(spacing: h * 0.04) {
                        Text(book.title.hasContent ? book.title : "My book")
                            .font(.system(size: w * 0.14, weight: .medium, design: typeface))
                            .foregroundStyle(foil)
                            .multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.5)
                            .frame(maxWidth: .infinity)
                        if let id = book.cover.artworkID {
                            LinkedPrint(shelf: shelf, id: id, radius: 1)
                                .frame(width: w * 0.46, height: h * 0.37)
                                .overlay(Rectangle().stroke(foil, lineWidth: max(1, w * 0.008)))
                        } else {
                            Image(systemName: "leaf")
                                .font(.system(size: w * 0.24, weight: .light))
                                .foregroundStyle(foil)
                        }
                        if book.cover.ornament {
                            HStack(spacing: w * 0.04) {
                                Rectangle().frame(width: w * 0.12, height: 1)
                                Image(systemName: "water.waves").font(.system(size: w * 0.11))
                                Rectangle().frame(width: w * 0.12, height: 1)
                            }
                            .foregroundStyle(foil)
                        }
                    }
                    .padding(.leading, w * 0.16).padding(.trailing, w * 0.116).padding(.vertical, h * 0.1)
                }
                .frame(width: w, height: h * 0.964)
                .clipShape(cover)
                .shadow(color: .black.opacity(0.22), radius: 1.5, y: 1.5)
            }
        }
        .aspectRatio(ratio, contentMode: .fit)
        .modifier(CoverBinding(finish: finish))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(book.title.hasContent ? book.title : "Untitled book")
        .accessibilityValue(book.pages.count == 1 ? "1 page" : "\(book.pages.count) pages")
    }
}

struct BindingMaterial: View {
    let design: CoverDesign
    var body: some View {
        Color(rgb: design.ink)
            .overlay {
                Canvas { context, size in
                    let width = size.width, height = size.height
                    guard width > 0, height > 0 else { return }
                    switch design.paper {
                    case .smooth: break
                    case .linen:
                        var weave = Path()
                        for i in stride(from: CGFloat.zero, to: max(width, height), by: 3) {
                            weave.move(to: CGPoint(x: i, y: 0))
                            weave.addLine(to: CGPoint(x: i, y: height))
                            weave.move(to: CGPoint(x: 0, y: i))
                            weave.addLine(to: CGPoint(x: width, y: i))
                        }
                        context.stroke(weave, with: .color(.white.opacity(0.13)), lineWidth: 0.65)
                    case .marbled:
                        for i in -8...28 {
                            let y = height * CGFloat(i) / 21
                            var strand = Path()
                            strand.move(to: CGPoint(x: 0, y: y))
                            strand.addCurve(
                                to: CGPoint(x: width, y: y - height * 0.12),
                                control1: CGPoint(x: width * 0.25, y: y + height * 0.48),
                                control2: CGPoint(x: width * 0.6, y: y - height * 0.5))
                            context.stroke(
                                strand, with: .color(.white.opacity(0.12)), lineWidth: i % 3 == 0 ? 3 : 0.8)
                        }
                    }
                }
            }
            .overlay {
                LinearGradient(
                    colors: [.white.opacity(0.04), .clear, .black.opacity(0.1)],
                    startPoint: .topLeading, endPoint: .bottomTrailing)
            }
    }
}

struct PrintPicker: View {
    let shelf: Bookshelf
    let pages: [Artwork]
    let selected: [String]
    let select: (String) -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let minWidth: CGFloat = type.isAccessibilitySize ? 210 : 120
        LazyVGrid(columns: [GridItem(.adaptive(minimum: minWidth), spacing: 14, alignment: .top)], spacing: 18) {
            ForEach(pages) { page in
                let active = selected.firstIndex(of: page.id)
                Button {
                    select(page.id)
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        GalleryPaper(shelf: shelf, page: page, radius: 10, inset: 2)
                            .aspectRatio(0.79, contentMode: .fit)
                            .overlay {
                                if active != nil {
                                    RoundedRectangle(cornerRadius: 10).strokeBorder(.primary, lineWidth: 2)
                                }
                            }
                            .overlay(alignment: .topTrailing) {
                                if let order = active {
                                    Text(String(order + 1))
                                        .font(.footnote.bold().monospacedDigit())
                                        .foregroundStyle(Color(uiColor: .systemBackground))
                                        .padding(8).background(Color.primary, in: Circle())
                                        .padding(5)
                                }
                            }
                        Text(page.title).font(.headline).multilineTextAlignment(.leading)
                        if shelf.catalog[page].finished {
                            Text("Finished").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressFeedback(pressedScale: 0.98))
                .accessibilityLabel(page.title)
                .accessibilityValue(active.map { "Page \($0 + 1)" } ?? "")
                .accessibilityAddTraits(active == nil ? [] : .isSelected)
                .accessibilityIdentifier("pick-" + page.id)
            }
        }
    }
}

struct ArrangePages: View {
    let shelf: Bookshelf
    @Binding var pages: [String]
    @Environment(\.dappleTheme) private var theme

    var body: some View {
        List {
            ForEach(pages, id: \.self) { id in
                HStack(spacing: 12) {
                    LinkedPrint(shelf: shelf, id: id).frame(width: 56, height: 74)
                    Text(Artwork.page(id: id)?.title ?? "Page unavailable").font(.headline)
                }
                .accessibilityAction(named: "Move up") { move(id, by: -1) }
                .accessibilityAction(named: "Move down") { move(id, by: 1) }
            }
            .onMove { source, target in pages.move(fromOffsets: source, toOffset: target) }
            .onDelete { offsets in pages.remove(atOffsets: offsets) }
        }
        .listStyle(.plain)
        .environment(\.editMode, .constant(.active))
        .creativePage("Arrange pages", theme: theme)
    }

    private func move(_ id: String, by offset: Int) {
        if let index = pages.firstIndex(of: id), pages.indices.contains(index + offset) {
            pages.swapAt(index, index + offset)
        }
    }
}
