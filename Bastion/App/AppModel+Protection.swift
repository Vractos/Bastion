import BastionCore

/// Whether Bastion is doing its whole job. The sidebar footer, the menu bar panel and the
/// System column of Settings all ask here, so they cannot disagree.
extension AppModel {
    /// Why the background service is not doing its whole job, in words, or `nil` when it is.
    var serviceProblem: String? {
        switch connection {
        case .connecting:
            return "Connecting…"
        case .unreachable(let detail):
            return detail
        case .daemonUnavailable(let reason):
            return "\(reason) What was blocked stays blocked."
        case .connected:
            break
        }
        var problems: [String] = []
        if !health.isStateSaved {
            problems.append("The latest changes are not saved yet.")
        }
        if !health.isHostsFileEnforced {
            problems.append("The hosts file could not be updated.")
        }
        return problems.isEmpty ? nil : problems.joined(separator: " ")
    }

    /// `true` only while the service answers, reports no problem, and every running browser
    /// can be watched.
    var isProtectionAllWell: Bool {
        serviceProblem == nil && tabWatcher.status.problems.isEmpty
    }
}
