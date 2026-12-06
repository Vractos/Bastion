/// How long the app trusts the daemon's latest answer. One value for the two places that
/// decide it, the connection's "connected" (`DaemonConnection`) and the tab watcher's
/// "the daemon still answers" (`TabWatcher`), so the two never disagree.
enum ConnectionTiming {
    /// How old the daemon's latest answer may be while the app still says "connected". A
    /// request gives up after `DaemonClient.defaultTimeout`, so this only decides when that,
    /// too, has not happened.
    static let answerLifetime = Duration.seconds(5)
}
