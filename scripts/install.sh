#!/usr/bin/env bash
# Installs Bastion for real: the root daemon that edits /etc/hosts, the app in
# /Applications, and the launchd job that keeps the app (the tab watcher) running. The
# development setup (scripts/dev-daemon.sh, the Debug app) is separate and keeps working
# next to it.
#
# Usage:
#   scripts/install.sh build            build the Release products (as yourself, no sudo)
#   sudo scripts/install.sh install     install, or upgrade in place (state is kept)
#   sudo scripts/install.sh install --from <release folder>
#                                       the same, from an unpacked release
#                                       (Bastion-<version>/, as scripts/get-bastion.sh does)
#   sudo scripts/install.sh uninstall   remove everything, including all blocks and state
#   scripts/install.sh status
#
# What goes where:
#   /Library/PrivilegedHelperTools/com.vinicius.Bastion.daemon   the daemon   root:wheel 0755
#   /Library/LaunchDaemons/com.vinicius.Bastion.daemon.plist     its job      root:wheel 0644
#   /Library/Application Support/Bastion/                        its state    root:wheel 0700
#   /Applications/Bastion.app                                    the app      root:wheel
#   /Library/LaunchAgents/com.vinicius.Bastion.app.plist         its job      root:wheel 0644
#
# BASTION_INSTALL_PREFIX=dir   rehearse on a scratch folder: every path above lands under
#                              dir, nothing is owned by root, launchd and the DNS cache are
#                              left alone, and uninstall does not ask. No sudo needed.
set -euo pipefail

# Must match DaemonService.swift (machServiceName, daemonIdentifier).
readonly label="com.vinicius.Bastion.daemon"
# Must match DaemonEnvironment.swift (installed appAgent label).
readonly app_label="com.vinicius.Bastion.app"
# Must match DaemonService.swift (appBundleIdentifier, teamIdentifier).
readonly app_identifier="com.vinicius.Bastion"
readonly team_identifier="7D5W9LY3UA"
readonly uninstall_phrase="uninstall Bastion"
# Must match HostsSection.swift.
readonly begin_marker="# >>> Bastion (managed block list, changes are overwritten)"
readonly end_marker="# <<< Bastion"

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly repo_root
readonly products="$repo_root/build/DerivedData/Build/Products/Release"
readonly built_daemon="$products/BastionDaemon"
readonly built_app="$products/Bastion.app"
readonly job_template="$repo_root/Support/$label.plist"
readonly app_job_template="$repo_root/Support/$app_label.plist"
readonly preset_list="$repo_root/Bastion/Resources/adult-content.txt"
# Must match DaemonEnvironment.swift (adultPresetFileName).
readonly preset_file_name="adult-content.txt"

readonly prefix="${BASTION_INSTALL_PREFIX:-}"
[[ -z "$prefix" ]] && readonly is_rehearsal=0 || readonly is_rehearsal=1
# Must match ProgramArguments in Support/com.vinicius.Bastion.daemon.plist.
readonly helper_directory="$prefix/Library/PrivilegedHelperTools"
readonly installed_daemon="$helper_directory/$label"
readonly installed_job="$prefix/Library/LaunchDaemons/$label.plist"
# Must match DaemonEnvironment.swift (installedStateDirectory).
readonly state_directory="$prefix/Library/Application Support/Bastion"
# Must match ProgramArguments in Support/com.vinicius.Bastion.app.plist.
readonly installed_app="$prefix/Applications/Bastion.app"
# Must match DaemonEnvironment.swift (installed appAgent jobFile).
readonly installed_app_job="$prefix/Library/LaunchAgents/$app_label.plist"
# Must match DaemonEnvironment.swift (installed hostsFile).
readonly hosts_file="$prefix/etc/hosts"

staged_file=""
release_copy=""
# >>> Terminal output. The same block is in scripts/install.sh and scripts/get-bastion.sh, and
# must match: each is downloaded and run on its own, so neither can load a shared file.
#
# In a Terminal window each step is one line that ticks off in place. Anywhere else (a pipe, a
# log, TERM=dumb) it is plain lines without control codes. NO_COLOR turns only the colours off.
#
# Gotcha: bash 3.2 can take the bytes of a character like the ellipsis as part of a variable's
# name, so a variable is never written right before one; printf's %s puts them together.
is_live=0
bold="" dim="" green="" red="" amber="" reset="" margin=""
step_title=""
step_start=0
step_notes=""
spinner_pid=""

