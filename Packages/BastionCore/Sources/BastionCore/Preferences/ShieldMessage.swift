/// The sentence shown in quotes at the foot of every shield page, such as "Not now. You
/// chose this earlier." The app owns the wording of the presets; this type only makes sure
/// that whatever text is chosen fits on the page as one short line of plain text.
///
/// Cosmetic, like the accent: the app keeps the choice and the daemon never reads it.
public struct ShieldMessage: Sendable, Equatable {
    /// The cap of the Settings field, counted in characters as a person sees them (an emoji
    /// or an accented letter is one), to match its "25/120" counter.
    public static let maximumLength = 120

    /// A second cap, in Unicode scalars. Gotcha: a single character can hold any number of
    /// combining marks, so 120 characters alone do not bound the size of the shield's
    /// address. 480 leaves room for four scalars per character, which covers flags, skin
    /// tones and family emoji.
    public static let maximumScalars = 480

    /// The text as the page shows it, between quotes the page adds.
    public let text: String

    /// The message for `raw`, or `nil` when nothing is left to show (empty, or only spaces).
    /// Own text left empty therefore shows no message, the same as choosing None.
    ///
    /// The page shows one paragraph, so control characters and line or paragraph breaks
    /// become spaces, runs of white space become one space, and the ends are trimmed.
    /// Direction overrides and isolates are removed: a right-to-left override left open
    /// would also turn the closing quote around. Anything longer than the caps is cut, on a
    /// whole character.
    public init?(_ raw: String) {
        let flattened = String(String.UnicodeScalarView(raw.unicodeScalars.compactMap(ShieldMessage.flattened)))
        let words = flattened.split(whereSeparator: \.isWhitespace)
        var capped = ShieldMessage.limited(words.joined(separator: " "))
        // Gotcha: the cut can land just after the space between two words.
        while capped.last?.isWhitespace == true {
            capped.removeLast()
        }
        guard !capped.isEmpty else {
            return nil
        }
        text = capped
    }

    /// `text` cut to at most `maximumLength` characters and `maximumScalars` scalars, and
    /// nothing else: the Settings field uses it while the person types, so a space typed
    /// between two words stays where it is. A character that does not fit whole is left
    /// out, never split.
    public static func limited(_ text: String) -> String {
        var kept = ""
        var scalarCount = 0
        for character in text.prefix(maximumLength) {
            scalarCount += character.unicodeScalars.count
            guard scalarCount <= maximumScalars else {
                break
            }
            kept.append(character)
        }
        return kept
    }

    /// One scalar as the page shows it: breaks and controls as a space, direction controls
    /// left out, everything else as it is.
    private static func flattened(_ scalar: Unicode.Scalar) -> Unicode.Scalar? {
        if directionControls.contains(scalar.value) {
            return nil
        }
        switch scalar.properties.generalCategory {
        case .control, .lineSeparator, .paragraphSeparator:
            return " "
        default:
            return scalar
        }
    }

    /// U+202A to U+202E (embeddings and overrides) and U+2066 to U+2069 (isolates). The
    /// marks U+200E and U+200F are kept: they only nudge neutral characters and cannot
    /// reach past the paragraph.
    private static let directionControls: Set<UInt32> = [
        0x202A, 0x202B, 0x202C, 0x202D, 0x202E, 0x2066, 0x2067, 0x2068, 0x2069,
    ]
}
