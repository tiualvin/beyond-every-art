import CoreTransferable
import SwiftUI
import UIKit
import UniformTypeIdentifiers

private struct PrintProofs: EnvironmentKey {
    static let defaultValue: [String: CGImage] = [:]
}

extension EnvironmentValues {
    var printProofs: [String: CGImage] {
        get { self[PrintProofs.self] }
        set { self[PrintProofs.self] = newValue }
    }
}

struct ArtPDF: Transferable {
    let data: Data
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .pdf) { (item: ArtPDF) in item.data }
            .suggestedFileName("Gleam.pdf")
    }
}

/// Only an explicit export prepares data. The system share sheet receives a
/// rendered PDF, never the underlying drawing history, preferences or notes.
struct PortfolioExport: View {
    let shelf: Bookshelf
    let item: PrintPresentation
    @State private var pdf: ArtPDF?
    @State private var failed = false
    @State private var preparing = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(item.title).studioHeading()
                Text("A presentation PDF with your current colors and artwork credits.")
                    .foregroundStyle(.secondary)
                if !shelf.access.premium {
                    FeaturePreview(shelf: shelf, feature: .export)
                } else if let pdf {
                    ShareLink(item: pdf, preview: SharePreview(item.title)) {
                        Label("Share PDF", systemImage: "square.and.arrow.up").primaryAction()
                    }
                } else if preparing {
                    ProgressView("Preparing PDF")
                } else {
                    if failed {
                        Text("Couldn’t prepare every page. Open any drawing that needs review, then try again.")
                    }
                    StudioAction(title: "Prepare PDF", symbol: "doc", primary: true) {
                        preparing = true
                        Task {
                            defer { preparing = false }
                            pdf = await PortfolioRenderer.make(shelf: shelf, item: item)
                            failed = pdf == nil
                        }
                    }
                }
                Button("Close") { dismiss() }.frame(minHeight: 44)
            }
            .padding(20)
        }
        .frame(idealWidth: 360, idealHeight: 320)
    }
}

@MainActor
enum PortfolioRenderer {
    static func make(shelf: Bookshelf, item: PrintPresentation) async -> ArtPDF? {
        guard shelf.access.premium, !item.pages.isEmpty else { return nil }
        var required = Set(item.pages)
        if case .book(let book) = item, let id = book.cover.artworkID { required.insert(id) }
        var proofs: [String: CGImage] = [:]
        for id in required {
            guard let page = Artwork.page(id: id), shelf.catalog.permits(page),
                !shelf.catalog[page].needsReview,
                let image = await shelf.previews.thumbnail(
                    for: page, summary: shelf.catalog[page], access: shelf.access),
                !Task.isCancelled
            else { return nil }
            proofs[id] = image
        }
        let rect: CGRect
        if case .exhibit = item {
            rect = CGRect(x: 0, y: 0, width: 842, height: 595)
        } else {
            rect = CGRect(x: 0, y: 0, width: 595, height: 842)
        }
        let ranges = PageSpreads(
            pages: item.pages, layout: item.arrangement ?? .solo,
            width: rect.width, height: rect.height)
        var groups = ranges.groups
        if case .book = item { groups.insert([], at: 0) }
        var failed = false
        let data = UIGraphicsPDFRenderer(bounds: rect).pdfData { context in
            for group in groups {
                autoreleasepool {
                    let print = PortfolioSheet(shelf: shelf, item: item, pages: group)
                        .frame(width: rect.width, height: rect.height)
                        .environment(\.printProofs, proofs)
                        .environment(\.colorScheme, .light)
                        .environment(\.dynamicTypeSize, .large)
                    let renderer = ImageRenderer(content: print)
                    renderer.scale = 1.5
                    guard let image = renderer.uiImage else { failed = true; return }
                    context.beginPage()
                    image.draw(in: rect)
                }
            }
        }
        return failed || data.isEmpty ? nil : ArtPDF(data: data)
    }
}

private struct PortfolioSheet: View {
    let shelf: Bookshelf
    let item: PrintPresentation
    let pages: [String]

    var body: some View {
        VStack(spacing: 18) {
            if case .book(let book) = item, pages.isEmpty {
                BookJacket(shelf: shelf, book: book).padding(42)
            } else if case .exhibit(let show) = item {
                Text(show.title).font(.system(.title, design: .serif))
                ExhibitionWall(shelf: shelf, show: show, pages: pages)
            } else if let id = pages.first {
                LinkedPrint(shelf: shelf, id: id, radius: 0)
                Text(Artwork.page(id: id)?.title ?? item.title).font(.system(.title, design: .serif))
            }
            Text("Gleam  ·  Artwork by Beyond Every Art").font(.footnote)
        }
        .foregroundStyle(.black)
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.white)
    }
}