set_up_terminal() {
    trap '' PIPE
    # Without this, Ctrl-\ would skip the EXIT trap, which shows the cursor again.
    trap 'exit 131' QUIT
    [[ -t 1 && "${TERM:-dumb}" != "dumb" ]] || return 0
    is_live=1
    margin="  "
    [[ -z "${NO_COLOR:-}" ]] || return 0
    bold=$'\033[1m' dim=$'\033[2m' green=$'\033[32m' red=$'\033[31m' reset=$'\033[0m'
    # The nearest of the 256 colours to the app's amber. Only the mark's door has it.
    amber=$'\033[38;5;179m'
}

# printf, for everything shown. A reader that goes away (`| head`) must not stop an install
# halfway, with the old daemon stopped and the new one not started. So SIGPIPE is ignored, and
# after the first line that cannot be written, the rest goes nowhere.
#
# Gotcha: after a failed write, bash 3.2 keeps the text in its buffer, and the next "$(...)"
# that runs a builtin takes it as that command's output. The echo flushes it; the redirection
# alone does not.
emit() {
    # shellcheck disable=SC2059 # The format is the caller's.
    printf "$@" 2>/dev/null || {
        exec >/dev/null
        echo
    }
}

say() {
    if [[ -z "$*" ]]; then
        emit '\n'
    else
        emit '%s%s\n' "$margin" "$*"
    fi
}

# The mark (an arch in an arch, with a solid door) beside the name and what is happening.
show_header() {
    if ((is_live)); then
        emit '\n  ╭───────╮\n'
        emit '  │ ╭───╮ │   %sBastion%s\n' "$bold" "$reset"
        emit '  │ │%s███%s│ │   %s%s%s\n\n' "$amber" "$reset" "$dim" "$1" "$reset"
    else
        emit 'Bastion: %s\n' "$1"
    fi
}

# Starts a step. Its line stays open until end_step or fail_step.
begin_step() {
    step_title="$1"
    step_start=$SECONDS
    if ((is_live)); then
        emit '  %s·%s %s… ' "$dim" "$reset" "$step_title"
    else
        emit '%s...\n' "$step_title"
    fi
}

# Turns the open step's mark and counts its seconds, for a step that takes long.
#
# Gotcha: the work stays in the foreground and only the drawing is in the background. A
# background job ignores Ctrl-C, and a step run as one could not set this script's variables
# or stop it. Whatever runs meanwhile must send its output elsewhere, or it lands on the line.
start_spinner() {
    ((is_live)) || return 0
    emit '\033[?25l'
    (
        trap - EXIT
        # ⠋ and on. Gotcha: written out, the last one swallows the parenthesis in some locales.
        frames=($'\xe2\xa0\x8b' $'\xe2\xa0\x99' $'\xe2\xa0\xb9' $'\xe2\xa0\xb8' $'\xe2\xa0\xbc'
            $'\xe2\xa0\xb4' $'\xe2\xa0\xa6' $'\xe2\xa0\xa7' $'\xe2\xa0\x87' $'\xe2\xa0\x8f')
        index=0
        # Ends by itself if the script is killed outright.
        while kill -0 $$ 2>/dev/null; do
            emit '\r  %s %s… %s%ds%s\033[K' "${frames[index]}" "$step_title" "$dim" "$((SECONDS - step_start))" "$reset"
            index=$(((index + 1) % 10))
            sleep 0.1
        done
    ) </dev/null 2>/dev/null &
    spinner_pid=$!
}

stop_spinner() {
    [[ -n "$spinner_pid" ]] || return 0
    kill "$spinner_pid" 2>/dev/null || true
    wait "$spinner_pid" 2>/dev/null || true
    spinner_pid=""
    emit '\033[?25h'
}

# Keeps a message until the open step ends, so it does not land on the step's line.
note() {
    step_notes+="$*"$'\n'
}

# Runs a command with what it says kept as a note, shown only if it fails.
quietly() {
    local said
    said="$("$@" 2>&1)" || {
        note "$said"
        return 1
    }
}

show_notes() {
    local line
    while IFS= read -r line; do
        [[ -z "$line" ]] || emit '%s%s%s%s%s\n' "$margin" "$margin" "$dim" "$line" "$reset"
    done <<<"$step_notes"
    step_notes=""
}

