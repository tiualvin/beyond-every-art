import Combine
import SwiftUI
import UIKit

@main
struct DappleApp: App {
    var body: some Scene {
        WindowGroup { BookRoot() }
    }
}

struct BookRoot: View {
    @State private var shelf: Bookshelf?
    @State private var failed = false
    @State private var attempt = 0

    var body: some View {
        Group {
            if let shelf {
                BookContent(shelf: shelf)
                    .preferredColorScheme(shelf.kit.appearance.scheme)
                    .environment(\.dappleTheme, shelf.kit.appearance)
                    .tint(shelf.kit.appearance.accent)
            } else if failed {
                ContentUnavailableView {
                    Label("Couldn’t open the Library", systemImage: "doc.badge.ellipsis")
                } description: {
                    Text("Check the available storage on this device. Your existing files are unchanged.")
                } actions: {
                    Button("Try again") {
                        failed = false
                        attempt += 1
                    }
                    .frame(minHeight: 48)
                    .accessibilityIdentifier("retry-open")
                }
            } else {
                ProgressView("Opening Library")
            }
        }
        .task(id: attempt) {
            guard shelf == nil else { return }
            do {
                let (library, catalog) = try await Task.detached(priority: .userInitiated) {
                    let library = try LibraryStorage.device()
                    return (library, library.load())
                }.value
                guard !Task.isCancelled else { return }
                shelf = Bookshelf(storage: library, catalog: catalog)
            } catch { failed = true }
        }
    }
}

private struct BookContent: View {
    @Bindable var shelf: Bookshelf
    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dappleTheme) private var theme
    @State private var clockRevision = 0

    var body: some View {
        let editing = shelf.studio?.editing == true
        ZStack {
            theme.background.ignoresSafeArea()
            // Keep the selected tab, filter and scroll position through a
            // drawing session. The gallery never intercepts editor touches.
            LibraryView(shelf: shelf)
                .disabled(shelf.busy || shelf.studio != nil)
                .accessibilityHidden(shelf.studio != nil)
                .opacity(shelf.studio == nil ? 1 : 0)
            if let studio = shelf.studio {
                OpenPage(studio: studio, shelf: shelf)
                    .transition(.opacity)
            } else if shelf.busy {
                ProgressView().padding(18).controlSurface(Circle())
                    .accessibilityLabel("Preparing page")
            }
        }
        .statusBarHidden(editing)
        .persistentSystemOverlays(editing ? .hidden : .automatic)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: shelf.studio != nil)
        .alert(item: $shelf.problem) { problem in
            Alert(title: Text(problem.title), message: Text(problem.detail), dismissButton: .default(Text("OK")))
        }
        .sheet(item: $shelf.details) { page in
            PageDetails(shelf: shelf, page: page)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $shelf.reward) { reward in
            RewardView(shelf: shelf, reward: reward)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .onChange(of: scene) { _, phase in
            if phase != .active {
                shelf.studio?.suspend()
            } else {
                shelf.studio?.canvas?.resumeDisplay()
                clockRevision += 1
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) {
            _ in
            clockRevision += 1
        }
        .task(id: clockRevision) {
            while !Task.isCancelled {
                shelf.refreshDay()
                let now = Date()
                guard let midnight = Calendar.autoupdatingCurrent.dateInterval(of: .day, for: now)?.end else {
                    return
                }
                do { try await Task.sleep(for: .seconds(max(1, midnight.timeIntervalSince(now)))) } catch { return }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) {
            _ in
            shelf.studio?.painting.discardPatches()
            Task { await shelf.previews.clear() }
        }
    }
}

private struct OpenPage: View {
    @Bindable var studio: Studio
    let shelf: Bookshelf
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            (studio.kit.appearance.deskColor.map { Color(rgb: $0) } ?? Color.desk(scheme)).ignoresSafeArea()
            if let recovery = studio.recovery {
                RecoveryView(studio: studio, issue: recovery, cancel: shelf.cancelRecovery)
            } else {
                EditorView(studio: studio)
            }
        }
        .disabled(studio.busy || studio.closing || shelf.busy)
        .onChange(of: studio.editing) { _, editing in
            if !editing { shelf.closed(studio) }
        }
        .overlay {
            if studio.busy || studio.closing {
                ProgressView().padding(18).controlSurface(Circle())
                    .accessibilityLabel(studio.closing ? "Saving drawing" : "Preparing page")
            }
        }
        .sheet(item: $studio.backup) { backup in
            CopyPicker(folder: backup.folder)
        }
        .alert(item: $studio.problem) { problem in
            Alert(
                title: Text(studio.artwork.title), message: Text(problem.detail),
                dismissButton: .default(Text("OK")))
        }
    }
}

private struct CopyPicker: UIViewControllerRepresentable {
    let folder: URL
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        UIDocumentPickerViewController(forExporting: [folder], asCopy: true)
    }
    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}
}

/// Occupies an existing header slot. Even on a small phone, a failed save
/// does not hide the drawing or take over the open tool tray.
struct SaveWarning: View {
    let studio: Studio
    @State private var prompt = false
    @AccessibilityFocusState private var focused: Bool

    var body: some View {
        Button {
            if studio.pageError { prompt = true } else { studio.retrySave() }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "exclamationmark.circle").font(.system(size: 20, weight: .semibold))
                Text("Retry").font(.callout.weight(.medium)).lineLimit(1)
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
            }
            .frame(width: 98, height: 48).contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .controlSurface(Capsule(), interactive: true)
        .accessibilityLabel(studio.saveStatus)
        .accessibilityIdentifier("retry-save")
        .accessibilityFocused($focused)
        .onAppear { focused = true }
        .onChange(of: studio.closing) { _, closing in if !closing { focused = true } }
        .confirmationDialog(
            studio.conflict
                ? "The saved drawing changed. Save your open edits separately to keep both versions."
                : "The drawing couldn’t be saved. Your edits are still open.",
            isPresented: $prompt, titleVisibility: .visible
        ) {
            Button("Retry saving") { studio.retrySave() }
            Button("Save a copy to Files…") { studio.prepareSeparateCopy() }
            Button("Cancel", role: .cancel) {}
        }
    }
}

private struct RecoveryView: View {
    let studio: Studio
    let issue: OpenedPage.Recovery
    let cancel: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Text("Recover \(studio.artwork.title)")
                    .font(.system(.largeTitle, design: .serif, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Image(decorative: studio.cover, scale: 1)
                    .resizable().scaledToFit().frame(maxHeight: 360)
                    .shadow(color: .black.opacity(0.15), radius: 8, y: 5)
                if issue.previousSnapshot {
                    Text("This is the last readable save. Your most recent changes may be missing.")
                }
                if issue.skipped > 0 {
                    Text(
                        issue.skipped == 1
                            ? "One mark couldn’t be read." : "\(issue.skipped) marks couldn’t be read.")
                }
                Text("Dapple will keep the original files on this device before saving this copy.")
                    .foregroundStyle(.secondary)
                Button(action: studio.keepRecoveredCopy) {
                    Text("Keep recovered copy").primaryAction()
                }
                .buttonStyle(PressFeedback())
                .accessibilityIdentifier("accept-recovery")
                Button("Return to Library", action: cancel)
                    .frame(minHeight: 48)
                    .accessibilityIdentifier("cancel-recovery")
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: 420)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
    }
}
