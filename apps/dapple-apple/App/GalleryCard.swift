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
        let identity = "\(page.id)-\(status.needsReview)"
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
            let result = await shelf.previews.thumbnail(for: page, summary: status)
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

private struct PageButton<Content: View>: View {
    let shelf: Bookshelf
    let page: Artwork
    var prefix = ""
    var placement = ""
    var origin: String? = nil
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
        .accessibilityValue(state + ". " + page.artistCredit)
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

private struct ContinueCard: View {
    let shelf: Bookshelf
    let page: Artwork
    let layout: GalleryLayout
    let sizes: GalleryPickSizes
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
                        .frame(width: sizes.resumeWidth, height: sizes.resumeHeight)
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
                .padding([.vertical, .leading], GalleryPickSizes.coverInset)
            }
            PageOptions(shelf: shelf, page: page, floating: false, placement: "continue-")
        }
        .padding(.trailing, 5)
        .background(theme.panel, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

struct LibraryPicks: View {
    let shelf: Bookshelf
    let display: GalleryPresentation
    let layout: GalleryLayout
    let sizes: GalleryPickSizes
    let chooseTheme: (PageFilter) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let page = display.featured {
                ContinueCard(shelf: shelf, page: page, layout: layout, sizes: sizes)
                    .padding(.top, GalleryPickSizes.top)
            }
            if let daily = display.daily {
                Text("Today & themes")
                    .font(.system(.title2, design: .serif, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                    .frame(minHeight: GalleryPickSizes.headingHeight)
                    .padding(.top, GalleryPickSizes.headingTop)
                    .padding(.bottom, GalleryPickSizes.headingBottom)
                let rail =
                    layout.columns == 1
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 18))
                    : AnyLayout(HStackLayout(alignment: .top, spacing: GalleryLayout.gap))
                rail {
                    today(daily)
                    themes(compact: false)
                }
            } else {
                // Continue already leads to today's one document.
                GalleryLink(value: GalleryDestination.journal) {
                    HStack {
                        Label("Today’s Color Journal", systemImage: "book")
                            .font(.headline)
                        Spacer()
                        Image(systemName: "chevron.forward").font(.caption.bold())
                    }
                    .frame(minHeight: 48).contentShape(Rectangle())
                }
                .buttonStyle(PressFeedback())
                .accessibilityIdentifier("home-journal")
                .padding(.top, 14)
                themes(compact: true).padding(.top, 10)
            }
            if display.bonus {
                BonusPage(shelf: shelf).padding(.top, GalleryPickSizes.bonusTop)
            }
        }
    }

    private func today(_ page: Artwork) -> some View {
        ZStack(alignment: .bottomTrailing) {
            GalleryLink(value: GalleryDestination.journal) {
                VStack(alignment: .leading, spacing: GalleryPickSizes.captionGap) {
                    GalleryPaper(shelf: shelf, page: page, inset: 2).frame(height: sizes.railHeight)
                    VStack(alignment: .leading, spacing: 2) {
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text("Today").font(.system(.title2, design: .serif, weight: .bold))
                                Text("Free").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            }.fixedSize()
                            Text("Today · Free").font(.subheadline.weight(.semibold))
                        }
                        Text(page.title).font(.footnote).foregroundStyle(.secondary)
                        if shelf.catalog[page].needsReview {
                            Label("Review save", systemImage: "exclamationmark.circle").font(.caption)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: GalleryPickSizes.captionHeight, alignment: .leading)
                    .padding(.trailing, 44)
                }
                .multilineTextAlignment(.leading)
            }
            .buttonStyle(PressFeedback(pressedScale: 0.985))
            .contextMenu { PageActions(shelf: shelf, page: page) }
            .accessibilityLabel("Today, Color Journal. Free page, " + page.title)
            .accessibilityHint("Open today’s drawing and journal.")
            .accessibilityIdentifier("today-" + page.id)
            PageOptions(shelf: shelf, page: page, floating: false, placement: "today-")
        }
        .frame(minWidth: 0, maxWidth: .infinity)
    }

    private func themes(compact: Bool) -> some View {
        let preview: Artwork = display.featured == .pondPals ? .breadDay : .pondPals
        let group =
            compact
            ? AnyLayout(HStackLayout(spacing: 12))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: GalleryPickSizes.captionGap))
        return Menu {
            ForEach(GalleryTab.home.filters, id: \.self) { filter in
                Button {
                    chooseTheme(filter)
                } label: {
                    Text(filter.rawValue)
                }
                .accessibilityIdentifier("theme-filter-" + filter.rawValue.lowercased())
            }
        } label: {
            group {
                GalleryPaper(shelf: shelf, page: preview, radius: compact ? 9 : 13, inset: compact ? 5 : 2)
                    .frame(width: compact ? 56 : nil, height: compact ? 66 : sizes.railHeight)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("Themes").font(.system(.title2, design: .serif, weight: .bold))
                        Image(systemName: "chevron.forward").font(.caption.bold())
                    }
                    Text("Browse by subject").font(.footnote).foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: GalleryPickSizes.captionHeight, alignment: .leading)
            }
            .multilineTextAlignment(.leading)
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Themes")
        .accessibilityHint("Choose a subject to browse matching drawings.")
        .accessibilityIdentifier("browse-themes")
    }
}