# Ticks the open step off, in the words for a finished one.
end_step() {
    stop_spinner
    local seconds=$((SECONDS - step_start)) took=""
    ((seconds < 2)) || took="${seconds}s"
    if ((is_live)); then
        emit '\r\033[K  %s✓%s %s  %s%s%s\n' "$green" "$reset" "$1" "$dim" "$took" "$reset"
    else
        emit '%s%s.\n' "$1" "${took:+ ($took)}"
    fi
    step_title=""
    show_notes
}

# Marks the open step as failed. Does nothing when no step is open.
fail_step() {
    stop_spinner
    [[ -n "$step_title" ]] || return 0
    if ((is_live)); then
        emit '\r\033[K  %s✗%s %s\n' "$red" "$reset" "$step_title"
    else
        emit 'Failed: %s\n' "$step_title"
    fi
    step_title=""
    show_notes
}
# <<< Terminal output.

cleanup() {
    [[ -z "$staged_file" ]] || rm -f "$staged_file"
    [[ -z "$release_copy" ]] || rm -rf "$release_copy"
    fail_step
}
trap cleanup EXIT

die() {
    fail_step
    echo "install.sh: error: $*" >&2
    exit 1
}

usage() {
    # The comment block at the top of this file, up to its first line that is not a comment.
    awk 'NR == 1 { next } /^#/ { sub(/^# ?/, ""); print; next } { exit }' "${BASH_SOURCE[0]}"
    exit 2
}

require_root() {
    ((is_rehearsal)) || [[ $EUID -eq 0 ]] || die "run this with sudo"
}

# Sets owner and mode, except in a rehearsal, where nothing can be given to root.
own_by_root() {
    local mode="$1" path="$2"
    chmod "$mode" "$path"
    ((is_rehearsal)) || chown root:wheel "$path"
}

is_loaded() {
    ((is_rehearsal)) && return 1
    launchctl print "system/$label" >/dev/null 2>&1
}

stop_daemon() {
    is_loaded || return 0
    quietly launchctl bootout "system/$label" || die "could not stop the daemon"
    # bootout returns before the process is gone; replacing its binary too early can fail.
    for _ in {1..10}; do
        is_loaded || return 0
        sleep 0.5
    done
    die "the daemon is still loaded after bootout"
}

# The user ID of whoever sits at the screen; empty at the login window, which root owns.
#
# Gotcha: callers run this inside "$(...)", where bash turns `set -e` off, so a failed `stat`
# would read as the login window. The explicit return passes the failure on, and the
# caller's assignment then stops the script, as `set -e` would outside "$(...)".
console_user_id() {
    local user_id
    user_id="$(stat -f %u /dev/console)" || return
    [[ "$user_id" -eq 0 ]] || echo "$user_id"
}

# The session of whoever sits at the screen, as launchd names it; empty at the login window.
console_domain() {
    local user_id
    user_id="$(console_user_id)"
    [[ -z "$user_id" ]] || echo "gui/$user_id"
}

# Gotcha: always after the daemon is stopped. A running daemon brings a silent app back
# within seconds, which is exactly what must not happen while its files are replaced.
stop_app() {
    ((is_rehearsal)) && return 0
    local domain
    domain="$(console_domain)"
    if [[ -n "$domain" ]] && launchctl print "$domain/$app_label" >/dev/null 2>&1; then
        quietly launchctl bootout "$domain/$app_label" || die "could not stop the app's launchd job"
    fi
    # An app started by hand, and only the installed one: the Debug build shares its name.
    pkill -f "^$installed_app/Contents/MacOS/Bastion" || true
}

# Tells Finder and the Dock that the app changed, so they show its current icon.
#
# Gotcha: `ditto` keeps the built bundle's dates, and the Release product folder is as old as
# the first build. So after an upgrade Launch Services sees an unchanged bundle and keeps
# the icon it cached, which can be an older one. Touching the bundle and registering it
# again as the person at the screen (whose Launch Services database Finder and the Dock
# read) refreshes it. Only the icon depends on this, so a failure is a warning.
refresh_app_icon() {
    local lsregister="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
    local user_id
    touch "$installed_app"
    user_id="$(console_user_id)"
    [[ -n "$user_id" ]] || return 0
    quietly sudo -u "#$user_id" "$lsregister" -f "$installed_app" \
        || note "The app's icon may stay the old one until the next login."
}

start_app() {
    local domain
    domain="$(console_domain)"
    if [[ -z "$domain" ]]; then
        note "Nobody is logged in at the screen; the app starts at the next login."
        return
    fi
    # Gotcha: `launchctl disable` survives a bootout and would make the bootstrap fail.
    quietly launchctl enable "$domain/$app_label"
    quietly launchctl bootstrap "$domain" "$installed_app_job" || die "launchctl could not load $installed_app_job"
}

