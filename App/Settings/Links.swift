import Foundation

/// Every external link the app exposes, pointed at ScrubPony. Centralised so
/// the URLs live in one place — mirrors Android's `Links`.
enum Links {
    static let website = "https://scrubpony.app"
    static let privacy = "https://scrubpony.app/privacy.php"
    static let terms = "https://scrubpony.app/terms.php"
    static let guides = "https://scrubpony.app/guides"
    static let appSource = "https://github.com/norsehorse-dev/ScrubPonyIos"
    static let coreSource = "https://github.com/norsehorse-dev/ScrubPony"
    static let ponyFamily = "https://pony.norsehor.se"
    static let feedbackEmail = "norsehorse@norsehor.se"

    struct PonyApp: Identifiable {
        let id = UUID()
        let name: String
        let subtitleKey: String   // localized via the string catalog
        let url: String
    }

    /// "More from NorseHorse" cross-promo — the family, minus ScrubPony itself.
    /// Subtitles resolve through the localized string keys ported from Android.
    static let ponyApps: [PonyApp] = [
        PonyApp(name: "The Pony family", subtitleKey: "more_ponyfamily_subtitle", url: ponyFamily),
        PonyApp(name: "PGPony", subtitleKey: "more_pgpony_subtitle", url: "https://pgpony.app"),
        PonyApp(name: "AgePony", subtitleKey: "more_agepony_subtitle", url: "https://agepony.com"),
        PonyApp(name: "QuorumPony", subtitleKey: "more_quorumpony_subtitle", url: "https://quorumpony.com"),
        PonyApp(name: "CarrierPony", subtitleKey: "more_carrierpony_subtitle", url: "https://carrierpony.com"),
        PonyApp(name: "BurnPony", subtitleKey: "more_burnpony_subtitle", url: "https://burnpony.app"),
        PonyApp(name: "VaultPony", subtitleKey: "more_vaultpony_subtitle", url: "https://vaultpony.app"),
        PonyApp(name: "PassPony", subtitleKey: "more_passpony_subtitle", url: "https://passpony.app"),
        PonyApp(name: "RelayPony", subtitleKey: "more_relaypony_subtitle", url: "https://relaypony.app")
    ]

    /// A pre-filled feedback mailto URL, mirroring Android's `sendFeedback`.
    static func feedbackURL(version: String) -> URL? {
        let subject = "ScrubPony iOS Feedback (\(version))"
        let body = "\n\n---\nApp: ScrubPony \(version)\niOS device"
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = feedbackEmail
        components.queryItems = [
            URLQueryItem(name: "subject", value: subject),
            URLQueryItem(name: "body", value: body)
        ]
        return components.url
    }
}
