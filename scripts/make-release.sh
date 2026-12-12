#!/usr/bin/env bash
# Builds a Bastion release: both schemes in Release, signed, checked, and packed as the one
# archive that scripts/get-bastion.sh installs and the daemon's updater downloads.
#
# Usage:
#   scripts/make-release.sh [--skip-preset-fetch] [--publish]
#
#   --skip-preset-fetch   use the Adult content list already in Bastion/Resources instead of
#                         fetching it again with scripts/update-adult-preset.sh
#   --publish             also publish the release on GitHub as the maintainer (see below)
#
# What it writes, under build/release/:
#   DerivedData/                   the Release build
#   Bastion-<version>/             the release folder: Bastion.app, BastionDaemon,
#                                  Support/ (the two launchd job files), install.sh,
#                                  LICENSE, THIRD_PARTY_NOTICES.md
#   Bastion-<version>.zip          that folder, packed with ditto
#   Bastion-<version>.zip.sha256   its checksum, as `shasum -a 256` writes it
#
# The version is MARKETING_VERSION in the project (set at project level, so the app and the
# daemon carry the same one). BASTION_VERSION_OVERRIDE=<x.y.z> builds as that version
# instead, for rehearsing an update; such a build is never published.
#
# --publish needs the GitHub CLI (gh), logged in as the account that owns the repository,
# which must be named exactly as below. Those checks run before the build; after it, it
# refuses when the tag or the release already exists (or GitHub cannot say), then runs
# `gh release create` with generated notes. Run it only from a clean checkout of the commit
# you mean to release, after pushing it.
set -euo pipefail

# Must match UpdateSource.swift (owner, repository) and scripts/get-bastion.sh.
readonly github_owner="Vractos"
readonly github_repository="Bastion"
# Must match UpdateSource.swift (maximumArchiveBytes): a larger archive is never installed.
readonly maximum_archive_bytes=$((100 * 1024 * 1024))
# Must match DaemonService.swift (daemonIdentifier, appBundleIdentifier, teamIdentifier) and
# scripts/install.sh.
readonly daemon_label="com.vinicius.Bastion.daemon"
readonly app_label="com.vinicius.Bastion.app"
readonly app_identifier="com.vinicius.Bastion"
readonly team_identifier="7D5W9LY3UA"
# Must match DaemonEnvironment.swift (adultPresetFileName).
readonly preset_file_name="adult-content.txt"

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly repo_root
readonly release_root="$repo_root/build/release"
readonly derived_data="$release_root/DerivedData"
readonly products="$derived_data/Build/Products/Release"
readonly built_app="$products/Bastion.app"
readonly built_daemon="$products/BastionDaemon"
readonly preset_list="$repo_root/Bastion/Resources/$preset_file_name"
readonly version_override="${BASTION_VERSION_OVERRIDE:-}"

scratch=""
trap '[[ -z "$scratch" ]] || rm -rf "$scratch"' EXIT

die() {
    echo "make-release.sh: error: $*" >&2
    exit 1
}

usage() {
    # The comment block at the top of this file, up to its first line that is not a comment.
    awk 'NR == 1 { next } /^#/ { sub(/^# ?/, ""); print; next } { exit }' "${BASH_SOURCE[0]}"
    exit 2
}

# True for a version with exactly three numeric parts, the only form a release tag may have.
# Must match UpdateSource.swift (version(ofTag:)), which refuses "v0.1".
is_release_version() {
    [[ "$1" =~ ^(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})$ ]]
}

fetch_preset() {
    local skip="$1"
    if ((skip)); then
        echo "Using the Adult content list already in Bastion/Resources."
    else
        echo "Fetching the Adult content list..."
        "$repo_root/scripts/update-adult-preset.sh" || die "could not fetch the Adult content list"
    fi
    # Only whether it is there; its contents are never read or printed.
    [[ -s "$preset_list" ]] || die "no Adult content list at $preset_list; run without --skip-preset-fetch"
}

build_products() {
    local scheme
    local settings=()
    [[ -z "$version_override" ]] || settings=("MARKETING_VERSION=$version_override")
    for scheme in BastionDaemon Bastion; do
        echo "Building $scheme (Release)..."
        # Gotcha: "${settings[@]}" on an empty array fails under `set -u` in the bash 3.2 that
        # macOS ships, hence the "${settings[@]+...}" form.
        xcodebuild -project "$repo_root/Bastion.xcodeproj" -scheme "$scheme" -configuration Release \
            -derivedDataPath "$derived_data" ${settings[@]+"${settings[@]}"} build -quiet \
            || die "the $scheme scheme did not build"
    done
}

