import SwiftUI

/// Open-source licenses. ScrubPony ships no third-party runtime dependencies —
/// the whole app is its own code plus the vendored C core — so this lists the
/// app and the core, both under Apache-2.0, with links to the full text.
struct LicensesView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private struct Component: Identifiable {
        let id = UUID()
        let name: String
        let detail: String
        let license: String
        let url: String
    }

    private let components: [Component] = [
        Component(name: "ScrubPony (iOS app)",
                  detail: "This app.",
                  license: "Apache-2.0",
                  url: "https://github.com/norsehorse-dev/ScrubPonyIos/blob/main/LICENSE"),
        Component(name: "ScrubPony core",
                  detail: "The C metadata-scrubbing engine, shared with the desktop and Android apps.",
                  license: "Apache-2.0",
                  url: "https://github.com/norsehorse-dev/ScrubPony/blob/main/LICENSE")
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(L.licensesIntro)
                        .font(.callout)
                        .foregroundStyle(Palette.dim)

                    ForEach(components) { component in
                        SectionPanel {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(component.name).foregroundStyle(Palette.ink)
                                Text(component.detail)
                                    .font(.footnote)
                                    .foregroundStyle(Palette.dim)
                                HStack {
                                    Text(component.license)
                                        .font(.spLabel)
                                        .foregroundStyle(Palette.accentBright)
                                    Spacer()
                                    Button("View license") {
                                        if let url = URL(string: component.url) { openURL(url) }
                                    }
                                    .font(.footnote)
                                    .foregroundStyle(Palette.accent)
                                }
                                .padding(.top, 2)
                            }
                        }
                    }

                    Text(L.licensesApacheNote)
                        .font(.footnote)
                        .foregroundStyle(Palette.dim)
                }
                .padding(16)
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle(L.licenses)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L.close) { dismiss() }.tint(Palette.accent)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

#Preview {
    LicensesView()
}
