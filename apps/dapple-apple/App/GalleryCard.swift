import SwiftUI

/// A small gallery image is a composite of the print and the user's marks.
/// The Library shows the complete sheet, straight and centered in its frame.
struct PageImage: View {
    let shelf: Bookshelf
    let page: Artwork
    var wholePage = false
    @Environment(\.printAnchor) private var anchor
    @State private var image: CGImage?
    @State private var loaded = ""

    var body: some View {
        let status = shelf.catalog[page]
        // Leave the same drawing onscreen until its replacement pixels arrive.
        // A different drawing or a changed recovery state must start clean.
        let identity = "\(page.id)-\(status.needsReview)-\(shelf.catalog.permits(page))"
        let key = "\(identity)-\(status.revision)"
        GeometryReader { frame in
            ZStack {
                Color(rgb: 0xFFFBF2)
                if loaded == identity {
                    if let image {
                        picture(image, size: frame.size)
                    } else {
                        Image(systemName: "photo").foregroundStyle(Color.gray)
                    }
                }
            }
            .frame(width: frame.size.width, height: frame.size.height)
            .clipped()
        }
        .task(id: key) {
            let result = await shelf.previews.thumbnail(for: page, summary: status, access: shelf.access)
            guard !Task.isCancelled else { return }
            image = result
            loaded = identity
        }
        .accessibilityHidden(true)
    }

    private func picture(_ image: CGImage, size: CGSize) -> some View {
        let sx = size.width / CGFloat(image.width), sy = size.height / CGFloat(image.height)
        let fit = wholePage || page.kind == .drawing
        let scale = fit ? min(sx, sy) : max(sx, sy)
        let height = CGFloat(image.height) * scale
        // Keep the sleeping tabby in view even on a shallow landscape cover.
        let focalY: CGFloat = page == .bakeryNap ? 0.314 : 0.5
        let y =
            fit ? 0 : max((size.height - height) * 0.5, min((height - size.height) * 0.5, (0.5 - focalY) * height))
        return Image(decorative: image, scale: 1)
            .resizable().interpolation(.high)
            .frame(width: CGFloat(image.width) * scale, height: height)
            .locatePrint(page, image: image, at: anchor)
            .offset(y: y)
    }
}

struct PageActions: View {
    let shelf: Bookshelf
    let page: Artwork
    var origin: String? = nil

    var body: some View {
        let status = shelf.catalog[page]
        let favorite = shelf.kit.favorites.contains(page.id)
        Button {
            shelf.open(page, from: origin)
        } label: {
            Label(status.personal ? "Continue coloring" : "Start coloring", systemImage: "paintbrush")
        }
        Button {
            shelf.editKit { $0.toggleFavorite(page) }
        } label: {
            Label(
                favorite ? "Remove from Library" : "Save to Library",
                systemImage: favorite ? "heart.slash" : "heart")
        }
        .accessibilityIdentifier("favorite-" + page.id)
        if (status.personal || status.starter) && !status.needsReview {
            let reopen = status.personal ? "Move to In progress" : "Mark as unfinished"
            Button {
                shelf.change(page, .finished(!status.finished))
            } label: {
                Label(
                    status.finished ? reopen : "Mark as finished",
                    systemImage: status.finished ? "arrow.uturn.backward" : "checkmark.circle")
            }
            .accessibilityIdentifier("finish-" + page.id)
        }
        if page.hasStarter && !status.needsReview {
            Button {
                shelf.change(page, .starter(!status.starter))
            } label: {
                Label(
                    status.starter ? "Hide starter colors" : "Show starter colors",
                    systemImage: "square.2.layers.3d")
            }
            .accessibilityIdentifier("starter-" + page.id)
        }
        Button {
            shelf.details = page
        } label: {
            Label("About this page", systemImage: "info.circle")
        }
        .accessibilityIdentifier("about-" + page.id)
    }
}

struct PageOptions: View {
    let shelf: Bookshelf
    let page: Artwork
    var floating = true
    var placement = ""
    var origin: String? = nil

    var body: some View {
        Menu {
            Section(page.title) { PageActions(shelf: shelf, page: page, origin: origin) }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Color.primary)
                .frame(width: 44, height: 44)
                .background {
                    if floating {
                        Circle().fill(Color(uiColor: .systemBackground).opacity(0.92)).frame(width: 34, height: 34)
                    }
                }
                .contentShape(Circle())
        }
        .accessibilityLabel("Page options for " + page.title)
        .accessibilityIdentifier(placement + "options-" + page.id)
    }
}

struct PageButton<Content: View>: View {
    let shelf: Bookshelf
    let page: Artwork
    var prefix = ""
    var placement = ""
    var origin: String? = nil
    var resultInfo: String? = nil
    @ViewBuilder let content: () -> Content

