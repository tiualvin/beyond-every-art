import SwiftUI
import UIKit

/// Only books and coloring collections use the bound reader. Photo and
/// exhibition presentations keep their own framing and wall arrangements.
struct BookReader: View {
    let shelf: Bookshelf
    let pages: [String]
    let paint: ((Artwork) -> Void)?
    @State private var position = BookPosition()
    @State private var prepared: [Int: CGImage] = [:]
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let book = PageSpreads(pages: pages, bookOnPad: UIDevice.current.userInterfaceIdiom == .pad)
        if book.count == 0 {
            ContentUnavailableView("No pages", systemImage: "book.closed")
        } else {
            VStack(spacing: 0) {
                GeometryReader { viewport in
                    let size = book.paperSize(in: viewport.size)
                    paper(book)
                        .frame(width: size.width, height: size.height)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .background {
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(Color(rgb: 0xD9CDB9)).offset(y: 3)
                                .shadow(color: .black.opacity(0.19), radius: 12, y: 7)
                        }
                        .position(x: viewport.size.width / 2, y: viewport.size.height / 2)
                }
                .padding(.horizontal, book.size == 2 ? 22 : 14)
                .padding(.vertical, 12)
                controls(book)
            }
            .onChange(of: reduced) { _, _ in position.settle(firstLeaf: nil, in: book) }
            .sensoryFeedback(.selection, trigger: position.index) { old, new in
                old != new && shelf.kit.haptics
            }
        }
    }

    @ViewBuilder private func paper(_ book: PageSpreads) -> some View {
        if reduced {
            // Direct replacement avoids the system's interactive curl even
            // when the user drags. Keep the same hit area and page positions.
            HStack(spacing: 0) {
                ForEach(book.leaves(at: position.index), id: \.self) { leaf in
                    BookLeaf(shelf: shelf, book: book, number: leaf)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 18).onEnded { drag in
                    let move = drag.translation
                    guard abs(move.width) > max(32, abs(move.height)) else { return }
                    position.request(move.width < 0 ? 1 : -1, in: book, animated: false)
                }
            )
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("page-spread")
        } else {
            CurlReader(shelf: shelf, book: book, position: $position, prepared: prepared)
                .task(id: position.index) { await prepareTurns(in: book, from: position.index) }
        }
    }

    // UIKit snapshots the incoming paper as soon as a curl begins. Keep the
    // adjacent faces ready without rendering every drawing in a long book.
    private func prepareTurns(in book: PageSpreads, from index: Int) async {
        let neighbors = [index + 1, index - 1].flatMap(book.leaves(at:))
        prepared = prepared.filter { neighbors.contains($0.key) }
        for number in neighbors {
            guard !Task.isCancelled else { return }
            guard prepared[number] == nil, let id = book.page(at: number),
                let page = Artwork.page(id: id), shelf.catalog.permits(page)
            else { continue }
            let image = await shelf.previews.thumbnail(
                for: page, summary: shelf.catalog[page], access: shelf.access)
            guard !Task.isCancelled, position.index == index else { return }
            prepared[number] = image
        }
    }

    private func controls(_ book: PageSpreads) -> some View {
        let visible = book.leaves(at: position.index).compactMap(book.page(at:))
            .compactMap { Artwork.page(id: $0) }.filter { shelf.catalog.permits($0) }
        return HStack(spacing: 6) {
            if book.count > 1 { arrow(-1, in: book) }
            Text(book.progress(at: position.index))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(minWidth: 74, minHeight: 44)
                .accessibilityIdentifier("book-progress")
            if book.count > 1 { arrow(1, in: book) }
            if let paint, let first = visible.first {
                Spacer(minLength: 0)
                if visible.count == 1 {
                    Button {
                        paint(first)
                    } label: {
                        paintLabel
                    }
                    .accessibilityLabel("Color " + first.title)
                    .accessibilityIdentifier("viewer-color")
                } else {
                    Menu {
                        ForEach(visible) { page in Button(page.title) { paint(page) } }
                    } label: {
                        paintLabel
                    }
                    .accessibilityLabel("Choose a page to color")
                    .accessibilityIdentifier("viewer-color")
                }
            }
        }
        .disabled(position.turn != .idle)
        .frame(maxWidth: 480)
        .padding(.horizontal, 16).padding(.bottom, 6)
    }

    private var paintLabel: some View {
        HStack(spacing: 6) {
            Image(systemName: "paintbrush")
            if !type.isAccessibilitySize { Text("Color") }
        }
        .font(.subheadline.weight(.semibold))
        .padding(.horizontal, 10).frame(minWidth: 44, minHeight: 44)
        .contentShape(Rectangle())
    }

    private func arrow(_ step: Int, in book: PageSpreads) -> some View {
        Button {
            position.request(step, in: book, animated: !reduced)
        } label: {
            Image(systemName: step < 0 ? "chevron.backward" : "chevron.forward")
                .font(.body.weight(.medium))
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .disabled(!position.canTurn(step, in: book))
        .accessibilityLabel(step < 0 ? "Previous page" : "Next page")
        .accessibilityIdentifier(step < 0 ? "viewer-previous" : "viewer-next")
    }
}

/// The artwork moves with the paper, including the shaded inner edge.
/// A blank verso has no drawing identity or accessibility action.
struct BookLeaf: View {
    let shelf: Bookshelf
    let book: PageSpreads
    let number: Int
    var prepared: CGImage? = nil

