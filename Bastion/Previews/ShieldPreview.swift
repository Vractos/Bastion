#if DEBUG
    import AppKit
    import BastionCore
    import WebKit

    /// Pictures of the shield page, drawn by WebKit in a window that is never put on screen:
    /// the bundled `shield.html` opened with the address the watcher would build
    /// (`ShieldQuery`), so the accent and the message reach it the way they do in a browser.
    ///
    /// Gotcha: WebKit, not Dia or Safari. The layout and the line clamp are the same engine
    /// as Safari's; Dia (Chromium) still has to be checked by hand.
    enum ShieldPreview {
        enum Failure: Error, LocalizedError {
            case pageMissing
            case badAddress(String)
            case notLoaded(String)
            case noPicture(String)
            case buttonNotEnabled(String)

            var errorDescription: String? {
                switch self {
                case .pageMissing: "shield.html is not in the app bundle"
                case .badAddress(let name): "The shield address for \(name) could not be made"
                case .notLoaded(let name): "The shield page for \(name) did not load in time"
                case .noPicture(let name): "WebKit gave no picture of the shield for \(name)"
                case .buttonNotEnabled(let name): "The Open button of \(name) did not wake up after the gap"
                }
            }
        }

        /// One shield to draw.
        private struct Case {
            let name: String
            let theme: PreviewTheme
            let size: CGSize
            let host: String
            let reason: BlockReason
            /// Seconds from now to the end of the block, for the blocks that count down.
            let secondsLeft: Double?
            let limitMinutes: Int?
            let appearance: ShieldAppearance
            /// Named on a schedule's shield.
            var scheduleName: String?
            /// What an opens shield says about its limit (`ShieldQuery.items`).
            var opens: ShieldOpens?
            /// Seconds from now to the end of the gap, for an opens shield whose gap runs: its
            /// availability is made when the page is drawn, so the gap has not ended by then.
            var gapSeconds: Double?
        }

        /// A long message: 119 characters, two full lines at 480 px.
        private static let longMessage = ShieldMessage(
            "Close the laptop and walk around the block. The draft will still be there, and so will the questions you came here for."
        )
        private static let notNow = ShieldMessage(ShieldMessagePreset.notNow.text)
        private static let stillHere = ShieldMessage(ShieldMessagePreset.stillHereLater.text)
        private static let wide = CGSize(width: 1440, height: 900)
        /// Half of `wide`: 720 wide, as for two shields side by side.
        private static let half = CGSize(width: 720, height: 900)
        /// 37:42, the sample countdown, with half a second to spare for loading.
        private static let sampleCountdown: Double = 37 * 60 + 42 + 0.5
        /// The token every sample opens shield carries.
        private static let sampleToken = OpenToken(text: "0123456789abcdef0123456789abcdef")
        /// The gap of the opens-gap sample: long enough to take its picture with the button
        /// still waiting, short enough to wait for.
        private static let sampleGap: Double = 3
        /// How long after the gap's end the page gets to wake its button up.
        private static let wakeAllowance: TimeInterval = 1

        /// An opens shield of a limit with five opens of 20 minutes, 30 minutes apart.
        private static func opensCase(
            _ name: String, theme: PreviewTheme, host: String, availability: OpenAvailability, left: Int,
            gapSeconds: Double? = nil
        ) -> Case {
            let limitID = UUID()
            return Case(
                name: name, theme: theme, size: wide, host: host, reason: .opensLimit(limitID: limitID),
                secondsLeft: nil, limitMinutes: nil, appearance: ShieldAppearance(accent: .amber, message: nil),
                opens: ShieldOpens(
                    limitID: limitID, availability: availability, opensLeft: left, count: 5, minutesEach: 20,
                    gapMinutes: 30, token: sampleToken, linkScheme: "bastion"
                ),
                gapSeconds: gapSeconds
            )
        }

        /// The shields of opens limits and of sites of their own, in both themes.
        private static let opensAndSiteCases: [Case] = PreviewTheme.allCases.flatMap { theme in
            [
                opensCase("shield-opens-ready", theme: theme, host: "x.com", availability: .available, left: 3),
                // The availability is replaced when the page is drawn (`gapSeconds`).
                opensCase(
                    "shield-opens-gap", theme: theme, host: "reddit.com", availability: .available, left: 2,
                    gapSeconds: sampleGap
                ),
                opensCase("shield-opens-used", theme: theme, host: "youtube.com", availability: .noneLeft, left: 0),
                opensCase(
                    "shield-opens-elsewhere", theme: theme, host: "example.org", availability: .blockedElsewhere,
                    left: 2
                ),
                Case(
                    name: "shield-session-site", theme: theme, size: wide, host: "reddit.com",
                    reason: .sessionSite(sessionID: UUID()), secondsLeft: sampleCountdown, limitMinutes: nil,
                    appearance: ShieldAppearance(accent: .amber, message: nil)
                ),
                Case(
                    name: "shield-schedule-site", theme: theme, size: wide, host: "x.com",
                    reason: .scheduleSite(scheduleID: UUID()), secondsLeft: sampleCountdown, limitMinutes: nil,
                    appearance: ShieldAppearance(accent: .amber, message: nil), scheduleName: "Work hours"
                ),
            ]
        }

        private static let cases: [Case] = [
            Case(
                name: "shield-session-message", theme: .dark, size: wide, host: "youtube.com",
                reason: .session(sessionID: UUID(), listID: UUID()), secondsLeft: sampleCountdown, limitMinutes: nil,
                appearance: ShieldAppearance(accent: .amber, message: notNow)
            ),
            Case(
                name: "shield-session-own-message", theme: .light, size: wide, host: "youtube.com",
                reason: .session(sessionID: UUID(), listID: UUID()), secondsLeft: sampleCountdown, limitMinutes: nil,
                appearance: ShieldAppearance(accent: .amber, message: ShieldMessage("Finish the chapter first."))
            ),
            Case(
                name: "shield-limit-used-up-message", theme: .dark, size: half, host: "reddit.com",
                reason: .dailyLimit(limitID: UUID()), secondsLeft: nil, limitMinutes: 20,
                appearance: ShieldAppearance(accent: .amber, message: stillHere)
            ),
            Case(
                name: "shield-limit-unmeasured-long-message", theme: .dark, size: half, host: "x.com",
                reason: .usageUnmeasured(limitID: UUID()), secondsLeft: nil, limitMinutes: nil,
                appearance: ShieldAppearance(accent: .amber, message: longMessage)
            ),
            Case(
                name: "shield-session-narrow-blue", theme: .light, size: CGSize(width: 600, height: 900),
                host: "youtube.com",
                reason: .session(sessionID: UUID(), listID: UUID()), secondsLeft: sampleCountdown, limitMinutes: nil,
                appearance: ShieldAppearance(accent: .blue, message: longMessage)
            ),
            Case(
                name: "shield-always-blocked-message", theme: .dark, size: wide, host: "example.org",
                reason: .alwaysOn, secondsLeft: nil, limitMinutes: nil,
                appearance: ShieldAppearance(accent: .amber, message: notNow)
            ),
            Case(
                name: "shield-always-blocked-message", theme: .light, size: wide, host: "example.org",
                reason: .alwaysOn, secondsLeft: nil, limitMinutes: nil,
                appearance: ShieldAppearance(accent: .amber, message: notNow)
            ),
            Case(
                name: "shield-session-no-message", theme: .dark, size: wide, host: "youtube.com",
                reason: .session(sessionID: UUID(), listID: UUID()), secondsLeft: sampleCountdown, limitMinutes: nil,
                appearance: ShieldAppearance(accent: .green, message: nil)
            ),
        ] + opensAndSiteCases

        /// How long a page gets to load and run its script before giving up.
        private static let loadTimeout: TimeInterval = 10

        /// Draws every case into `directory` and returns the files written.
        static func renderAll(to directory: URL) throws -> [URL] {
            guard let page = ShieldPage.fileURL else {
                throw Failure.pageMissing
            }
            return try cases.map { shieldCase in
                let file = directory.appending(path: "\(shieldCase.name)-\(shieldCase.theme.rawValue).png")
                try render(shieldCase, page: page).write(to: file, options: .atomic)
                return file
            }
        }

        private static func render(_ shieldCase: Case, page: URL) throws -> Data {
            let (address, gapEnd) = try address(of: shieldCase, page: page)
            let webView = WKWebView(frame: NSRect(origin: .zero, size: shieldCase.size))
            // `prefers-color-scheme` follows the view's appearance.
            webView.appearance = NSAppearance(named: shieldCase.theme.appearanceName)
            let window = OffscreenWindow(
                contentRect: NSRect(origin: .zero, size: shieldCase.size), styleMask: [.borderless], backing: .buffered,
                defer: false
            )
            // Gotcha: the default is to release on close, which over-releases under ARC.
            window.isReleasedWhenClosed = false
            window.contentView = webView
            defer { window.close() }

            webView.loadFileURL(address, allowingReadAccessTo: page.deletingLastPathComponent())
            guard spin(until: { !webView.isLoading && webView.estimatedProgress >= 1 }) else {
                throw Failure.notLoaded(shieldCase.name)
            }
            // The page fills itself in from its script once loaded; give it a moment.
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.3))

            var picture: NSImage?
            var isDone = false
            let configuration = WKSnapshotConfiguration()
            configuration.rect = NSRect(origin: .zero, size: shieldCase.size)
            configuration.snapshotWidth = NSNumber(value: Double(shieldCase.size.width))
            webView.takeSnapshot(with: configuration) { image, error in
                if let error {
                    FileHandle.standardError.write(Data("Shield snapshot failed: \(error.localizedDescription)\n".utf8))
                }
                picture = image
                isDone = true
            }
            guard spin(until: { isDone }), let png = picture.flatMap(pngData) else {
                throw Failure.noPicture(shieldCase.name)
            }
            if let gapEnd {
                try checkButtonWakes(in: webView, after: gapEnd, name: shieldCase.name)
            }
            return png
        }

        /// The opens-gap self-check: the picture shows the button waiting; once the gap is
        /// over, the page must have given it its link and enabled it by itself.
        private static func checkButtonWakes(in webView: WKWebView, after gapEnd: Date, name: String) throws {
            RunLoop.current.run(until: gapEnd.addingTimeInterval(wakeAllowance))
            let script = """
                (() => {
                  const button = document.getElementById("open");
                  return [button.getAttribute("href") || "", button.getAttribute("aria-disabled") || ""].join("\\n");
                })()
                """
            var answer: String?
            var isDone = false
            webView.evaluateJavaScript(script) { result, error in
                if let error {
                    FileHandle.standardError.write(Data("Shield check failed: \(error.localizedDescription)\n".utf8))
                }
                answer = result as? String
                isDone = true
            }
            guard spin(until: { isDone }), let answer else {
                throw Failure.buttonNotEnabled(name)
            }
            let parts = answer.split(separator: "\n", omittingEmptySubsequences: false)
            guard let href = parts.first, href.hasPrefix("bastion://open?"), parts.dropFirst().allSatisfy(\.isEmpty)
            else {
                throw Failure.buttonNotEnabled(name)
            }
        }

        /// The address the watcher would send a tab to, built by the same `ShieldQuery` and
        /// `ShieldPage.url(page:items:)`, and for the opens-gap sample the end of its gap as
        /// the address names it (whole seconds, rounded up).
        private static func address(of shieldCase: Case, page: URL) throws -> (URL, gapEnd: Date?) {
            guard let host = Domain(host: shieldCase.host) else {
                throw Failure.badAddress(shieldCase.name)
            }
            let now = Date.now
            var opens = shieldCase.opens
            var gapEnd: Date?
            if let given = opens {
                // Without the token the sample would have no button to draw.
                guard given.token != nil else {
                    throw Failure.badAddress(shieldCase.name)
                }
                if let gapSeconds = shieldCase.gapSeconds {
                    let until = now.addingTimeInterval(gapSeconds)
                    // Rounded up, as `ShieldQuery` writes `next`.
                    gapEnd = Date(timeIntervalSince1970: until.timeIntervalSince1970.rounded(.up))
                    opens = ShieldOpens(
                        limitID: given.limitID, availability: .waitingForGap(until: until),
                        opensLeft: given.opensLeft, count: given.count, minutesEach: given.minutesEach,
                        gapMinutes: given.gapMinutes, token: given.token, linkScheme: given.linkScheme
                    )
                }
            }
            let items = ShieldQuery.items(
                host: host,
                reason: shieldCase.reason,
                countdownEnd: shieldCase.secondsLeft.map { now.addingTimeInterval($0) },
                clock: ShieldPage.clock,
                scheduleName: shieldCase.scheduleName,
                limitMinutes: shieldCase.limitMinutes,
                opens: opens,
                returnURL: "https://\(shieldCase.host)/",
                appearance: shieldCase.appearance,
                now: now
            )
            guard let url = ShieldPage.url(page: page, items: items) else {
                throw Failure.badAddress(shieldCase.name)
            }
            return (url, gapEnd)
        }

        /// Runs the main run loop, which delivers WebKit's callbacks, until `condition` holds
        /// or the time is up. Returns whether it held.
        private static func spin(until condition: () -> Bool) -> Bool {
            let deadline = Date(timeIntervalSinceNow: loadTimeout)
            while !condition() {
                guard Date.now < deadline else {
                    return false
                }
                RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
            }
            return true
        }

        private static func pngData(of image: NSImage) -> Data? {
            guard let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff) else {
                return nil
            }
            return bitmap.representation(using: .png, properties: [:])
        }
    }
#endif
