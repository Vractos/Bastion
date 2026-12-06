#if DEBUG
    import AppKit

    /// Measures the real window, which the preview renderer cannot draw: writes every
    /// window's view tree (class names and frames, origin at the bottom left of the window)
    /// to the file named by `BASTION_DUMP_WINDOW`, then quits. See "Measuring the real window"
    /// in docs/DEVELOPMENT.md.
    enum WindowDump {
        static func scheduleIfAsked() {
            guard let path = ProcessInfo.processInfo.environment["BASTION_DUMP_WINDOW"] else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                var lines: [String] = []
                for window in NSApplication.shared.windows {
                    lines.append("WINDOW \(type(of: window)) title=\(window.title) frame=\(window.frame) styleMask=\(window.styleMask.rawValue) contentLayoutRect=\(window.contentLayoutRect)")
                    if let root = window.contentView?.superview ?? window.contentView {
                        describe(root, depth: 0, into: &lines)
                    }
                }
                do {
                    try lines.joined(separator: "\n").write(toFile: path, atomically: true, encoding: .utf8)
                } catch {
                    print("dump failed: \(error)")
                }
                NSApplication.shared.terminate(nil)
            }
        }

        private static func describe(_ view: NSView, depth: Int, into lines: inout [String]) {
            guard depth < 14 else {
                return
            }
            let frame = view.convert(view.bounds, to: nil)
            let name = String(describing: type(of: view))
            var extra = ""
            if let split = view as? NSSplitView {
                extra = " dividerStyle=\(split.dividerStyle.rawValue)"
            }
            if let layer = view.layer, layer.cornerRadius > 0 {
                extra += " cornerRadius=\(layer.cornerRadius)"
            }
            lines.append("\(String(repeating: "  ", count: depth))\(name) [\(Int(frame.minX)),\(Int(frame.minY)) \(Int(frame.width))x\(Int(frame.height))]\(extra)\(view.isHidden ? " HIDDEN" : "")")
            for subview in view.subviews {
                describe(subview, depth: depth + 1, into: &lines)
            }
        }
    }
#endif