# Refuses anything that is not our own signed build: the daemon accepts only an app with this
# team and identifier, and the app only such a daemon, so a wrong build would install fine
# and then never connect.
#
# The requirement must match DaemonService.swift (requirement(identifier:)), which the daemon
# and the updater check: an Apple-issued certificate of this team, not only the right names.
check_signature() {
    local path="$1" identifier="$2" details
    local requirement="identifier \"$identifier\" and anchor apple generic"
    requirement+=" and certificate leaf[subject.OU] = \"$team_identifier\""
    codesign --verify --strict --deep "-R=$requirement" "$path" 2>/dev/null \
        || die "$path is not validly signed as $identifier by team $team_identifier"
    details="$(codesign --display --verbose=2 "$path" 2>&1)"
    grep -q "^Identifier=$identifier\$" <<<"$details" || die "$path is not signed as $identifier"
    grep -q "^TeamIdentifier=$team_identifier\$" <<<"$details" || die "$path is not signed by team $team_identifier"
    # A debuggable build would let any process of this user attach to it.
    if codesign --display --entitlements - "$path" 2>/dev/null | grep -q "get-task-allow"; then
        die "$path is a debuggable build; install the Release build"
    fi
}

build() {
    [[ $EUID -ne 0 ]] || die "build as yourself, not with sudo"
    show_header "Building the Release version"
    mkdir -p "$repo_root/build"
    build_scheme BastionDaemon daemon
    build_scheme Bastion app
    say
    say "Built in ${SECONDS}s. Next: sudo $0 install"
}

# Builds one scheme, with what xcodebuild says in a log: all of it is shown if it fails, and
# only the compiler's warnings if it does not.
build_scheme() {
    local scheme="$1" name="$2"
    local log="$repo_root/build/install-$scheme.log"
    begin_step "Building the $name"
    start_spinner
    if ! xcodebuild -project "$repo_root/Bastion.xcodeproj" -scheme "$scheme" -configuration Release \
        -derivedDataPath "$repo_root/build/DerivedData" build -quiet >"$log" 2>&1; then
        fail_step
        cat "$log" >&2
        die "the $scheme scheme did not build; the lines above are also in $log"
    fi
    end_step "Built the $name"
    print_warnings "$log"
}

# Prints the compiler's warnings in a build log, once each and 20 at most.
#
# Gotcha: below each warning the compiler shows the source line, which may say "warning:" too,
# and xcodebuild's own remarks about destinations say "WARNING: ". Only a warning's first line
# starts with a path or a tool's name.
print_warnings() {
    grep -E '^(/[^|]*: |[a-z]+: )?warning: ' "$1" | awk '!seen[$0]++ && ++count <= 20' >&2 || true
}

# Copies an unpacked release into a new folder inside the state directory, which only root
# can open, and sets release_copy to that folder; the release is in its "release" folder.
# Everything is checked and installed from the copy, and the trap removes it.
#
# Gotcha: the release folder belongs to the user (scripts/get-bastion.sh unpacks it in a
# temporary folder). Checked there, any process of the user could swap the daemon between
# the signature check and the copy, and the swapped file would then run as root. Inside the
# root-only folder, what is checked is what gets installed. The daemon's own updater stages
# in the same folder for the same reason (UpdateLayout.swift); this copy has its own name.
copy_release() {
    local from="$1"
    [[ -d "$from" ]] || die "no release folder at $from"
    # Gotcha: never delete or recreate this folder (see install_all); creating it early is fine.
    mkdir -p "$state_directory"
    own_by_root 0700 "$state_directory"
    # Set before ditto, so the trap also removes a half-made copy.
    release_copy="$(mktemp -d "$state_directory/install-from-release.XXXXXX")" \
        || die "could not make a folder in $state_directory"
    ditto "$from" "$release_copy/release" || die "could not copy $from"
}

# Refuses a symbolic link among the items install_all reads from the copy.
#
# Gotcha: ditto copies a link as a link, and every check after it follows the link, so the
# file checked would still be the user's, free to swap before it is installed. Links inside
# the app bundle are covered by the strict, deep signature check.
refuse_links() {
    local from="$1" item
    shift
    for item in "$@"; do
        [[ ! -L "$item" ]] || die "$from contains a symbolic link ($item); not a Bastion release"
    done
}

