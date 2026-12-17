import SwiftUI

struct PageDetails: View {
    let shelf: Bookshelf
    let page: Artwork
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dappleTheme) private var theme

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(page.groupName).font(.subheadline.weight(.medium)).foregroundStyle(theme.accent)
                    Text(page.title).galleryTitle()
                    Text(page.description)
                    LabeledContent("Level", value: page.difficulty.rawValue)
                    if let display = shelf.lastDisplays[page.id] {
                        LabeledContent("Last display", value: display)
                    }
                    Divider()
                    Text("From Beyond Every Art’s Dapple collection.")
                    Text("Your drawing stays on this device. Removing the app can remove your work.")
                        .foregroundStyle(.secondary)
                }
                .padding(22)
                .frame(maxWidth: 520)
            }
            .frame(maxWidth: .infinity)
            .background(theme.background)
            .navigationTitle("About this page")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