    var body: some View {
        let leftPage = book.size == 2 && number.isMultiple(of: 2)
        let id = book.page(at: number)
        let drawing = id.flatMap { Artwork.page(id: $0) }.flatMap { shelf.catalog.permits($0) ? $0 : nil }
        ZStack {
            Color(rgb: 0xFFFBF2)
            if let drawing {
                Group {
                    if let prepared {
                        Image(decorative: prepared, scale: 1).resizable().interpolation(.high).scaledToFit()
                    } else {
                        PageImage(shelf: shelf, page: drawing, wholePage: true)
                    }
                }
                .padding(10)
            } else if id != nil {
                Label("Page unavailable", systemImage: "lock.fill")
                    .font(.footnote).foregroundStyle(.black.opacity(0.65))
            }
        }
        .overlay(alignment: leftPage ? .trailing : .leading) {
            LinearGradient(
                colors: [.black.opacity(0.22), .black.opacity(0.065), .clear],
                startPoint: leftPage ? .trailing : .leading,
                endPoint: leftPage ? .leading : .trailing
            )
            .frame(width: book.size == 2 ? 20 : 11)
            .allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Page \(number + 1), " + (drawing?.title ?? "Unavailable"))
        .accessibilityIdentifier("reader-page-" + (drawing?.id ?? "unavailable"))
        .accessibilityHidden(id == nil)
    }
}

struct CurlReader: UIViewControllerRepresentable {
    let shelf: Bookshelf
    let book: PageSpreads
    @Binding var position: BookPosition
    var prepared: [Int: CGImage] = [:]

    var spine: UIPageViewController.SpineLocation { book.size == 2 ? .mid : .min }

    func makeCoordinator() -> Coordinator { Coordinator(reader: self) }

    func makeUIViewController(context: Context) -> UIPageViewController {
        makePageController(coordinator: context.coordinator)
    }

    func makePageController(coordinator: Coordinator) -> UIPageViewController {
        let controller = UIPageViewController(
            transitionStyle: .pageCurl, navigationOrientation: .horizontal,
            options: [.spineLocation: NSNumber(value: spine.rawValue)])
        controller.isDoubleSided = book.size == 2
        controller.view.accessibilityIdentifier = "page-spread"
        controller.view.backgroundColor = .clear
        controller.delegate = coordinator
        controller.dataSource = coordinator
        controller.setViewControllers(
            coordinator.spread(position.index), direction: .forward, animated: false, completion: nil)
        return controller
    }

    func updateUIViewController(_ controller: UIPageViewController, context: Context) {
        context.coordinator.reader = self
        if case .button(let index) = position.turn {
            context.coordinator.move(controller, to: index)
        }
    }

    @MainActor final class Coordinator: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate {
        var reader: CurlReader
        private var programmatic = false

        init(reader: CurlReader) { self.reader = reader }

        private func leaf(_ number: Int) -> UIViewController? {
            guard (0..<reader.book.leafCount).contains(number) else { return nil }
            let view = BookLeaf(
                shelf: reader.shelf, book: reader.book, number: number, prepared: reader.prepared[number])
            let host = UIHostingController(rootView: view)
            host.view.backgroundColor = .clear
            return host
        }

        private func number(_ controller: UIViewController) -> Int? {
            (controller as? UIHostingController<BookLeaf>)?.rootView.number
        }

        func spread(_ index: Int) -> [UIViewController] {
            reader.book.leaves(at: index).compactMap(leaf)
        }

        func pageViewController(
            _ pageViewController: UIPageViewController, viewControllerBefore controller: UIViewController
        ) -> UIViewController? {
            guard let current = number(controller) else { return nil }
            return leaf(current - 1)
        }

        func pageViewController(
            _ pageViewController: UIPageViewController, viewControllerAfter controller: UIViewController
        ) -> UIViewController? {
            guard let current = number(controller) else { return nil }
            return leaf(current + 1)
        }

        func pageViewController(
            _ pageViewController: UIPageViewController, spineLocationFor orientation: UIInterfaceOrientation
        ) -> UIPageViewController.SpineLocation {
            // A device keeps the same binding on rotation and in Split View.
            reader.spine
        }

        func pageViewController(
            _ pageViewController: UIPageViewController, willTransitionTo pendingViewControllers: [UIViewController]
        ) {
            if !programmatic { reader.position.startGesture() }
        }

        func pageViewController(
            _ pageViewController: UIPageViewController, didFinishAnimating finished: Bool,
            previousViewControllers: [UIViewController], transitionCompleted completed: Bool
        ) {
            guard !programmatic else { return }
            settle(completed ? pageViewController.viewControllers : previousViewControllers)
        }

        func move(_ controller: UIPageViewController, to index: Int) {
            guard !programmatic else { return }
            programmatic = true
            controller.view.isUserInteractionEnabled = false
            controller.setViewControllers(
                spread(index), direction: index > reader.position.index ? .forward : .reverse,
                animated: true
            ) { [weak self, weak controller] _ in
                guard let self, let controller else { return }
                controller.view.isUserInteractionEnabled = true
                self.programmatic = false
                self.settle(controller.viewControllers)
            }
        }

        private func settle(_ visible: [UIViewController]?) {
            let first = visible?.compactMap(number).min()
            reader.position.settle(firstLeaf: first, in: reader.book)
        }
    }
}
