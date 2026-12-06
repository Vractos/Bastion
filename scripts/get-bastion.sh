#!/bin/bash
# Installs the latest release of Bastion. This is the one-line install:
#
#   curl -fsSL https://raw.githubusercontent.com/Vractos/Bastion/main/scripts/get-bastion.sh | bash
#
# It finds the newest release on GitHub, downloads its archive and checksum into a temporary
# folder, checks the checksum, unpacks the archive, and runs the release's own install.sh
# with sudo, which asks for your password. Run it again to upgrade or repair an install; the
# state (lists, schedules, waiting changes) is kept. It sends nothing about you or your Mac.
#
# Gotcha: files that curl downloads carry no quarantine flag, so Gatekeeper does not stop
# the app on first launch. install.sh still checks every signature before it installs.
#
# For tests:
#   BASTION_ZIP=<Bastion-x.y.z.zip>       install that local archive; nothing is downloaded
#   BASTION_SHA256=<its .sha256 file>     check BASTION_ZIP against it (skipped without it)
#   BASTION_INSTALL_PREFIX=<folder>       rehearse: install.sh installs under the folder,
#                                         without sudo, root or launchd
#
# Gotcha: everything runs inside main, called on the last line. A download cut short then
# defines nothing and runs nothing, instead of running the first half of the script. It is
# written for the bash 3.2 that macOS ships, which runs `| bash`.
set -euo pipefail

# Must match UpdateSource.swift (owner, repository) and scripts/make-release.sh.
readonly github_owner="Vractos"
readonly github_repository="Bastion"
# Must match UpdateSource.swift (userAgent): generic, it names no person and no Mac.
readonly user_agent="Bastion-Updater"
# Must match UpdateSource.swift (maximumArchiveBytes).
readonly maximum_archive_bytes=$((100 * 1024 * 1024))
readonly minimum_macos_major=27

work_folder=""
release_version=""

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

fail() {
    fail_step
    echo >&2
    echo "Bastion was not installed: $*" >&2
    exit 1
}

cleanup() {
    [[ -z "$work_folder" ]] || rm -rf "$work_folder"
    fail_step
}

check_mac() {
    [[ "$(uname -s)" == "Darwin" ]] || fail "Bastion runs only on a Mac."
    local version major
    version="$(sw_vers -productVersion)" || fail "could not read the macOS version."
    major="${version%%.*}"
    [[ "$major" =~ ^[0-9]+$ ]] && ((major >= minimum_macos_major)) \
        || fail "Bastion needs macOS $minimum_macos_major or later, and this Mac has macOS $version."
    # Gotcha: under Rosetta `uname -m` says x86_64 on Apple silicon, so ask the hardware.
    [[ "$(sysctl -in hw.optional.arm64)" == "1" ]] || fail "Bastion needs a Mac with Apple silicon (M1 or later)."
    [[ $EUID -ne 0 ]] || fail "run this without sudo. It asks for your password when it needs it."
}

# True for a version with exactly three numeric parts, the only form a release tag may have.
# Must match UpdateSource.swift (version(ofTag:)).
is_release_version() {
    [[ "$1" =~ ^(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})$ ]]
}

# Downloads a URL to a file, over HTTPS only. Extra arguments go to curl. What curl says is
# kept for the end of the step, off the line the spinner draws.
download() {
    local url="$1" file="$2"
    shift 2
    curl --fail --silent --show-error --location --proto '=https' --tlsv1.2 --retry 2 \
        --connect-timeout 30 --user-agent "$user_agent" --output "$file" "$@" "$url" 2>"$work_folder/curl.log" \
        || curl_failed
}

curl_failed() {
    note "$(cat "$work_folder/curl.log")"
    return 1
}

# Sets release_version to the newest release's version, from GitHub's description of it.
#
# Gotcha: it does not print it, as inside "$(...)" `fail` could not close the open step.
find_latest_version() {
    local answer="$work_folder/latest.json" status tag
    status="$(curl --silent --show-error --location --proto '=https' --tlsv1.2 --retry 2 \
        --connect-timeout 30 --max-filesize 1048576 --user-agent "$user_agent" \
        --header "Accept: application/vnd.github+json" --output "$answer" --write-out '%{http_code}' \
        "https://api.github.com/repos/$github_owner/$github_repository/releases/latest" 2>"$work_folder/curl.log")" \
        || curl_failed || fail "could not reach GitHub. Check your internet connection and try again."
    case "$status" in
    200) ;;
    404) fail "there is no release of Bastion yet." ;;
    403 | 429) fail "GitHub is limiting requests from this network right now. Try again in an hour." ;;
    *) fail "GitHub answered with an error ($status). Try again later." ;;
    esac
    # plutil reads JSON too, and every Mac has it.
    tag="$(plutil -extract tag_name raw -o - "$answer" 2>/dev/null)" || fail "GitHub's answer could not be read."
    [[ "$tag" == v* ]] && is_release_version "${tag#v}" || fail "the latest release has an unexpected tag ($tag)."
    release_version="${tag#v}"
}

