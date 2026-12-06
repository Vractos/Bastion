import OSLog

/// Runs one DNS cache flush at a time, with at most one more waiting behind it.
///
/// Gotcha: every hosts-file rewrite asks for a flush, and with the block at once for
/// browsers Bastion cannot read that can be every Cmd-Tab. Each flush sends mDNSResponder a
/// HUP, and with the Adult content preset on it then reloads a 5.6 MB file (measured: 3.8 s
/// and 443 MB at the peak). One task per rewrite would let quick switching pile up flush
/// processes and reloads. A flush asked for while one runs may have been read before the
/// latest rewrite, so exactly one more runs after it, however many were asked for.
actor DNSFlushQueue {
    private let logger: Logger
    private var isFlushing = false
    private var isAnotherWanted = false

    init(logger: Logger) {
        self.logger = logger
    }

    func flush() async {
        guard !isFlushing else {
            isAnotherWanted = true
            return
        }
        isFlushing = true
        repeat {
            isAnotherWanted = false
            // Gotcha: the flush waits for its two processes without holding the actor (the
            // waits are suspensions, see `ToolRunner.run`), so requests that arrive meanwhile
            // get in, find `isFlushing` and only set `isAnotherWanted`.
            await DNSCache.flush(logger: logger)
        } while isAnotherWanted
        isFlushing = false
    }
}