# The same checks as check_signature in scripts/install.sh, which refuses to install anything
# else: valid and strict, the expected identifier and team, and not debuggable.
# The requirement must match DaemonService.swift (requirement(identifier:)).
check_signature() {
    local path="$1" identifier="$2" details
    local requirement="identifier \"$identifier\" and anchor apple generic"
    requirement+=" and certificate leaf[subject.OU] = \"$team_identifier\""
    codesign --verify --strict --deep "-R=$requirement" "$path" 2>/dev/null \
        || die "$path is not validly signed as $identifier by team $team_identifier"
    details="$(codesign --display --verbose=2 "$path" 2>&1)"
    grep -q "^Identifier=$identifier\$" <<<"$details" || die "$path is not signed as $identifier"
    grep -q "^TeamIdentifier=$team_identifier\$" <<<"$details" || die "$path is not signed by team $team_identifier"
    if codesign --display --entitlements - "$path" 2>/dev/null | grep -q "get-task-allow"; then
        die "$path is a debuggable build"
    fi
}

# The app's version, from its Info.plist.
app_version() {
    plutil -extract CFBundleShortVersionString raw -o - "$1/Contents/Info.plist"
}

# The daemon's version, from the Info.plist embedded in its binary (__TEXT,__info_plist),
# which is what the updater reads too.
daemon_version() {
    local binary="$1" plist="$scratch/daemon-info.plist"
    xcrun segedit "$binary" -extract __TEXT __info_plist "$plist" >/dev/null 2>&1 || return 1
    plutil -extract CFBundleShortVersionString raw -o - "$plist"
}

# Prints the version both products carry, or stops when they differ or it is not x.y.z.
release_version() {
    local app daemon
    app="$(app_version "$built_app")" || die "could not read the app's version"
    daemon="$(daemon_version "$built_daemon")" || die "could not read the daemon's embedded version"
    [[ "$app" == "$daemon" ]] \
        || die "the app is version $app but the daemon is $daemon; set MARKETING_VERSION at project level only"
    is_release_version "$app" || die "version '$app' is not of the form x.y.z, which every release tag needs"
    if [[ -n "$version_override" && "$app" != "$version_override" ]]; then
        die "built version $app, not BASTION_VERSION_OVERRIDE=$version_override"
    fi
    echo "$app"
}

# Must match UpdateSource.swift (releaseFolderName, archiveName, checksumName, appFileName,
# daemonFileName), UpdateLayout.swift and scripts/install.sh (install --from).
stage_release() {
    local version="$1"
    local folder="$release_root/Bastion-$version"
    rm -rf "$folder"
    mkdir -p "$folder/Support"
    ditto "$built_app" "$folder/Bastion.app"
    ditto "$built_daemon" "$folder/BastionDaemon"
    cp "$repo_root/Support/$daemon_label.plist" "$repo_root/Support/$app_label.plist" "$folder/Support/"
    cp "$repo_root/scripts/install.sh" "$folder/install.sh"
    chmod 0755 "$folder/install.sh"
    cp "$repo_root/LICENSE" "$repo_root/THIRD_PARTY_NOTICES.md" "$folder/"
    # The updater copies the list from the app; a release without it is refused there.
    [[ -f "$folder/Bastion.app/Contents/Resources/$preset_file_name" ]] \
        || die "the built app carries no Adult content list"
}

pack_release() {
    local version="$1"
    local name="Bastion-$version"
    rm -f "$release_root/$name.zip" "$release_root/$name.zip.sha256"
    # Gotcha: without --norsrc, ditto stores each file's extended attributes (here the build's
    # com.apple.provenance) as "._" entries, which other unzip tools show as stray files. A
    # signature lives in the files themselves, so nothing of value is dropped.
    (cd "$release_root" && ditto -c -k --norsrc --noextattr --noacl --keepParent "$name" "$name.zip") \
        || die "could not pack $name.zip"
    # The checksum file names the archive without a folder, so `shasum -c` works next to it.
    (cd "$release_root" && shasum -a 256 "$name.zip" >"$name.zip.sha256") || die "could not write the checksum"
    local size
    size="$(stat -f %z "$release_root/$name.zip")"
    ((size <= maximum_archive_bytes)) \
        || die "$name.zip is $size bytes, over the updater's limit of $maximum_archive_bytes"
}

# Unpacks the archive again and checks the copy, so a release that ditto damaged (a lost
# signature, a missing file) is caught here and not on a user's Mac.
check_archive() {
    local version="$1"
    local unpacked="$scratch/unpacked"
    local folder="$unpacked/Bastion-$version"
    ditto -x -k "$release_root/Bastion-$version.zip" "$unpacked" || die "the archive does not unpack"
    check_signature "$folder/Bastion.app" "$app_identifier"
    check_signature "$folder/BastionDaemon" "$daemon_label"
    [[ "$(app_version "$folder/Bastion.app")" == "$version" ]] || die "the packed app is not version $version"
    [[ "$(daemon_version "$folder/BastionDaemon")" == "$version" ]] || die "the packed daemon is not version $version"
    [[ -x "$folder/install.sh" && -f "$folder/Support/$daemon_label.plist" && -f "$folder/Support/$app_label.plist" ]] \
        || die "the packed release folder is incomplete"
}

