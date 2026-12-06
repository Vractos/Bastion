/// The one place the app picks the singular or the plural for a count, so the English rule
/// is not spread over every screen: `1 list`, `3 lists`.
///
/// Both forms are written out in full at the call site, never built by adding an "s", so a
/// form can be a whole sentence that agrees with the count ("1 site has", "6 sites share").
public enum CountText {
    /// The count with its word: `1 minute`, `30 minutes`.
    public static func text(_ count: Int, one: String, other: String) -> String {
        "\(count) \(form(count, one: one, other: other))"
    }

    /// Only the form that fits the count: a word shown apart from its number (a field and its
    /// unit), or a whole sentence that holds the number itself.
    public static func form(_ count: Int, one: String, other: String) -> String {
        count == 1 ? one : other
    }
}