struct GalleryCard: View {
    let shelf: Bookshelf
    let page: Artwork
    let height: CGFloat
    let discovery: Bool
    @Environment(\.dappleTheme) private var theme

    var body: some View {
        let status = shelf.catalog[page]
        ZStack(alignment: discovery ? .bottomTrailing : .topTrailing) {
            PageButton(shelf: shelf, page: page, origin: discovery ? "Search" : "Library") {
                VStack(alignment: .leading, spacing: 7) {
                    if discovery {
                        GalleryPaper(shelf: shelf, page: page).frame(height: height)
                    } else {
                        PageImage(shelf: shelf, page: page, wholePage: true)
                            .frame(height: height)
                            .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(Color.primary.opacity(0.08)))
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(page.title).font(.system(.headline, design: .serif, weight: .bold))
                        if discovery {
                            Text(page.artistCredit).font(.caption).foregroundStyle(.secondary)
                        }
                        if status.needsReview {
                            Label("Review save", systemImage: "exclamationmark.circle")
                                .font(.caption).foregroundStyle(theme.accent)
                        } else if status.finished {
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
                    .padding(.trailing, discovery ? 44 : 2)
                }
            }
            if discovery {
                PageOptions(shelf: shelf, page: page, floating: false, origin: "Search")
            } else {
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
}

private struct BonusPage: View {
    let shelf: Bookshelf
    private let page: Artwork = .moonriseCove
    @Environment(\.dappleTheme) private var theme

    private var locked: Bool { !shelf.catalog.permits(page) }

    var body: some View {
        HStack(spacing: 0) {
            if locked {
                Button {
                    shelf.reward = .moonriseCove
                } label: {
                    label
                }
                .buttonStyle(PressFeedback())
                .accessibilityLabel("Moonrise Cove. Unlock bonus page with a simulated ad.")
                .accessibilityIdentifier("offer-moonrise-cove")
            } else {
                PageButton(shelf: shelf, page: page, prefix: "Bonus page. ", placement: "bonus-") {
                    label
                }
                PageOptions(shelf: shelf, page: page, floating: false, placement: "bonus-")
            }
        }
        .padding(.trailing, 4)
        .background(theme.panel, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
    }

    private var label: some View {
        HStack(spacing: 12) {
            GalleryPaper(shelf: shelf, page: page, radius: 9, inset: 2)
                .frame(width: 45, height: 54)
            VStack(alignment: .leading, spacing: 2) {
                Text(page.title).font(.system(.headline, design: .serif, weight: .bold))
                Text(locked ? "Bonus page · Simulated ad" : "Bonus page · Unlocked")
                    .font(.footnote).foregroundStyle(.secondary)
                if shelf.catalog[page].needsReview {
                    Label("Review save", systemImage: "exclamationmark.circle").font(.caption)
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if locked {
                HStack(spacing: 6) {
                    Image(systemName: "lock")
                    Image(systemName: "chevron.forward").font(.footnote.bold())
                }
                .foregroundStyle(theme.accent)
            }
        }
        .padding(.horizontal, 9).padding(.vertical, 8)
        .frame(minHeight: GalleryPickSizes.bonusHeight)
        .contentShape(Rectangle())
    }
}
