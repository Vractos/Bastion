import Foundation

/// When the app asks macOS for permission to show banners. It asks in context, right after
/// the person did something a banner will later follow up on, and never at launch: a
/// question that comes out of nowhere at login gets "Don't Allow".
///
/// The moments: a session was started (its end is announced), or a change was queued to
/// wait out the cooldown (its taking effect is announced). The third moment, turning a
/// notification switch on in Settings, is a click on the switch itself and needs no rule.
/// macOS asks only once; after that the answer lives in System Settings.
public enum NotificationPermissionMoment {
    /// The kind of banner that `request`, answered with `snapshot`, has just set up, or
    /// `nil` when the request calls for no question.
    ///
    /// A start that left no session running, or a submit that was applied at once (it
    /// blocks more) or only withdrew a queued change, sets nothing up. The daemon queues a
    /// change exactly as it was sent, so finding it in the answer means it was queued.
    /// With a loosening cooldown of zero the daemon queues it too, due at once, but the
    /// answer is a snapshot taken after due changes were applied, so it is not in there.
    public static func kind(after request: DaemonRequest, answeredWith snapshot: StatusSnapshot) -> NotificationKind? {
        switch request {
        case .startSession, .startSessionWithSites:
            snapshot.session == nil ? nil : .sessionEnded
        case .submit(let change):
            snapshot.pendingChanges.contains { $0.change == change } ? .changeTookEffect : nil
        case .startOpen(let limitID):
            // The banner before the open ends is a limit banner (`limitAlmostUsed`).
            snapshot.limits.first { $0.id == limitID }?.opens?.isOpenRunning == true ? .limitAlmostUsed : nil
        case .status, .cancelPendingChange, .requestSessionEnd, .cancelSessionEndRequest, .reportUsage,
             .installUpdate, .useEmergencyPass:
            nil
        }
    }
}
