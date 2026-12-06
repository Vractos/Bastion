import Foundation

/// Names in a sentence, joined as the region joins them: `Social and Video`,
/// `Social, Video and News`.
public enum NamesText {
    public static func joined(_ names: [String], in context: WordingContext = .current) -> String {
        names.formatted(.list(type: .and).locale(context.locale))
    }
}
