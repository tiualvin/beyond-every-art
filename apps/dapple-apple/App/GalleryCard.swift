import SwiftUI

/// A small gallery image is a composite of the print and the user's marks.
/// Only the gallery crops this image. Every editor opens the entire sheet.
struct PageImage: View {
    let shelf: Bookshelf
    let page: Artwork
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
        let fit = page.kind == .drawing
        let scale = fit ? min(sx, sy) : max(sx, sy)
        let height = CGFloat(image.height) * scale
        // Keep the sleeping tabby in view even on a shallow landscape cover.
        let focalY: CGFloat = page == .bakeryNap ? 0.314 : 0.5
        let y =
            fit ? 0 : max((size.height - height) * 0.5, min((height - size.height) * 0.5, (0.5 - focalY) * height))
        return Image(decorative: image, scale: 1)
            .resizable().interpolation(.high)
            .frame(width: CGFloat(image.width) * scale, height: height)
            .offset(y: y)
    }
}

private struct PageActions: View {
    let shelf: Bookshelf
    let page: Artwork

    var body: some View {
        let status = shelf.catalog[page]
        let favorite = shelf.kit.favorites.contains(page.id)
        Button {
            shelf.open(page)
        } label: {
            Label(status.personal ? "Continue coloring" : "Start coloring", systemImage: "paintbrush")
        }
        Button {
            shelf.editKit { $0.toggleFavorite(page) }
        } label: {
            Label(
                favorite ? "Remove from Favorites" : "Add to Favorites",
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

private struct PageOptions: View {
    let shelf: Bookshelf
    let page: Artwork
    var floating = true

    var body: some View {
        Menu {
            Section(page.title) { PageActions(shelf: shelf, page: page) }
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
        .accessibilityIdentifier("options-" + page.id)
    }
}

private struct PageButton<Content: View>: View {
    let shelf: Bookshelf
    let page: Artwork
    var prefix = ""
    @ViewBuilder let content: () -> Content

    var body: some View {
        let status = shelf.catalog[page]
        let action = status.needsReview ? "Review " : (status.personal ? "Continue " : "Start ")
        Button {
            shelf.open(page)
        } label: {
            content().contentShape(Rectangle())
        }
        // The whole gallery becomes inert during opening. Keep the painting
        // at full contrast behind the incoming editor.
        .buttonStyle(PressFeedback(pressedScale: 0.985, dimsWhenDisabled: false))
        .contextMenu { PageActions(shelf: shelf, page: page) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(prefix + action + page.title)
        .accessibilityValue(
            status.finished ? "Finished" : status.personal ? "Saved on this device" : page.difficulty.rawValue
        )
        .accessibilityHint(page.description + " Hold for page options.")
        .accessibilityIdentifier(page == .bakeryNap ? "open-bakery" : "open-" + page.id)
    }
}

struct FeaturedPage: View {
    let shelf: Bookshelf
    let page: Artwork
    let layout: GalleryLayout
    @Environment(\.dappleTheme) private var theme

    var body: some View {
        // The image, caption and action are one accessible button. The menu is
        // a sibling so it never triggers the underlying page.
        ZStack(alignment: .topTrailing) {
            PageButton(shelf: shelf, page: page, prefix: daily ? "Today’s Page. " : "") {
                if let artWidth = layout.featureArtWidth {
                    HStack(spacing: 20) {
                        cover.frame(width: artWidth)
                        stackedCaption
                    }
                } else {
                    VStack(alignment: .leading, spacing: 9) {
                        cover
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 10) {
                                caption.fixedSize()
                                Spacer(minLength: 0)
                                action.fixedSize()
                            }
                            stackedCaption
                        }
                    }
                }
            }
            PageOptions(shelf: shelf, page: page)
                .padding(6)
                .padding(.trailing, layout.width - (layout.featureArtWidth ?? layout.width))
        }
        .frame(maxWidth: .infinity)
    }

    private var daily: Bool { page == shelf.today }

    private var cover: some View {
        let shape = RoundedRectangle(cornerRadius: 21, style: .continuous)
        return PageImage(shelf: shelf, page: page)
            .frame(height: layout.featureHeight)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.primary.opacity(0.08)))
    }

    private var caption: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(daily ? "Today’s Page · Free" : page.groupName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(page.title).font(.system(.title2, design: .serif, weight: .bold))
        }
        .fixedSize(horizontal: false, vertical: true)
        .multilineTextAlignment(.leading)
    }

    private var action: some View {
        let status = shelf.catalog[page]
        let label = status.needsReview ? "Review save" : (status.personal ? "Continue" : "Start coloring")
        return HStack(spacing: 8) {
            Text(label).font(.headline).fixedSize(horizontal: false, vertical: true)
            Image(systemName: "arrow.forward").font(.subheadline.bold())
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .frame(minHeight: 46)
        .foregroundStyle(theme.background)
        .background(theme.accent, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var stackedCaption: some View {
        VStack(alignment: .leading, spacing: 12) {
            caption
            action
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct GalleryCard: View {
    let shelf: Bookshelf
    let page: Artwork
    let height: CGFloat
    @Environment(\.dappleTheme) private var theme

    var body: some View {
        let status = shelf.catalog[page]
        ZStack(alignment: .topTrailing) {
            PageButton(shelf: shelf, page: page) {
                VStack(alignment: .leading, spacing: 6) {
                    PageImage(shelf: shelf, page: page)
                        .frame(height: height)
                        .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(Color.primary.opacity(0.08)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(page.title).font(.system(.headline, design: .serif, weight: .bold))
                        if status.needsReview {
                            Label("Review save", systemImage: "exclamationmark.circle")
                                .font(.caption).foregroundStyle(theme.accent)
                        } else if status.finished {
                            Label("Finished", systemImage: "checkmark.circle")
                                .font(.caption).foregroundStyle(theme.accent)
                        } else if shelf.selection.tab != .library || shelf.selection.byLevel {
                            Text(page.groupName).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 2)
                }
            }
            HStack(spacing: 0) {
                if shelf.selection.tab == .favorites {
                    Button {
                        shelf.editKit { $0.toggleFavorite(page) }
                    } label: {
                        Image(systemName: "heart.fill")
                            .foregroundStyle(theme.accent)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(theme.background.opacity(0.93)).frame(width: 34, height: 34))
                            .contentShape(Circle())
                    }
                    .accessibilityLabel("Remove \(page.title) from Favorites")
                    .accessibilityIdentifier("unpin-" + page.id)
                }
                Spacer(minLength: 0)
                PageOptions(shelf: shelf, page: page)
            }
            .padding(2)
        }
    }
}

struct SpecialPage: View {
    let shelf: Bookshelf
    let page: Artwork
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
                .accessibilityLabel("Moonrise Cove. Preview rewarded ad test.")
                .accessibilityIdentifier("offer-moonrise-cove")
            } else {
                PageButton(shelf: shelf, page: page, prefix: page.isBonus ? "Bonus page. " : "Today’s Page. ") {
                    label
                }
                PageOptions(shelf: shelf, page: page, floating: false)
            }
        }
        .padding(.trailing, 4)
        .background(theme.panel, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var label: some View {
        HStack(spacing: 13) {
            PageImage(shelf: shelf, page: page)
                .frame(width: 49, height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 2) {
                Text(page.isBonus ? "Bonus page" : "Today’s Page · Free")
                    .font(.caption.weight(.semibold)).foregroundStyle(theme.accent)
                Text(page.title).font(.system(.headline, design: .serif, weight: .bold))
                if locked { Text("Simulated ad").font(.footnote).foregroundStyle(.secondary) }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Image(systemName: locked ? "lock" : "arrow.up.right")
                .font(.body.weight(.semibold)).foregroundStyle(theme.accent)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .contentShape(Rectangle())
    }
}
