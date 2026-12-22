import Foundation

/// Keep the cover, caption and controls in distinct regions. Use the available
/// window (including Split View) rather than the hardware device class.
struct GalleryLayout {
    static let gap: CGFloat = 12
    let width: CGFloat
    let columns: Int
    let tileHeight: CGFloat
    let featureHeight: CGFloat
    let featureArtWidth: CGFloat?
    let inlineHeader: Bool

    init(viewport: CGSize, tab: GalleryTab, accessibility: Bool, largeType: Bool) {
        let margin: CGFloat = viewport.width >= 700 ? 30 : 16
        width = max(1, min(900, viewport.width - margin * 2))
        if accessibility {
            columns = width < 540 ? 1 : 2
        } else if largeType && width < 365 {
            columns = 1
        } else {
            columns = width >= 700 ? 4 : width >= 540 ? 3 : 2
        }
        let tile = (width - CGFloat(columns - 1) * Self.gap) / CGFloat(columns)
        let ratio: CGFloat = tab == .library ? 0.765 : tab == .favorites ? 1.22 : 1.17
        tileHeight = max(112, min(440, tile * ratio))

        // A shallow window needs a side caption, otherwise the call to action
        // can be a whole swipe below the cover. At large sizes let text wrap.
        let standard = !largeType && !accessibility
        inlineHeader = standard && width >= 630
        let split = standard && width >= 540 && (width >= 700 || viewport.height < 440)
        featureArtWidth = split ? floor(width * 0.56) : nil
        let artWidth = featureArtWidth ?? width
        let limit = max(130, viewport.height - (inlineHeader ? 74 : 128))
        featureHeight = max(130, min(300, floor(artWidth * 0.52), limit))
    }
}

/// A free daily drawing always points to its one existing document. At
/// home each page has exactly one place, even after a bonus becomes the
/// most recent drawing. Filtering and search include all available pages.
struct GalleryPresentation {
    let featured: Artwork?
    let daily: Artwork?
    let bonus: Bool
    let sections: [GallerySection]
    let count: Int

    init(_ selection: GallerySelection, catalog: GalleryCatalog, today: Artwork, offersTestAds: Bool) {
        let pages = selection.pages(from: catalog)
        count = pages.count
        let home = selection.isHome
        let cover = home ? catalog.feature : nil
        let currentDay = home && today != cover ? today : nil
        let offersBonus = home && cover != .moonriseCove && (offersTestAds || catalog.permits(.moonriseCove))
        featured = cover
        daily = currentDay
        bonus = offersBonus
        sections = selection.sections(
            pages.filter {
                $0 != cover && $0 != currentDay && !(offersBonus && $0.isBonus)
            })
    }
}
