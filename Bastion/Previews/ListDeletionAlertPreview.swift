#if DEBUG
    import AppKit
    import BastionCore
    import BastionWording
    import SwiftUI

    /// The alert that confirms deleting a list, drawn by `NSAlert` with the words the Block
    /// lists screen gives SwiftUI's `.alert` (`ListDeletionText`, from the same consequences).
    ///
    /// Gotcha: a stand-in. The screen's alert is SwiftUI's, which the renderer cannot open;
    /// SwiftUI puts up an `NSAlert` too, so title, message and buttons are the same, but the
    /// sheet it runs in and the button order are SwiftUI's to decide.
    struct ListDeletionAlertPreview {
        let text: ListDeletionText

        /// `nil` for a scene that is not about the alert.
        init?(scene: PreviewScene) {
            let list: BlockList
            switch scene {
            case .listDeleteAlert: list = PreviewSampleData.social
            case .listDeleteAlertEmpty: list = PreviewSampleData.reading
            case .listDeleteAlertLimitKeepsSites: list = PreviewSampleData.news
            default: return nil
            }
            text = ListDeletionText(deleting: list, in: scene.snapshot(at: .now))
        }

        func png(in theme: PreviewTheme) throws(LayerTreePicture.Failure) -> Data {
            let alert = NSAlert()
            alert.messageText = text.title
            alert.informativeText = text.message
            // As SwiftUI orders a cancel and a destructive button: Cancel is the default.
            alert.addButton(withTitle: "Cancel")
            let delete = alert.addButton(withTitle: text.deleteButtonTitle)
            delete.hasDestructiveAction = true
            let window = alert.window
            window.appearance = NSAppearance(named: theme.appearanceName)
            alert.layout()

            let drawn = window.contentView?.superview ?? window.contentView
            drawn?.wantsLayer = true
            drawn?.layoutSubtreeIfNeeded()
            drawn?.displayIfNeeded()
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.3))
            guard let drawn else {
                throw .noImage
            }
            var background = NSColor.windowBackgroundColor.cgColor
            window.effectiveAppearance.performAsCurrentDrawingAppearance {
                background = NSColor.windowBackgroundColor.cgColor
            }
            let picture = LayerTreePicture(
                size: drawn.bounds.size,
                scale: OffscreenWindow.scale,
                isFlipped: drawn.layer?.isGeometryFlipped ?? drawn.isFlipped,
                background: background
            )
            return try picture.png(taking: drawn.layer?.sublayers ?? [])
        }
    }
#endif
