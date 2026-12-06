#!/usr/bin/env bash
# Downloads the list behind the "Adult content" preset and writes it, one host name per
# line, to Bastion/Resources/adult-content.txt. The app bundles that file for its tab
# watcher; scripts/install.sh and scripts/dev-daemon.sh hand a copy to the daemon.
#
# Source: StevenBlack/hosts, alternates/porn-only. The project is MIT, but it merges six
# sources: four under MIT and two under CC BY 4.0. THIRD_PARTY_NOTICES.md names each one
# and ships in the app. The list is not committed; run this script before you build.
#
# Usage:
#   scripts/update-adult-preset.sh
set -euo pipefail

# The upstream commit the download is pinned to, so each build knows its set of sources.
# To bump it, take the SHA that
#   curl -H "Accept: application/vnd.github.sha" https://api.github.com/repos/StevenBlack/hosts/commits/master
# prints, put it here, and re-check the sources and licences in the upstream readme
# (alternates/porn-only/readme.md) against THIRD_PARTY_NOTICES.md and its copy in
# Bastion/Resources, which name this SHA too.
readonly upstream_commit="ce25ce24d6dca08fa484612091a822bc93587086"
readonly source_url="https://raw.githubusercontent.com/StevenBlack/hosts/$upstream_commit/alternates/porn-only/hosts"
# A download with fewer names than this is taken for a broken one and thrown away.
readonly fewest_names=50000

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly repo_root
readonly preset_file="$repo_root/Bastion/Resources/adult-content.txt"

downloaded=""
staged=""
trap 'rm -f "$downloaded" "$staged"' EXIT

die() {
    echo "update-adult-preset.sh: error: $*" >&2
    exit 1
}

(($# == 0)) || die "this script takes no arguments"
mkdir -p "$(dirname "$preset_file")"
downloaded="$(mktemp)"
staged="$(mktemp "$preset_file.XXXXXX")"

curl --fail --silent --show-error --location --max-time 120 --output "$downloaded" "$source_url" \
    || die "could not download $source_url"

{
    echo "# Bastion: sites of the \"Adult content\" preset, one host name per line."
    echo "# Source: $source_url (StevenBlack/hosts; MIT and CC BY 4.0 sources, see THIRD_PARTY_NOTICES.md)."
    echo "# Reformatted by Bastion: lower-cased, sorted, deduplicated."
    echo "# Written by scripts/update-adult-preset.sh on $(date -u +%Y-%m-%d). Do not edit by hand."
    # Hosts lines look like "0.0.0.0 name"; the list's own "0.0.0.0 0.0.0.0" line is not a site.
    awk '$1 == "0.0.0.0" && $2 != "0.0.0.0" && NF >= 2 { print tolower($2) }' "$downloaded" | LC_ALL=C sort -u
} >"$staged"

names="$(grep -vc '^#' "$staged" || true)"
((names >= fewest_names)) || die "only $names names in the download; keeping the old file"

chmod 0644 "$staged"
mv "$staged" "$preset_file"
staged=""
echo "Wrote $names names to $preset_file"