    var body: some View {
        let status = shelf.catalog[page]
        let state =
            status.finished ? "Finished" : status.personal ? "Saved on this device" : page.difficulty.rawValue
        let action = status.needsReview ? "Review " : (status.personal ? "Continue " : "Start ")
        DrawingLink(shelf: shelf, page: page, origin: origin) {
            content().contentShape(Rectangle())
        }
        // The whole gallery becomes inert during opening. Keep the painting
        // at full contrast behind the incoming editor.
        .buttonStyle(PressFeedback(pressedScale: 0.985, dimsWhenDisabled: false))
        .contextMenu { PageActions(shelf: shelf, page: page, origin: origin) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(prefix + action + page.title)
        .accessibilityValue(state + ". " + (resultInfo ?? page.artistCredit))
        .accessibilityHint(page.description + " Hold for page options.")
        .accessibilityIdentifier(
            placement.isEmpty ? (page == .bakeryNap ? "open-bakery" : "open-" + page.id) : placement + page.id)
    }
}

struct GalleryPaper: View {
    let shelf: Bookshelf
    let page: Artwork
    var radius: CGFloat = 13
    var inset: CGFloat = 5

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        PageImage(shelf: shelf, page: page, wholePage: true)
            .padding(inset)
            .background(Color(rgb: 0xFFFBF2))
            .clipShape(shape)
            .overlay(shape.strokeBorder(.black.opacity(0.10)))
    }
}

struct ContinueCard: View {
    let shelf: Bookshelf
    let page: Artwork
    let layout: GalleryLayout
    @Environment(\.dappleTheme) private var theme
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let today = page == shelf.today
        let stacked = type.isAccessibilitySize || layout.columns == 1
        let row =
            stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(spacing: layout.width < 320 ? 8 : 15))
        HStack(spacing: 0) {
            PageButton(
                shelf: shelf, page: page, prefix: today ? "Today’s free page. " : "", placement: "continue-"
            ) {
                row {
                    GalleryPaper(shelf: shelf, page: page, radius: 14, inset: 3)
                        .frame(width: layout.resumeWidth, height: layout.resumeWidth * 1.2)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Continue")
                            .font(.system(layout.width < 320 ? .title2 : .title, design: .serif, weight: .bold))
                            .padding(.bottom, 2)
                        Text(page.title).font(.headline)
                        Text(today ? "Today · Free" : page.groupName)
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding([.vertical, .leading], 11)
            }
            PageOptions(shelf: shelf, page: page, floating: false, placement: "continue-")
        }
        .padding(.trailing, 5)
        .background(theme.panel, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

struct GalleryCard: View {
    let shelf: Bookshelf
    let page: Artwork
    let height: CGFloat
    let discovery: Bool
    let showPremium: (Artwork) -> Void
    @Environment(\.dappleTheme) private var theme

    var body: some View {
        if discovery, let access = shelf.catalog.searchAccess(for: page) {
            let detail = page.groupName + ". " + access.rawValue
            if shelf.catalog.permits(page) {
                ZStack(alignment: .bottomTrailing) {
                    PageButton(shelf: shelf, page: page, origin: "Search", resultInfo: detail) {
                        tile(access: access)
                    }
                    PageOptions(shelf: shelf, page: page, floating: false, origin: "Search")
                }
            } else {
                // A locked print has no personal state, context menu or direct editor route.
                Button {
                    showPremium(page)
                } label: {
                    tile(access: access).contentShape(Rectangle())
                }
                .buttonStyle(PressFeedback(pressedScale: 0.985))
                .accessibilityLabel(page.title)
                .accessibilityValue(detail)
                .accessibilityHint("Preview this Premium drawing.")
                .accessibilityIdentifier("search-premium-" + page.id)
            }
        } else if !discovery {
            ZStack(alignment: .topTrailing) {
                PageButton(shelf: shelf, page: page, origin: "Library") {
                    tile(access: nil)
                }
                HStack(spacing: 0) {
                    if shelf.selection.savedOnly {
                        Button {
                            shelf.editKit { $0.toggleFavorite(page) }
                        } label: {
                            Image(systemName: "heart.fill")
                                .foregroundStyle(theme.accent)
                                .frame(width: 44, height: 44)
                                .background(
                                    Circle().fill(theme.background.opacity(0.93)).frame(width: 34, height: 34)
                                )
                                .contentShape(Circle())
                        }
                        .accessibilityLabel("Remove \(page.title) from Library")
                        .accessibilityIdentifier("unpin-" + page.id)
                    }
                    Spacer(minLength: 0)
                    PageOptions(shelf: shelf, page: page)
                }
                .padding(2)
            }
        }
    }

    private func tile(access: GalleryCatalog.SearchAccess?) -> some View {
        let permitted = shelf.catalog.permits(page)
        let status = shelf.catalog[page]
        return VStack(alignment: .leading, spacing: 7) {
            if discovery {
                GalleryPaper(shelf: shelf, page: page).frame(height: height)
            } else {
                PageImage(shelf: shelf, page: page, wholePage: true)
                    .frame(height: height)
                    .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(Color.primary.opacity(0.08)))
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(page.title).font(.system(.headline, design: .serif, weight: .bold))
                if let access {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Image(systemName: access.symbol)
                            .font(.caption2.weight(.semibold)).accessibilityHidden(true)
                        Text(page.groupName)
                    }
                    .font(.caption).foregroundStyle(.secondary)
                }
                if permitted && status.needsReview {
                    Label("Review save", systemImage: "exclamationmark.circle")
                        .font(.caption).foregroundStyle(theme.accent)
                } else if permitted && status.finished {
                    Label("Finished", systemImage: "checkmark.circle")
                        .font(.caption).foregroundStyle(theme.accent)
                } else if !discovery {
                    Text(page.groupName).font(.caption).foregroundStyle(.secondary)
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: discovery ? 44 : nil, alignment: .leading)
            .padding(.leading, discovery ? 0 : 2)
            .padding(.trailing, discovery && permitted ? 44 : 2)
        }
    }
}
