#!/usr/bin/env bash
# Spike: adds or removes a clearly marked TEST section in /etc/hosts so we can check that
# browsers honour it, and how the resolver copes with a large list. It blocks only
# example.org (a reserved test domain) plus made-up `.invalid` names.
#
# Usage:
#   sudo scripts/spike-hosts.sh add [extra-names]   # e.g. `add` or `add 77000`
#   sudo scripts/spike-hosts.sh remove              # also deletes the backup
#   scripts/spike-hosts.sh status
#   BASTION_SPIKE_HOSTS_FILE=copy   try it on a copy: no sudo needed, DNS cache left alone
set -euo pipefail

readonly hosts_file="${BASTION_SPIKE_HOSTS_FILE:-/etc/hosts}"
readonly backup_file="$hosts_file.bastion-spike-backup"
# Only the real hosts file needs root and affects the resolver.
[[ "$hosts_file" == "/etc/hosts" ]] && readonly is_real_hosts_file=1 || readonly is_real_hosts_file=0
readonly begin_marker="# >>> bastion-spike (test entries, safe to delete)"
readonly end_marker="# <<< bastion-spike"

staged_file=""
trap '[[ -z "$staged_file" ]] || rm -f "$staged_file"' EXIT

die() {
    echo "spike-hosts.sh: error: $*" >&2
    exit 1
}

usage() {
    sed -n '2,10p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
    exit 2
}

require_root() {
    ((is_real_hosts_file == 0)) || [[ $EUID -eq 0 ]] || die "'$1' edits $hosts_file, run it with sudo"
}

# Prints the hosts file without our marked section.
# Gotcha: like HostsSection in BastionEngine, a section also ends at the first line that is not
# one of our entries, so a deleted end marker cannot make us swallow the user's own lines.
hosts_without_section() {
    awk -v begin="$begin_marker" -v end="$end_marker" '
        $0 == begin                       { inside = 1; next }
        inside && $0 == end               { inside = 0; next }
        inside && /^(0\.0\.0\.0|::) /     { next }
                                          { inside = 0; print }
    ' "$hosts_file"
}

section_line_count() {
    awk -v begin="$begin_marker" -v end="$end_marker" '
        $0 == begin { inside = 1; next }
        $0 == end   { inside = 0; next }
        inside      { count++ }
        END         { print count + 0 }
    ' "$hosts_file"
}

flush_dns_cache() {
    ((is_real_hosts_file == 1)) || return 0
    dscacheutil -flushcache || die "dscacheutil -flushcache failed"
    killall -HUP mDNSResponder || die "could not signal mDNSResponder"
}

# Prints both address-family lines for each name on stdin, as the real daemon writes them.
entries_for_names() {
    awk '{ print "0.0.0.0 " $1; print ":: " $1 }'
}

# Gotcha: write with `cat > file`, not `mv`, so /etc/hosts keeps its inode, owner and mode.
# Some tools watch the inode, and a replaced file can silently stop being picked up.
install_staged_file() {
    cat "$staged_file" >"$hosts_file" || die "could not write $hosts_file"
}

stage_new_file() {
    staged_file="$(mktemp -t bastion-spike-hosts)" || die "could not create a temp file"
}

add_section() {
    local extra_names="$1"
    [[ "$extra_names" =~ ^[0-9]+$ ]] || die "extra-names must be a whole number"
    require_root add

    [[ -e "$backup_file" ]] || cp -p "$hosts_file" "$backup_file" ||
        die "could not back up $hosts_file"

    stage_new_file
    {
        hosts_without_section
        echo "$begin_marker"
        printf '%s\n' example.org www.example.org | entries_for_names
        if ((extra_names > 0)); then
            seq 1 "$extra_names" | awk '{ print "bastion-spike-" $1 ".invalid" }' | entries_for_names
        fi
        echo "$end_marker"
    } >"$staged_file"

    install_staged_file
    flush_dns_cache
    echo "Added test section: example.org + $extra_names extra names. Backup: $backup_file"
}

remove_section() {
    require_root remove
    stage_new_file
    hosts_without_section >"$staged_file"
    install_staged_file
    flush_dns_cache
    rm -f "$backup_file" || die "could not delete $backup_file"
    echo "Removed the test section from $hosts_file and deleted the backup."
}

print_status() {
    local lines
    lines="$(section_line_count)"
    if ((lines > 0)); then
        echo "Test section present: $lines lines."
    else
        echo "Test section not present."
    fi
    [[ ! -e "$backup_file" ]] || echo "Backup still present: $backup_file"
}

(($# >= 1)) || usage
case "$1" in
add) add_section "${2:-0}" ;;
remove) remove_section ;;
status) print_status ;;
*) usage ;;
esac
