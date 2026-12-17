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
    @State private var studio: Studio?
    @State private var error: String?
    @State private var attempt = 0
    @Environment(\.scenePhase) private var scene

    var body: some View {
        Group {
            if let studio {
                BookContent(studio: studio)
                    .preferredColorScheme(studio.appearance)
            } else if let error {
                ContentUnavailableView {
                    Label("Couldn’t open Bakery Nap", systemImage: "doc.badge.ellipsis")
                } description: {
                    Text(error)
                } actions: {
                    Button("Try again") {
                        self.error = nil; attempt += 1
                    }
                    .frame(minHeight: 48)
                    .accessibilityIdentifier("retry-open")
                }
            } else {
                ProgressView("Opening Library")
            }
        }
        .task(id: attempt) {
            guard studio == nil else { return }
            do {
                let book = try await Task.detached(priority: .userInitiated) { try OpenBook.load() }.value
                guard !Task.isCancelled else { return }
                studio = Studio(book)
            } catch PageStoreError.newerFormat {
                error = "This drawing needs a different version of Dapple. Its files are unchanged."
            } catch PageStoreError.incompatiblePage {
                error = "The saved drawing belongs to another edition of the artwork. Its files are unchanged."
            } catch {
                self.error = "The artwork or its local save couldn’t be read. Your existing files are unchanged."
            }
        }
        .onChange(of: scene) { _, phase in
            if phase != .active { studio?.suspend() } else { studio?.canvas?.resumeDisplay() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) {
            _ in
            studio?.painting.discardPatches()
        }
    }
}

private struct BookContent: View {
    @Bindable var studio: Studio
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            Color.desk(scheme).ignoresSafeArea()
            if let recovery = studio.recovery {
                RecoveryView(studio: studio, issue: recovery)
            } else if studio.editing {
                EditorView(studio: studio)
                    .transition(.opacity)
            } else {
                LibraryView(studio: studio)
                    .transition(.opacity)
            }
        }
        // Keep the window geometry stable when hiding and revealing tools.
        // iPad windowing and the system retain control of mandatory overlays.
        .statusBarHidden(studio.editing)
        .persistentSystemOverlays(studio.editing ? .hidden : .automatic)
        .disabled(studio.busy || studio.closing)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: studio.editing)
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
            Alert(title: Text("Bakery Nap"), message: Text(problem.detail), dismissButton: .default(Text("OK")))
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

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Text("Recover Bakery Nap")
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
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: 420)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
    }
}
