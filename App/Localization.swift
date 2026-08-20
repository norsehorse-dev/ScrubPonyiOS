import Foundation

/// Central access to the localized strings (Localizable.strings, ported from the
/// Android strings.xml plus a few iOS-only keys). Plain properties for static
/// strings; functions for the format strings, so call sites stay readable and
/// every key lives in one place.
enum L {
    private static func s(_ key: String) -> String {
        LocalizationManager.shared.string(key)
    }

    /// Resolve a runtime key (used for the cross-promo subtitles).
    static func key(_ k: String) -> String { s(k) }

    // Navigation
    static var navScrub: String { s("nav_scrub") }
    static var navSettings: String { s("nav_settings") }

    // Scrub — idle
    static var tagline: String { s("scrub_tagline") }
    static var headline: String { s("scrub_headline") }
    static var pickHint: String { s("scrub_pick_hint") }
    static var choosePhotos: String { s("scrub_choose_photos") }
    static var pickFromFiles: String { s("scrub_pick_from_files") }
    static var filesNote: String { s("scrub_files_note") }
    static var privacyNote: String { s("ios_privacy_note") }

    // Scrub — processing
    static var working: String { s("scrub_working") }
    static func progress(_ done: Int, _ total: Int) -> String {
        String(format: s("scrub_progress"), done, total)
    }

    // Scrub — export / results
    static var saveToPhotos: String { s("ios_save_photos") }
    static var saveToFiles: String { s("scrub_save_files") }
    static var share: String { s("scrub_share") }
    static var startOver: String { s("scrub_start_over") }
    static var resultsHeader: String { s("scrub_results_header") }
    static func summaryCounts(_ a: Int, _ b: Int, _ c: Int, _ d: Int) -> String {
        String(format: s("scrub_summary_counts"), a, b, c, d)
    }
    static func summaryBytes(_ n: Int) -> String { String(format: s("scrub_summary_bytes"), n) }
    static func summaryGps(_ n: Int) -> String { String(format: s("scrub_summary_gps"), n) }
    static func summaryOrientation(_ n: Int) -> String { String(format: s("scrub_summary_orientation"), n) }

    static var outcomeScrubbed: String { s("outcome_scrubbed") }
    static var outcomeClean: String { s("outcome_clean") }
    static var outcomeUnsupported: String { s("outcome_unsupported") }
    static var outcomeFailed: String { s("outcome_failed") }

    // Save-to-Photos results
    static var photosSavedOne: String { s("photos_saved_one") }
    static func photosSavedMany(_ n: Int) -> String { String(format: s("photos_saved_many"), n) }
    static func photosPartial(_ saved: Int, _ failed: Int) -> String {
        String(format: s("photos_partial"), saved, failed)
    }
    static var photosDenied: String { s("photos_denied") }
    static var photosFailed: String { s("photos_failed") }

    // Settings — sections
    static var settingsTitle: String { s("settings_title") }
    static var howHeader: String { s("settings_how_header") }
    static var howBody: String { s("settings_how_body") }
    static var limitsBody: String { s("settings_limits_body") }
    static var optionsHeader: String { s("settings_options_header") }
    static var optionKeepOrientation: String { s("option_keep_orientation") }
    static var optionKeepOrientationSub: String { s("option_keep_orientation_sub") }
    static var optionStrict: String { s("option_strict") }
    static var optionStrictSub: String { s("option_strict_sub") }
    static var appearanceHeader: String { s("settings_appearance_header") }
    static var language: String { s("settings_language") }
    static var moreHeader: String { s("settings_more_header") }
    static var appSource: String { s("settings_app_source") }
    static var coreSource: String { s("settings_core_source") }
    static var supportHeader: String { s("settings_support_header") }
    static var website: String { s("settings_website") }
    static var guides: String { s("settings_guides") }
    static var feedback: String { s("settings_feedback") }
    static var privacy: String { s("settings_privacy") }
    static var terms: String { s("settings_terms") }
    static var aboutHeader: String { s("settings_about_header") }
    static var version: String { s("settings_version") }
    static var licenses: String { s("settings_licenses") }
    static var replayTour: String { s("settings_replay_tour") }
    static var familyFooter: String { s("settings_family_footer") }

    // Language picker
    static var languageSheetTitle: String { s("language_sheet_title") }
    static var languageSystem: String { s("language_system") }
    static var languageRestart: String { s("language_restart") }
    static var languageOpenSettings: String { s("language_open_settings") }

    // Licenses
    static var close: String { s("action_close") }
    static var licensesIntro: String { s("licenses_intro") }
    static var licensesApacheNote: String { s("licenses_apache_note") }

    // Onboarding
    static var onboardLanguageTitle: String { s("onboard_language_title") }
    static var onboardContinue: String { s("onboard_continue") }
    static var onboardSkip: String { s("onboard_skip") }
    static var onboardNext: String { s("onboard_next") }
    static var onboardStart: String { s("onboard_start") }
    static var onboardWelcomeTitle: String { s("onboard_welcome_title") }
    static var onboardWelcomeBody: String { s("onboard_welcome_body") }
    static var onboardLocalTitle: String { s("onboard_local_title") }
    static var onboardLocalBody: String { s("onboard_local_body") }
    static var onboardFormatsTitle: String { s("onboard_formats_title") }
    static var onboardFormatsBody: String { s("onboard_formats_body") }
    static var onboardShareTitle: String { s("onboard_share_title") }
    static var onboardShareBody: String { s("onboard_share_body") }
}
