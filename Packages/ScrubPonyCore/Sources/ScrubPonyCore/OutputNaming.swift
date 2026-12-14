import Foundation

/// The name a clean copy is saved and shared under. Same rule as Android's
/// `OutputNaming`.
///
/// A scrubbed file used to be called `<stem>-scrubbed-<8 hex>.<ext>`, which said
/// on its face that the file had been through a scrubbing tool. The rule now is:
/// keep the original name, unless the name itself carries a capture date or
/// timestamp (IMG_20261107_231000.jpg, Screenshot 2026-11-07 at 23.10.00.png,
/// 1730000000000.jpg), in which case the copy gets a camera-style IMG_#### name.
/// A dated name would put back the date the scrub just removed. The same
/// camera-style name is used when the source gave no real name: nothing at all,
/// or a placeholder such as a bare UUID.
public enum OutputNaming {

    // yyyymmdd, optionally with a separator between the parts.
    private static let date = try! NSRegularExpression(
        pattern: #"(?<!\d)(?:19|20)\d{2}[-_. ]?(?:0[1-9]|1[0-2])[-_. ]?(?:0[1-9]|[12]\d|3[01])"#)

    // Unix time in seconds (10 digits) or milliseconds (13 digits).
    private static let epoch = try! NSRegularExpression(
        pattern: #"(?<!\d)1\d{9}(?:\d{3})?(?!\d)"#)

    private static let uuid = try! NSRegularExpression(
        pattern: #"^[0-9A-Fa-f]{8}-?[0-9A-Fa-f]{4}-?[0-9A-Fa-f]{4}-?[0-9A-Fa-f]{4}-?[0-9A-Fa-f]{12}$"#)

    private static let unsafe = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters)

    private static let maxStem = 120

    private static let aliases: [String: Set<String>] = [
        "jpg": ["jpg", "jpeg", "jpe", "jfif"],
        "png": ["png"],
        "webp": ["webp"],
        "heic": ["heic", "heif"]
    ]

    private static func matches(_ regex: NSRegularExpression, _ text: String) -> Bool {
        regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    /// True when `stem` carries something that reads as a capture date or time.
    public static func carriesDate(_ stem: String) -> Bool {
        matches(date, stem) || matches(epoch, stem)
    }

    /// True when `stem` is a placeholder the system made up, not a name the
    /// photo ever had.
    public static func isPlaceholder(_ stem: String) -> Bool {
        matches(uuid, stem) || stem == "FullSizeRender"
    }

    /// A camera-style name with a random four-digit number.
    public static func neutralName(ext: String) -> String {
        String(format: "IMG_%04d", Int.random(in: 0..<10000)) + "." + ext
    }

    private static func split(_ name: String?) -> (stem: String, ext: String) {
        guard let name else { return ("", "") }
        let cleaned = String(String.UnicodeScalarView(
            name.unicodeScalars.map { unsafe.contains($0) ? "_" : $0 }))
            .trimmingCharacters(in: .whitespaces)
        var stem = cleaned
        var ext = ""
        if let dot = cleaned.lastIndex(of: ".") {
            stem = String(cleaned[..<dot])
            ext = String(cleaned[cleaned.index(after: dot)...])
        }
        stem = stem.trimmingCharacters(in: .whitespaces)
        while stem.hasSuffix(".") { stem.removeLast() }
        return (stem, ext)
    }

    /// The name to show for a picked item: its own name when it has a real one,
    /// otherwise a camera-style name. A dated name is still shown as it is; only
    /// the saved copy is renamed.
    public static func shownName(_ name: String?, fallbackExt: String) -> String {
        let (stem, ext) = split(name)
        if stem.isEmpty || isPlaceholder(stem) {
            return neutralName(ext: ext.isEmpty ? fallbackExt : ext)
        }
        return ext.isEmpty ? stem : stem + "." + ext
    }

    /// The name for a clean copy of `original`, whose bytes the core wrote as
    /// `formatExt` ("jpg", "png", "webp" or "heic"). The original extension is
    /// kept as typed (.JPG, .jpeg, .HEIC) when it agrees with the real format,
    /// and replaced when it does not.
    public static func outputName(original: String?, formatExt: String) -> String {
        let (stem, typedExt) = split(original)
        let ext = aliases[formatExt, default: []].contains(typedExt.lowercased()) ? typedExt : formatExt
        if stem.isEmpty || isPlaceholder(stem) || carriesDate(stem) {
            return neutralName(ext: ext)
        }
        return String(stem.prefix(maxStem)) + "." + ext
    }
}
