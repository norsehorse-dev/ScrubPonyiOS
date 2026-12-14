import SwiftUI

/// The Settings tab. Same shape as the sibling apps: stacked labelled panels,
/// the scrub-option toggles, the NorseHorse cross-promo, support and legal
/// links, and an About block with the licenses screen and a tour replay.
struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.openURL) private var openURL

    @ObservedObject private var localization = LocalizationManager.shared

    private enum ActiveSheet: Identifiable {
        case licenses, language
        var id: Int { hashValue }
    }
    @State private var activeSheet: ActiveSheet?

    private var currentLanguageName: String {
        switch localization.language {
        case nil: return L.languageSystem
        case "en": return "English"
        case "de": return "Deutsch"
        case "es": return "Español"
        case "fr": return "Français"
        case "ja": return "日本語"
        case "pt-BR": return "Português (Brasil)"
        case "ru": return "Русский"
        case "zh-Hans": return "简体中文"
        default: return localization.language ?? L.languageSystem
        }
    }

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String
        return b.map { "\(v) (\($0))" } ?? v
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(L.settingsTitle)
                    .font(.spHeadline)
                    .foregroundStyle(Palette.ink)
                    .accessibilityIdentifier("settingsScreen")

                howItWorks
                scrubOptions
                appearance
                moreFromNorseHorse
                support
                about

                Text(L.familyFooter)
                    .font(.footnote)
                    .foregroundStyle(Palette.dim)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 4)
            }
            .padding(16)
        }
        .background(Palette.background.ignoresSafeArea())
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .licenses: LicensesView()
            case .language: LanguagePickerView()
            }
        }
    }

    // MARK: - Sections

    private var howItWorks: some View {
        SectionPanel(header: L.howHeader) {
            Text(L.howBody)
                .font(.callout)
                .foregroundStyle(Palette.ink)
            Text(L.limitsBody)
                .font(.callout)
                .foregroundStyle(Palette.dim)
        }
    }

    private var scrubOptions: some View {
        SectionPanel(header: L.optionsHeader) {
            ToggleRow(
                title: L.optionKeepOrientation,
                subtitle: L.optionKeepOrientationSub,
                isOn: $settings.keepOrientation
            )
            RowDivider()
            ToggleRow(
                title: L.optionStrict,
                subtitle: L.optionStrictSub,
                isOn: $settings.strict
            )
        }
    }

    private var appearance: some View {
        SectionPanel(header: L.appearanceHeader) {
            ActionRow(title: L.language, value: currentLanguageName) {
                activeSheet = .language
            }
        }
    }

    private var moreFromNorseHorse: some View {
        SectionPanel(header: L.moreHeader) {
            ForEach(Array(Links.ponyApps.enumerated()), id: \.element.id) { index, app in
                if index > 0 { RowDivider() }
                TwoLineRow(title: app.name, subtitle: L.key(app.subtitleKey), external: true) {
                    open(app.url)
                }
            }
            RowDivider()
            TwoLineRow(title: L.appSource, subtitle: "github.com/norsehorse-dev/ScrubPonyIos", external: true) {
                open(Links.appSource)
            }
            RowDivider()
            TwoLineRow(title: L.coreSource, subtitle: "github.com/norsehorse-dev/ScrubPony", external: true) {
                open(Links.coreSource)
            }
        }
    }

    private var support: some View {
        SectionPanel(header: L.supportHeader) {
            LinkRow(L.website) { open(Links.website) }
            RowDivider()
            LinkRow(L.guides) { open(Links.guides) }
            RowDivider()
            LinkRow(L.feedback) {
                if let url = Links.feedbackURL(version: version) { openURL(url) }
            }
            RowDivider()
            LinkRow(L.privacy) { open(Links.privacy) }
            RowDivider()
            LinkRow(L.terms) { open(Links.terms) }
        }
    }

    private var about: some View {
        SectionPanel(header: L.aboutHeader) {
            HStack {
                Text(L.version).foregroundStyle(Palette.ink)
                Spacer()
                Text(version).font(.spLabel).foregroundStyle(Palette.dim)
            }
            .padding(.vertical, 6)
            RowDivider()
            LinkRow(L.licenses, accent: false) { activeSheet = .licenses }
            RowDivider()
            LinkRow(L.replayTour, accent: false) { settings.hasSeenOnboarding = false }
        }
    }

    private func open(_ string: String) {
        if let url = URL(string: string) { openURL(url) }
    }
}

// MARK: - Reusable settings building blocks

struct SectionPanel<Content: View>: View {
    let header: String?
    @ViewBuilder let content: Content

    init(header: String? = nil, @ViewBuilder content: () -> Content) {
        self.header = header
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let header {
                Text(header.uppercased())
                    .font(.spLabel)
                    .foregroundStyle(Palette.dim)
                    .padding(.leading, 6)
            }
            VStack(alignment: .leading, spacing: 2) {
                content
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.panel, in: RoundedRectangle(cornerRadius: 14))
        }
    }
}

struct RowDivider: View {
    var body: some View {
        Rectangle()
            .fill(Palette.line)
            .frame(height: 1)
            .padding(.vertical, 2)
    }
}

struct ToggleRow: View {
    let title: String
    let subtitle: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(Palette.ink)
                Text(subtitle).font(.footnote).foregroundStyle(Palette.dim)
            }
        }
        .tint(Palette.accent)
        .padding(.vertical, 6)
    }
}

struct LinkRow: View {
    let text: String
    var accent = true
    let action: () -> Void

    init(_ text: String, accent: Bool = true, action: @escaping () -> Void) {
        self.text = text
        self.accent = accent
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack {
                Text(text).foregroundStyle(accent ? Palette.accent : Palette.ink)
                Spacer()
                Text("↗").foregroundStyle(Palette.dim)
            }
            .contentShape(Rectangle())
            .padding(.vertical, 10)
        }
        .buttonStyle(.plain)
    }
}

struct TwoLineRow: View {
    let title: String
    let subtitle: String
    var external = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(Palette.ink)
                    Text(subtitle).font(.footnote).foregroundStyle(Palette.dim)
                }
                Spacer()
                if external { Text("↗").foregroundStyle(Palette.dim) }
            }
            .contentShape(Rectangle())
            .padding(.vertical, 10)
        }
        .buttonStyle(.plain)
    }
}

struct ActionRow: View {
    let title: String
    let value: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title).foregroundStyle(Palette.ink)
                Spacer()
                Text(value).foregroundStyle(Palette.dim)
                Text("›").foregroundStyle(Palette.dim)
            }
            .contentShape(Rectangle())
            .padding(.vertical, 10)
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    SettingsView()
        .environmentObject(AppSettings())
        .preferredColorScheme(.dark)
}
