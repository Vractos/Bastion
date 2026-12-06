#!/usr/bin/env bash
# Runs the Debug build of the daemon as YOUR user, as a launch agent, so the Debug build of
# the app has something to talk to without installing anything as root.
#
# The development daemon never touches /etc/hosts. It works on copies under build/dev-daemon:
#   build/dev-daemon/hosts   stands in for /etc/hosts
#   build/dev-daemon/state   stands in for /Library/Application Support/Bastion
#   build/dev-daemon/adult-content.txt   the Adult content preset's list of sites
# So in this mode only the app's tab watcher blocks for real; the "hosts file" is a scratch file.
#
# Usage:
#   scripts/dev-daemon.sh start     build products must exist (xcodebuild -scheme BastionDaemon)
#   scripts/dev-daemon.sh stop      stops it and removes the launch agent
#   scripts/dev-daemon.sh reset     stop, then forget all development state
#   scripts/dev-daemon.sh status
#   scripts/dev-daemon.sh app-start run the Debug app under launchd too, so it is kept alive
#                                   and the development daemon restarts it when it goes silent
#   scripts/dev-daemon.sh app-stop  stop that and go back to starting the app by hand
set -euo pipefail

# Must match DaemonService.swift (developmentMachServiceName).
readonly label="com.vinicius.Bastion.daemon.dev"
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly repo_root
readonly daemon_binary="$repo_root/build/DerivedData/Build/Products/Debug/BastionDaemon"
readonly dev_root="$repo_root/build/dev-daemon"
readonly preset_list="$repo_root/Bastion/Resources/adult-content.txt"
readonly agent_plist="$HOME/Library/LaunchAgents/$label.plist"
readonly domain="gui/$(id -u)"
# Must match DaemonEnvironment.swift (development appAgent label).
readonly app_label="com.vinicius.Bastion.app.dev"
readonly app_binary="$repo_root/build/DerivedData/Build/Products/Debug/Bastion.app/Contents/MacOS/Bastion"
# The installed app's job, which the development one copies with its own label and binary.
readonly app_job_template="$repo_root/Support/com.vinicius.Bastion.app.plist"
# Gotcha: in the development folder, not in ~/Library/LaunchAgents. The daemon restarts the
# app only while this file exists (DaemonEnvironment.development), and nothing loads it at login.
# Must match DaemonEnvironment.swift (development appAgent jobFile).
readonly app_plist="$dev_root/$app_label.plist"
readonly default_hosts=$'127.0.0.1\tlocalhost\n255.255.255.255\tbroadcasthost\n::1             localhost\n'

die() {
    echo "dev-daemon.sh: error: $*" >&2
    exit 1
}

usage() {
    # The comment block at the top of this file, up to its first line that is not a comment.
    awk 'NR == 1 { next } /^#/ { sub(/^# ?/, ""); print; next } { exit }' "${BASH_SOURCE[0]}"
    exit 2
}

# Whether launchd has the job with this label in the user's domain.
job_loaded() {
    launchctl print "$domain/$1" >/dev/null 2>&1
}

# Stops the job with this label if it is loaded; dies saying it "could not stop <what>".
bootout_if_loaded() {
    local job_label="$1" what="$2"
    if job_loaded "$job_label"; then
        launchctl bootout "$domain/$job_label" || die "could not stop $what"
    fi
}

# BASTION_DEV_ROOT: must match DaemonEnvironment.swift (developmentRootVariable).
write_agent_plist() {
    mkdir -p "$(dirname "$agent_plist")"
    cat >"$agent_plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>$label</string>
    <key>ProgramArguments</key>
    <array>
        <string>$daemon_binary</string>
    </array>
    <key>MachServices</key>
    <dict>
        <key>$label</key>
        <true/>
    </dict>
    <key>EnvironmentVariables</key>
    <dict>
        <key>BASTION_DEV_ROOT</key>
        <string>$dev_root</string>
    </dict>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
</dict>
</plist>
EOF
}

start() {
    [[ $EUID -ne 0 ]] || die "run this as yourself, not with sudo"
    [[ -x "$daemon_binary" ]] || die "no Debug daemon at $daemon_binary; build the BastionDaemon scheme first"
    mkdir -p "$dev_root"
    [[ -e "$dev_root/hosts" ]] || printf '%s' "$default_hosts" >"$dev_root/hosts"
    # The Adult content preset's list; without it the daemon refuses to switch the preset on.
    # Must match DaemonEnvironment.swift (adultPresetFileName).
    if [[ -f "$preset_list" ]]; then
        cp "$preset_list" "$dev_root/adult-content.txt"
    else
        echo "dev-daemon.sh: no preset list at $preset_list (run scripts/update-adult-preset.sh)" >&2
    fi
    bootout_if_loaded "$label" "the running development daemon"
    write_agent_plist
    launchctl bootstrap "$domain" "$agent_plist" || die "launchctl could not load $agent_plist"
    echo "Development daemon started. Files: $dev_root"
}

stop() {
    app_stop >/dev/null
    bootout_if_loaded "$label" "the development daemon"
    rm -f "$agent_plist"
    echo "Development daemon stopped and its launch agent removed."
}

reset() {
    stop
    # Must match StateStore.swift (state.json, state.backup.json) and the state folder in
    # DaemonEnvironment.swift (development).
    rm -f "$dev_root/state/state.json" "$dev_root/state/state.backup.json"
    mkdir -p "$dev_root"
    printf '%s' "$default_hosts" >"$dev_root/hosts"
    echo "Development state forgotten."
}

app_start() {
    [[ -x "$app_binary" ]] || die "no Debug app at $app_binary; build the Bastion scheme first"
    mkdir -p "$dev_root"
    bootout_if_loaded "$app_label" "the app's development job"
    # One app at a time: a copy started by hand would share the menu bar with this one.
    pkill -f "^$app_binary" || true
    cp "$app_job_template" "$app_plist"
    plutil -replace Label -string "$app_label" "$app_plist"
    # Gotcha: `plutil -replace` on an array index inserts in front of that element instead of
    # replacing it, so the installed app's path is taken out and the Debug one put in.
    plutil -remove ProgramArguments.0 "$app_plist"
    plutil -insert ProgramArguments.0 -string "$app_binary" "$app_plist"
    launchctl enable "$domain/$app_label"
    launchctl bootstrap "$domain" "$app_plist" || die "launchctl could not load $app_plist"
    echo "The Debug app now runs under launchd as $app_label."
}

app_stop() {
    # The file goes first, so the daemon stops bringing the app back.
    rm -f "$app_plist"
    bootout_if_loaded "$app_label" "the app's development job"
    echo "The app's development job is removed."
}

print_status() {
    if job_loaded "$label"; then
        launchctl print "$domain/$label" | grep -E '^\s+(state|pid|last exit code) =' || true
    else
        echo "Development daemon is not loaded."
    fi
    [[ ! -e "$dev_root/hosts" ]] || echo "Blocked names in the scratch hosts file: $(grep -c '^0\.0\.0\.0 ' "$dev_root/hosts" || true)"
}

(($# == 1)) || usage
case "$1" in
start) start ;;
stop) stop ;;
reset) reset ;;
status) print_status ;;
app-start) app_start ;;
app-stop) app_stop ;;
*) usage ;;
esac
