import AppKit

/// What the guide panel beside System Settings shows for one switch: which pane to open, a
/// sentence about what to turn on, and the picture of that switch (the "replica") as System
/// Settings draws it, so the person knows which row to look for.
///
/// Built by the step that needs System Settings (a browser Bastion may not control, for
/// example) and handed to `SettingsGuidePanel.show`.
struct SettingsGuide {
    /// The first line under the replica, 15 pt: "Allow Bastion to control Dia".
    let title: String
    /// The line under the title, 12 pt: where the switch is, and why it is safe to turn on.
    let detail: String
    /// The caps label above the replica row, as System Settings names the list:
    /// "Automation › Bastion".
    let replicaHeader: String
    /// The name on the replica row: the app whose switch is turned on ("Dia").
    let replicaRowName: String
    /// The icon on the replica row, drawn at 16 pt. `nil` draws a plain rounded square.
    let replicaIcon: NSImage?
    /// The pane of System Settings the panel opens, an `x-apple.systempreferences:` URL.
    let settingsURL: URL

    /// The guide for a browser Bastion may not control: its switch under Privacy & Security ›
    /// Automation. The Browser access step shows it, and the preview renderer draws it.
    static func automation(browserName: String, icon: NSImage?, settingsURL: URL) -> SettingsGuide {
        SettingsGuide(
            title: "Allow Bastion to control \(browserName)",
            detail: "In Privacy & Security › Automation. Bastion only reads the address of the page in front.",
            replicaHeader: "Automation › Bastion",
            replicaRowName: browserName,
            replicaIcon: icon,
            settingsURL: settingsURL
        )
    }
}
