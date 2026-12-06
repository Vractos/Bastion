import Foundation

/// The one JSON configuration used for the state file and for messages between app and
/// daemon, so both sides always read what the other wrote. Both encoders keep the default
/// date encoding, which is what the one decoder reads.
public enum BastionJSON {
    /// Keys are sorted so the same value always produces the same bytes.
    ///
    /// Gotcha: dates keep the default encoding (seconds as a number) on purpose. ISO 8601 text
    /// drops fractions of a second, and a value would no longer equal itself after a round trip.
    public static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    /// For messages between app and daemon, which go out once a second and are never
    /// compared byte for byte: the same as `makeEncoder()` without sorting the keys of every
    /// container, which the decoder does not care about.
    public static func makeWireEncoder() -> JSONEncoder {
        JSONEncoder()
    }

    public static func makeDecoder() -> JSONDecoder {
        JSONDecoder()
    }
}
