extension BastionJSON {
    /// A short reason for a failure to encode or decode, for a log: what kind of failure it
    /// was and where, such as `missing key "measurement" at reportUsage`.
    ///
    /// Gotcha: built only from the kind and the coding path, never from the error's own
    /// description. That can quote the value that failed (`Domain` quotes the text it could
    /// not read), and the value can be a site from the user's lists.
    public static func reason(for error: any Error) -> String {
        switch error {
        case DecodingError.typeMismatch(let type, let context):
            "type mismatch, expected \(type), at \(path(context.codingPath))"
        case DecodingError.valueNotFound(let type, let context):
            "missing value of type \(type) at \(path(context.codingPath))"
        case DecodingError.keyNotFound(let key, let context):
            "missing key \"\(key.stringValue)\" at \(path(context.codingPath))"
        case DecodingError.dataCorrupted(let context):
            "unreadable value at \(path(context.codingPath))"
        case EncodingError.invalidValue(_, let context):
            "value that cannot be encoded at \(path(context.codingPath))"
        default:
            "\(type(of: error))"
        }
    }

    /// The coding path as `submit.change.addRule`, with `[2]` for an array index; `the top
    /// level` when it is empty (not JSON at all, for example).
    private static func path(_ codingPath: [any CodingKey]) -> String {
        guard !codingPath.isEmpty else {
            return "the top level"
        }
        var path = ""
        for key in codingPath {
            if let index = key.intValue {
                path += "[\(index)]"
            } else {
                path += path.isEmpty ? key.stringValue : ".\(key.stringValue)"
            }
        }
        return path
    }
}
