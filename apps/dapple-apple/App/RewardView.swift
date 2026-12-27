import SwiftUI

/// This sheet supplies the same explicit provider events as the original
/// rewarded-ad test. No timer, network request or close button earns access.
struct RewardView: View {
    let shelf: Bookshelf
    @State private var simulation: RewardSimulation
    @Environment(\.scenePhase) private var scene
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.dappleTheme) private var theme
    @AccessibilityFocusState private var messageFocus: Bool

    init(shelf: Bookshelf, reward: Reward) {
        self.shelf = shelf
        _simulation = State(initialValue: RewardSimulation(reward: reward))
    }

    private var reward: Reward { simulation.reward }
    private var page: Bool { reward.page != nil }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    preview
                    Text(message)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("reward-message")
                        .accessibilityFocused($messageFocus)
                    actions
                }
                .padding(20)
                .frame(maxWidth: 500)
                .frame(maxWidth: .infinity)
            }
            .accessibilityIdentifier("reward-scroll")
            .background(theme.background)
            .navigationTitle(
                simulation.phase == .unlocked ? (page ? "Page unlocked" : "Themes unlocked") : "Rewarded ad test"
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", action: close)
                        .accessibilityIdentifier("close-reward")
                }
            }
        }
        .onChange(of: scene) { _, phase in
            if phase != .active { simulation.cancel() }
        }
        .onChange(of: simulation.phase) { _, _ in messageFocus = true }
        .onDisappear { simulation.cancel() }
        .accessibilityAction(.escape) { close() }
    }

    private var preview: some View {
        HStack(spacing: 14) {
            if let artwork = reward.page {
                PageImage(shelf: shelf, page: artwork)
                    .frame(width: 72, height: 88)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            } else {
                HStack(spacing: -14) {
                    ThemePreview(shelf: shelf, choice: .dawn).frame(width: 62)
                    ThemePreview(shelf: shelf, choice: .dusk).frame(width: 62).offset(y: 6)
                }
                .padding(.vertical, 7)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(kicker).font(.subheadline.weight(.medium)).foregroundStyle(theme.accent)
                Text(reward.title).font(.system(.title2, design: .serif, weight: .bold))
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(theme.panel, in: RoundedRectangle(cornerRadius: 18))
    }

    private var kicker: String {
        if case .playing = simulation.phase { return "Simulated ad" }
        return page ? "Today’s unlock" : "Theme pack"
    }

    private var message: String {
        switch simulation.phase {
        case .offer:
            return
                "Complete one simulated ad to unlock \(reward.title) on this device. Your free pages and themes stay available if you skip."
        case .playing:
            return "Choose a test outcome. No ad network is connected."
        case .skipped:
            return "Test ad skipped. \(reward.title) is still locked."
        case .interrupted:
            return "The test ad was interrupted. \(reward.title) is still locked."
        case .failed:
            return "The test ad failed. \(reward.title) is still locked."
        case .storageError:
            return "Couldn’t save access. \(reward.title) is still locked. Free some space and try again."
        case .unlocked:
            return page
                ? "You can now open \(reward.title) in Search on this device."
                : "Both themes are saved on this device. You can switch between them in Settings."
        }
    }

    @ViewBuilder private var actions: some View {
        switch simulation.phase {
        case .playing(let attempt):
            primary("Complete test ad", id: "complete-ad") { finish(.complete, attempt: attempt) }
            let layout =
                type >= .xxLarge ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
            layout {
                SecondaryAction(title: "Skip") { finish(.skip, attempt: attempt) }
                    .accessibilityIdentifier("skip-ad")
                SecondaryAction(title: "Simulate error") { finish(.error, attempt: attempt) }
                    .accessibilityIdentifier("fail-ad")
            }
        case .unlocked:
            if let artwork = reward.page {
                primary("Open \(artwork.title)", id: "open-reward") {
                    close()
                    shelf.open(artwork)
                }
            } else {
                ForEach([Appearance.dawn, .dusk], id: \.self) { choice in
                    primary("Use " + choice.rawValue, id: "use-" + choice.rawValue.lowercased()) {
                        shelf.editKit { $0.appearance = choice }
                        close()
                    }
                }
            }
        default:
            primary(simulation.phase == .offer ? "Start test ad" : "Try test ad again", id: "start-ad") {
                guard shelf.offersTestAds, scene == .active else { return }
                simulation.start()
            }
            SecondaryAction(title: page ? "Back to Home" : "Back to Settings", action: close)
        }
    }

    private func primary(_ label: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).primaryAction()
        }
        .buttonStyle(PressFeedback())
        .accessibilityIdentifier(id)
    }

    private func finish(_ outcome: RewardSimulation.Outcome, attempt: UUID) {
        guard shelf.offersTestAds, shelf.reward == reward else { return }
        if simulation.finish(outcome, attempt: attempt, active: scene == .active, receipts: shelf.storage.receipts)
        {
            shelf.applyReward(reward)
        }
    }

    private func close() {
        simulation.cancel()
        shelf.reward = nil
    }
}