install_all() {
    local from="$1"
    require_root
    # scripts/get-bastion.sh shows its own header and closing words for a release.
    [[ -n "$from" ]] || show_header "Installing"
    begin_step "Checking the signatures"
    local daemon app job app_job preset
    if [[ -z "$from" ]]; then
        [[ -x "$built_daemon" && -d "$built_app" ]] || die "no Release build in $products; run '$0 build' first"
        [[ -f "$preset_list" ]] || die "no preset list at $preset_list; run scripts/update-adult-preset.sh first"
        daemon="$built_daemon"
        app="$built_app"
        job="$job_template"
        app_job="$app_job_template"
        preset="$preset_list"
    else
        copy_release "$from"
        local release="$release_copy/release"
        # Must match UpdateSource.swift (appFileName, daemonFileName) and scripts/make-release.sh.
        daemon="$release/BastionDaemon"
        app="$release/Bastion.app"
        job="$release/Support/$label.plist"
        app_job="$release/Support/$app_label.plist"
        # A release carries the Adult content list only inside the app.
        # Must match UpdateLayout.swift (presetList(in:)).
        preset="$app/Contents/Resources/$preset_file_name"
        [[ -f "$daemon" && -d "$app" ]] || die "$from is not a Bastion release folder (no BastionDaemon or Bastion.app)"
        refuse_links "$from" "$release" "$daemon" "$app" "$release/Support" "$job" "$app_job"
        [[ -f "$preset" ]] || die "the release in $from carries no Adult content list"
    fi
    check_signature "$daemon" "$label"
    check_signature "$app" "$app_identifier"
    quietly plutil -lint -s "$job" || die "$job is not a valid property list"
    quietly plutil -lint -s "$app_job" || die "$app_job is not a valid property list"

    end_step "Checked the signatures"

    if ! ((is_rehearsal)); then
        begin_step "Stopping any earlier version"
        stop_daemon
        stop_app
        end_step "Stopped any earlier version"
    fi

    begin_step "Installing the daemon"
    mkdir -p "$helper_directory" "$(dirname "$installed_job")" "$(dirname "$installed_app")" \
        "$(dirname "$installed_app_job")"
    cp "$daemon" "$installed_daemon"
    own_by_root 0755 "$installed_daemon"

    # Gotcha: never delete or recreate this folder on an upgrade. The daemon would hold what
    # the hosts file blocks, but lists, sessions and pending changes would be gone.
    mkdir -p "$state_directory"
    own_by_root 0700 "$state_directory"
    # The Adult content preset's list of sites, read by the daemon when it starts.
    cp "$preset" "$state_directory/$preset_file_name"
    own_by_root 0600 "$state_directory/$preset_file_name"

    cp "$job" "$installed_job"
    own_by_root 0644 "$installed_job"
    end_step "Installed the daemon"

    begin_step "Installing the app"
    rm -rf "$installed_app"
    ditto "$app" "$installed_app"
    if ! ((is_rehearsal)); then
        chown -R root:wheel "$installed_app"
        refresh_app_icon
    fi
    # Modes are not part of a signature. chown clears setuid and setgid too, but a rehearsal
    # skips it. Must match UpdateFiles.swift (handTreeToRoot).
    chmod -R u-s,g-s,go-w "$installed_app"
    cp "$app_job" "$installed_app_job"
    own_by_root 0644 "$installed_app_job"
    end_step "Installed the app"

    if ((is_rehearsal)); then
        say "Rehearsal done under $prefix (launchd untouched)."
        return
    fi
    begin_step "Starting Bastion"
    quietly launchctl bootstrap system "$installed_job" || die "launchctl could not load $installed_job"
    start_app
    if wait_for_daemon; then
        end_step "Started Bastion"
    else
        note "The daemon has not started yet. If Bastion does not work, install again."
        end_step "Loaded Bastion"
    fi
    [[ -z "$from" ]] || return 0
    say
    say "${bold}Bastion $(installed_version)is installed.${reset}"
    say "Look for it in the menu bar, or open it from Applications."
    say
    print_state
}

# The installed app's version and a space, or nothing when it cannot be read.
installed_version() {
    local version
    version="$(plutil -extract CFBundleShortVersionString raw -o - "$installed_app/Contents/Info.plist" 2>/dev/null)" \
        || return 0
    echo "$version "
}

