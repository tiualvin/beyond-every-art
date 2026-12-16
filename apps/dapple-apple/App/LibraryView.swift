import SwiftUI

struct LibraryView: View {
    let studio: Studio
    @Environment(\.dynamicTypeSize) private var type
    @State private var info = false
    @AccessibilityFocusState private var cardFocused: Bool

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let side = size.width > size.height && size.width >= 500 && !type.isAccessibilitySize
            let compact = size.height < 620
            let margin: CGFloat = size.width >= 700 ? 40 : 22
            ScrollView {
                VStack(alignment: .leading, spacing: compact ? 8 : 18) {
                    HStack(spacing: 16) {
                        Text("Library")
                            .font(.system(.largeTitle, design: .serif, weight: .bold))
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        options
                    }
                    .frame(minHeight: 48)
                    .padding(.top, compact ? 6 : 14)
                    if studio.hasSaveError { SaveWarning(studio: studio) }
                    Button(action: studio.open) {
                        if side {
                            HStack(spacing: min(68, size.width * 0.065)) {
                                printPreview(maxHeight: max(190, min(660, size.height - 134)))
                                    .frame(maxWidth: size.width * 0.4)
                                details(wide: true, compact: compact)
                                    .frame(maxWidth: 370)
                            }
                            .padding(.vertical, compact ? 6 : 16)
                            .frame(maxWidth: .infinity, minHeight: max(0, size.height - (compact ? 94 : 135)))
                        } else {
                            VStack(spacing: compact ? 18 : 28) {
                                printPreview(maxHeight: max(220, min(660, size.height - (compact ? 254 : 307))))
                                details(wide: false, compact: compact)
                                    .frame(maxWidth: 382)
                            }
                            .padding(.vertical, compact ? 10 : 18)
                            .frame(maxWidth: .infinity, minHeight: max(0, size.height - (compact ? 90 : 136)))
                        }
                    }
                    .buttonStyle(PressFeedback())
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(studio.started ? "Continue Bakery Nap" : "Start Bakery Nap")
                    .accessibilityValue(studio.saveStatus)
                    .accessibilityHint("Little Companions. A tabby sleeps in the window above a bakery counter.")
                    .accessibilityIdentifier("open-bakery")
                    .accessibilityFocused($cardFocused)
                }
                .frame(maxWidth: 1000)
                .padding(.horizontal, margin)
                .padding(.bottom, compact ? 12 : 26)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .alert("Bakery Nap", isPresented: $info) {
            Button("Done", role: .cancel) {}
        } message: {
            Text(
                "Little Companions\nFrom Beyond Every Art\n\nYour drawings stay on this device. Removing the app can remove your work.\n\nDisplay · \(studio.gpu == nil || studio.softwareDisplay ? "Software" : "Metal")"
            )
        }
        .onAppear { cardFocused = true }
    }

    private func printPreview(maxHeight: CGFloat) -> some View {
        Image(decorative: studio.cover, scale: 1)
            .resizable().interpolation(.high).scaledToFit()
            .frame(maxHeight: maxHeight)
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(.black.opacity(0.08)))
            .shadow(color: .black.opacity(0.15), radius: 13, x: 0, y: 8)
            .shadow(color: .black.opacity(0.07), radius: 2, x: 0, y: 1)
            .rotationEffect(.degrees(-2.2))
    }

    private func details(wide: Bool, compact: Bool) -> some View {
        VStack(alignment: wide ? .leading : .center, spacing: compact ? 5 : 9) {
            Text(BakeryNap.collection)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            Text(BakeryNap.title)
                .font(.system(wide && !compact ? .largeTitle : .title, design: .serif, weight: .bold))
            if wide && !compact {
                Text(BakeryNap.description)
                    .font(.body).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
            }
            HStack(spacing: 10) {
                Text(studio.started ? "Continue coloring" : "Start coloring")
                Image(systemName: "arrow.right").fontWeight(.semibold)
            }
            .primaryAction()
            .padding(.top, compact ? 7 : 15)
            if studio.started && !studio.pageError {
                Text(studio.saving ? "Saving…" : "Saved on this device")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(wide ? .leading : .center)
        .foregroundStyle(.primary)
    }

    private var options: some View {
        Menu {
            Picker(
                "Appearance",
                selection: Binding(
                    get: { studio.kit.appearance },
                    set: { next in
                        studio.editKit { $0.appearance = next }
                    })
            ) {
                ForEach(Appearance.allCases, id: \.self) { item in Text(item.rawValue).tag(item) }
            }
            Toggle("Starter colors", isOn: Binding(get: { studio.starter }, set: studio.setStarter))
            Toggle(
                "Haptic on hold",
                isOn: Binding(
                    get: { studio.kit.haptics },
                    set: { enabled in
                        studio.editKit { $0.haptics = enabled }
                    }))
            Button {
                info = true
            } label: {
                Label("About this page", systemImage: "info.circle")
            }
        } label: {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 21, weight: .medium))
                .frame(width: 48, height: 48)
                .background(Color.primary.opacity(0.065), in: Circle())
                .foregroundStyle(.primary)
        }
        .tint(.primary)
        .accessibilityLabel("Page settings")
        .accessibilityIdentifier("settings")
    }
}
