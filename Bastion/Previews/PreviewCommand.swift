#if DEBUG
    import Foundation

    /// The command line of the preview renderer: `Bastion --render-previews <output-directory>`.
    enum PreviewCommand {
        static let flag = "--render-previews"

        /// The folder to write pictures into, or `nil` for a normal launch.
        static func outputDirectory(in arguments: [String]) -> URL? {
            guard let flagIndex = arguments.firstIndex(of: flag) else {
                return nil
            }
            let pathIndex = arguments.index(after: flagIndex)
            guard pathIndex < arguments.endIndex else {
                PreviewRenderer.fail("Usage: Bastion \(flag) <output-directory>")
            }
            return URL(fileURLWithPath: arguments[pathIndex], isDirectory: true)
        }
    }
#endif