# True when the latest release's description lists an asset with this exact name.
release_has_asset() {
    local name="$1" answer="$work_folder/latest.json" count index
    count="$(plutil -extract assets raw -o - "$answer" 2>/dev/null)" || return 1
    [[ "$count" =~ ^[0-9]+$ ]] || return 1
    for ((index = 0; index < count; index++)); do
        [[ "$(plutil -extract "assets.$index.name" raw -o - "$answer" 2>/dev/null)" == "$name" ]] && return 0
    done
    return 1
}

# Checks the archive against the first field of a `shasum -a 256` line naming it.
check_checksum() {
    local archive="$1" checksum_file="$2" expected name actual
    read -r expected name <"$checksum_file" || fail "the checksum file is empty."
    [[ "${name#\*}" == "$(basename "$archive")" ]] || fail "the checksum file is for another archive ($name)."
    actual="$(shasum -a 256 "$archive" | awk '{ print $1 }')"
    [[ -n "$expected" && "$actual" == "$expected" ]] \
        || fail "the download is damaged (its checksum does not match). Run the command again."
}

# Puts the archive of `version` and, when there is one, its checksum file in the work folder.
fetch_release() {
    local version="$1" archive="$2" checksum="$3"
    # Must match UpdateSource.swift (archiveName, checksumName, downloadPrefix).
    local base="https://github.com/$github_owner/$github_repository/releases/download/v$version"
    release_has_asset "$(basename "$archive")" && release_has_asset "$(basename "$checksum")" \
        || fail "release $version is incomplete on GitHub. Try again later."
    begin_step "Downloading Bastion $version"
    start_spinner
    download "$base/$(basename "$archive")" "$archive" --max-filesize "$maximum_archive_bytes" \
        || fail "the download did not finish. Check your internet connection and try again."
    download "$base/$(basename "$checksum")" "$checksum" --max-filesize 4096 \
        || fail "the checksum could not be downloaded. Try again."
    end_step "Downloaded Bastion $version"
}

main() {
    trap cleanup EXIT
    set_up_terminal
    show_header "A website blocker for macOS"
    check_mac

    # Gotcha: mktemp -d makes the folder readable by this user only.
    work_folder="$(mktemp -d "${TMPDIR:-/tmp}/get-bastion.XXXXXX")" || fail "could not make a temporary folder."

    local version archive checksum
    if [[ -n "${BASTION_ZIP:-}" ]]; then
        [[ -f "$BASTION_ZIP" ]] || fail "BASTION_ZIP names no file ($BASTION_ZIP)."
        local name
        name="$(basename "$BASTION_ZIP")"
        version="${name#Bastion-}"
        version="${version%.zip}"
        [[ "$name" == "Bastion-$version.zip" ]] && is_release_version "$version" \
            || fail "BASTION_ZIP must be named Bastion-<x.y.z>.zip."
        archive="$work_folder/$name"
        cp "$BASTION_ZIP" "$archive"
        checksum="${BASTION_SHA256:-}"
        say "Using the local archive of Bastion $version."
    else
        begin_step "Looking for the latest release"
        start_spinner
        find_latest_version
        version="$release_version"
        end_step "The latest release is $version"
        archive="$work_folder/Bastion-$version.zip"
        checksum="$archive.sha256"
        fetch_release "$version" "$archive" "$checksum"
    fi

    if [[ -n "$checksum" ]]; then
        begin_step "Checking the download"
        check_checksum "$archive" "$checksum"
        end_step "The download is intact"
    else
        say "No checksum given; skipping the check."
    fi

    # Must match UpdateSource.swift (releaseFolderName) and scripts/make-release.sh.
    local folder="$work_folder/unpacked/Bastion-$version"
    begin_step "Unpacking"
    quietly ditto -x -k "$archive" "$work_folder/unpacked" || fail "the archive could not be unpacked."
    [[ -x "$folder/install.sh" ]] || fail "the archive is not a Bastion release."
    end_step "Unpacked"

    if [[ -n "${BASTION_INSTALL_PREFIX:-}" ]]; then
        say "Rehearsing the install under $BASTION_INSTALL_PREFIX (no sudo)."
        BASTION_INSTALL_PREFIX="$BASTION_INSTALL_PREFIX" "$folder/install.sh" install --from "$folder" \
            || fail "the rehearsal failed; see the message above."
        say "Done."
        return
    fi

    # Gotcha: under `curl | bash` the script itself is standard input, so sudo and install.sh
    # read the keyboard from /dev/tty instead. sudo also drops BASTION_INSTALL_PREFIX.
    # Gotcha: `-r /dev/tty` is always true (the device is rw for everyone); only opening it
    # tells whether there is a terminal.
    { : </dev/tty; } 2>/dev/null || fail "this needs a Terminal window, to ask for your password."
    say
    say "Bastion's blocker runs in the background with administrator rights, so"
    say "macOS asks for your password now: the one you log in with. Nothing"
    say "appears while you type it."
    say
    sudo "$folder/install.sh" install --from "$folder" </dev/tty \
        || fail "the installer stopped; see its message above. Installing needs an administrator" \
            "account. Running this command again is safe."
    say
    say "${bold}Bastion $version is installed.${reset}"
    say "Look for it in the menu bar, or open it from Applications."
    say "Later versions install from Bastion's Settings, with the Update button."
}

main "$@"