# Takes Bastion's section out of the hosts file. A section runs from the begin marker to the
# end marker; if the end marker is missing it ends at the first line that is not one of its
# entries, as in HostsSection.swift, so lines below it are not eaten.
remove_hosts_section() {
    [[ -f "$hosts_file" ]] || return 0
    grep -qF "$begin_marker" "$hosts_file" || return 0
    staged_file="$(mktemp "$hosts_file.bastion-uninstall.XXXXXX")"
    awk -v begin="$begin_marker" -v end="$end_marker" '
        $0 == begin { inside = 1; next }
        inside && $0 == end { inside = 0; next }
        inside && (index($0, "0.0.0.0 ") == 1 || index($0, ":: ") == 1) { next }
        { inside = 0; print }
    ' "$hosts_file" >"$staged_file"
    own_by_root 0644 "$staged_file"
    mv "$staged_file" "$hosts_file"
    staged_file=""
    if ! ((is_rehearsal)); then
        dscacheutil -flushcache
        killall -HUP mDNSResponder 2>/dev/null || true
    fi
}

confirm_uninstall() {
    ((is_rehearsal)) && return 0
    [[ -t 0 ]] || die "uninstall asks for confirmation and needs a terminal"
    say "This removes Bastion: every block, list, session, pending change and setting."
    local answer
    read -r -p "${margin}Type '$uninstall_phrase' to go on: " answer
    say
    [[ "$answer" == "$uninstall_phrase" ]] || die "not confirmed; nothing was removed"
}

uninstall_all() {
    require_root
    show_header "Uninstalling"
    confirm_uninstall
    # Order matters: with the daemon running, the section would be written back at once; and
    # blocks left behind without state would be held by the next install.
    begin_step "Stopping Bastion"
    stop_daemon
    stop_app
    end_step "Stopped Bastion"
    begin_step "Unblocking every site"
    remove_hosts_section
    end_step "Unblocked every site"
    begin_step "Removing the files"
    rm -f "$installed_job" "$installed_daemon" "$installed_app_job"
    rm -rf "$state_directory" "$installed_app"
    end_step "Removed the files"
    say
    say "Bastion is removed."
}

# Prints one of the daemon's own values from launchd ("state", "pid", "last exit code").
#
# Gotcha: launchctl indents those by one tab. Deeper lines are about its endpoints, which have
# a "state" too.
daemon_value() {
    launchctl print "system/$label" 2>/dev/null \
        | awk -v start="$(printf '\t%s = ' "$1")" 'index($0, start) == 1 { print substr($0, length(start) + 1) }'
}

# Waits for the daemon's process, which launchd starts a moment after it loads the job.
wait_for_daemon() {
    local state
    for _ in {1..10}; do
        state="$(daemon_value state)" || state=""
        [[ "$state" != "running" ]] || return 0
        sleep 0.5
    done
    return 1
}

print_row() {
    emit '%s%s%-8s%s %s\n' "$margin" "$dim" "$1" "$reset" "$2"
}

# What the daemon is doing, in two lines.
print_state() {
    if is_loaded; then
        local state pid exit_code
        state="$(daemon_value state)" || state="unknown"
        pid="$(daemon_value pid)" || pid=""
        exit_code="$(daemon_value "last exit code")" || exit_code=""
        # launchd says "(never exited)" until the daemon has stopped once.
        case "$exit_code" in
        "" | 0 | "(never exited)") exit_code="" ;;
        esac
        print_row "Daemon" "$state${pid:+ (pid $pid)}${exit_code:+, last exit code $exit_code}"
    else
        print_row "Daemon" "not loaded"
    fi
    if [[ -r "$hosts_file" ]]; then
        print_row "Blocked" "$(grep -c '^0\.0\.0\.0 ' "$hosts_file" || true) names in $hosts_file"
    fi
}

print_status() {
    show_header "Status"
    print_state
    say
    local path
    for path in "$installed_daemon" "$installed_job" "$state_directory" "$installed_app" "$installed_app_job"; do
        if [[ -e "$path" ]]; then
            emit '%s%s✓%s %s%s%s  %s\n' "$margin" "$green" "$reset" "$dim" "$(stat -f '%Su:%Sg %Sp' "$path")" "$reset" "$path"
        else
            emit '%s%s✗ missing%s  %s\n' "$margin" "$red" "$reset" "$path"
        fi
    done
}

set_up_terminal
if (($# == 3)) && [[ "$1" == "install" && "$2" == "--from" && -n "$3" ]]; then
    install_all "$3"
    exit 0
fi
(($# == 1)) || usage
case "$1" in
build) build ;;
install) install_all "" ;;
uninstall) uninstall_all ;;
status) print_status ;;
*) usage ;;
esac