print_summary() {
    local version="$1"
    local zip="$release_root/Bastion-$version.zip"
    echo
    echo "Release $version"
    echo "  archive   $zip ($(stat -f %z "$zip") bytes)"
    echo "  checksum  $zip.sha256"
    echo "  sha256    $(awk '{ print $1 }' "$zip.sha256")"
    echo "  tag       v$version (repository $github_owner/$github_repository)"
}

# Whether GitHub has something at the API path $1: true when it answers, false only when it
# answers 404, and it stops on any other error (no network, a rate limit, a token scope).
#
# Gotcha: treating every error as "not there" would let `gh release create` attach to a tag
# that exists but could not be read.
github_has() {
    local path="$1" problem
    if problem="$(gh api "$path" 2>&1 >/dev/null)"; then
        return 0
    fi
    grep -q "HTTP 404" <<<"$problem" && return 1
    die "could not ask GitHub about $path: $problem"
}

# The checks of --publish that need no build, run first so a wrong account or a dirty
# checkout stops in seconds, not after the build.
check_can_publish() {
    local repository="$github_owner/$github_repository"
    [[ -z "$version_override" ]] || die "a build with BASTION_VERSION_OVERRIDE is for rehearsals and is never published"
    command -v gh >/dev/null 2>&1 || die "--publish needs the GitHub CLI (gh)"
    local login
    login="$(gh api user --jq .login)" || die "gh is not logged in; run 'gh auth login'"
    [[ "$login" == "$github_owner" ]] \
        || die "gh is logged in as '$login'; releases are published only as $github_owner ('gh auth switch')"
    # Gotcha: the app and the daemon compare download addresses with this exact spelling, and
    # GitHub writes them with the repository's own, so "bastion" would fail every update.
    local name
    name="$(gh repo view "$repository" --json nameWithOwner --jq .nameWithOwner)" \
        || die "could not read the repository $repository; create it (public) first"
    [[ "$name" == "$repository" ]] || die "the repository is named '$name', not exactly '$repository'"
    if command -v git >/dev/null 2>&1 && git -C "$repo_root" rev-parse --git-dir >/dev/null 2>&1; then
        [[ -z "$(git -C "$repo_root" status --porcelain)" ]] \
            || die "the checkout has uncommitted changes; release from a clean commit"
    fi
}

# Publishes the release as the maintainer, after check_can_publish. Every check comes before
# anything is sent.
publish() {
    local version="$1"
    # Must match .github/workflows/ci.yml (tags: "v*"), which runs CI for each release tag.
    local tag="v$version"
    local repository="$github_owner/$github_repository"
    local zip="$release_root/Bastion-$version.zip"
    local login
    login="$(gh api user --jq .login)" || die "gh is not logged in; run 'gh auth login'"
    [[ "$login" == "$github_owner" ]] || die "gh is now logged in as '$login', not $github_owner"
    # Gotcha: `gh release create` would quietly create a missing tag, or attach to an existing
    # one. Both checks come first, so a version is never published twice.
    if github_has "repos/$repository/releases/tags/$tag"; then
        die "release $tag already exists in $repository"
    fi
    if github_has "repos/$repository/git/ref/tags/$tag"; then
        die "tag $tag already exists in $repository"
    fi
    local target=()
    if git -C "$repo_root" rev-parse --git-dir >/dev/null 2>&1; then
        # The tag points at the commit that was built, which must already be pushed.
        target=(--target "$(git -C "$repo_root" rev-parse HEAD)")
    fi
    echo "Publishing $tag to $repository as $login..."
    gh release create "$tag" "$zip" "$zip.sha256" --repo "$repository" --title "Bastion $version" \
        --generate-notes ${target[@]+"${target[@]}"} || die "gh release create failed"
    echo "Published: https://github.com/$repository/releases/tag/$tag"
}

main() {
    local skip_preset_fetch=0 should_publish=0 argument
    for argument in "$@"; do
        case "$argument" in
        --skip-preset-fetch) skip_preset_fetch=1 ;;
        --publish) should_publish=1 ;;
        *) usage ;;
        esac
    done
    [[ $EUID -ne 0 ]] || die "run this as yourself, not with sudo"
    if [[ -n "$version_override" ]]; then
        is_release_version "$version_override" || die "BASTION_VERSION_OVERRIDE must be of the form x.y.z"
    fi

    if ((should_publish)); then
        check_can_publish
    fi

    mkdir -p "$release_root"
    scratch="$(mktemp -d "$release_root/.scratch.XXXXXX")"
    fetch_preset "$skip_preset_fetch"
    build_products
    echo "Checking the signatures..."
    check_signature "$built_daemon" "$daemon_label"
    check_signature "$built_app" "$app_identifier"
    local version
    version="$(release_version)"
    echo "Packing release $version..."
    stage_release "$version"
    pack_release "$version"
    check_archive "$version"
    print_summary "$version"
    if ((should_publish)); then
        publish "$version"
    fi
}

main "$@"
