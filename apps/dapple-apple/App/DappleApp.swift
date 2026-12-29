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
                    Label("Couldn’t open Gleam", systemImage: "doc.badge.ellipsis")
                } description: {
                    Text("Check the available storage on this device. Your existing files are unchanged.")
                } actions: {
                    SecondaryAction(title: "Try again") {
                        failed = false
                        attempt += 1
                    }
                    .accessibilityIdentifier("retry-open")
                }
            } else {
                VStack(spacing: 20) {
                    GleamMark()
                    ProgressView("Opening Gleam")
                }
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
    @State private var clockRevision = 0

    var body: some View {
        EditorStage(shelf: shelf, active: shelf.composing == nil) {
            LibraryView(shelf: shelf)
        }
        .fullScreenCover(item: $shelf.composing) { seed in
            EditorStage(shelf: shelf, active: true) {
                JournalComposer(shelf: shelf, seed: seed)
            }
            .interactiveDismissDisabled()
            .preferredColorScheme(shelf.kit.appearance.scheme)
        }
        .task { await shelf.collection.load() }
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

/// The journal composer is a true full-screen task. Its own editor host
/// keeps the draft under the drawing without creating a second canvas.
private struct EditorStage<Content: View>: View {
    let shelf: Bookshelf
    let active: Bool
    @ViewBuilder let content: () -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var scene
    @Environment(\.dappleTheme) private var theme

    var body: some View {
        let editor = active ? shelf.studio : nil
        let animate = !reduceMotion && !voiceOver && scene == .active
        let opening = active && animate ? shelf.opening : nil
        let editing = opening != nil || editor.map { $0.recovery == nil } == true
        let showContent = editor == nil || opening != nil
        ZStack {
            theme.background.ignoresSafeArea()
            // Mount the canvas at its final size. Only the print in front of
            // the gallery moves. Keep it out of the input and accessibility trees.
            if let editor {
                OpenPage(studio: editor, shelf: shelf)
                    .allowsHitTesting(opening == nil)
                    .accessibilityHidden(opening != nil)
            }
            content()
                .background(theme.background.ignoresSafeArea())
                .allowsHitTesting(!shelf.busy && shelf.studio == nil)
                .disabled(shelf.busy || shelf.studio != nil)
                .accessibilityHidden(shelf.studio != nil || opening != nil)
                .opacity(showContent ? 1 : 0)
                .transaction(value: showContent) { transaction in
                    // At handoff reveal the canvas directly beneath the print.
                    // A second fade here would briefly show the gallery again.
                    transaction.animation = nil
                    transaction.disablesAnimations = true
                }
            if let opening {
                OpeningArtwork(preview: opening, shelf: shelf)
                    .id(opening.id)
                    .transition(.asymmetric(insertion: .identity, removal: .opacity))
                    // Keep the departing print in front throughout the reveal.
                    .zIndex(1)
            }
            if active && shelf.busy && shelf.studio == nil {
                PageActivity(label: "Preparing page", delay: opening == nil ? 160 : 650).zIndex(2)
            }
        }
        .statusBarHidden(editing)
        .persistentSystemOverlays(editing ? .hidden : .automatic)
        .onChange(of: active && !animate ? shelf.opening?.id : nil, initial: true) { _, id in
            if let id { shelf.finishOpening(id) }
        }
        .alert(
            item: Binding<Bookshelf.Problem?>(
                get: { active ? shelf.problem : nil },
                set: { if active { shelf.problem = $0 } }
            )
        ) { problem in
            Alert(title: Text(problem.title), message: Text(problem.detail), dismissButton: .default(Text("OK")))
        }
    }
}

/// Avoid flashing a spinner over quick loads, history changes and saves.
/// Only the indicator waits. SwiftUI cancels the task on removal.
private struct PageActivity: View {
    let label: String
    var delay = 160
    @State private var visible = false

    var body: some View {
        ZStack {
            if visible {
                ProgressView().padding(18).controlSurface(Circle())
                    .accessibilityLabel(Text(label))
            }
        }
        .task {
            do { try await Task.sleep(for: .milliseconds(delay)) } catch { return }
            visible = true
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
                RecoveryView(
                    studio: studio, issue: recovery, origin: shelf.editorOrigin, cancel: shelf.cancelRecovery)
            } else {
                EditorView(studio: studio, origin: shelf.editorOrigin)
            }
        }
        .disabled(studio.busy || studio.closing || shelf.busy)
        .onChange(of: studio.editing) { _, editing in
            if !editing { shelf.closed(studio) }
        }
        .overlay {
            if studio.busy || studio.closing {
                PageActivity(label: studio.closing ? "Saving drawing" : "Preparing page")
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
            .frame(maxWidth: .infinity).frame(height: 48).contentShape(Capsule())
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
    let origin: String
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
                Text("Gleam will keep the original files on this device before saving this copy.")
                    .foregroundStyle(.secondary)
                Button(action: studio.keepRecoveredCopy) {
                    Text("Keep recovered copy").primaryAction()
                }
                .buttonStyle(PressFeedback())
                .accessibilityIdentifier("accept-recovery")
                SecondaryAction(title: "Return to " + origin, action: cancel)
                    .accessibilityIdentifier("cancel-recovery")
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: 420)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
    }
}
