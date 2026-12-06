#!/usr/bin/env bash
# Checks the hard rules in AGENTS.md that a compiler does not enforce. CI runs it on every
# push and pull request; run it locally before you open one.
#
#   1. No Swift file under Bastion/ imports BastionEngine.
#   2. The Bastion app target does not link the BastionEngine product.
#      Together, 1 and 2 keep policy enforcement in the daemon.
#   3. No Swift file under BastionDaemon/ imports BastionWording, and the BastionDaemon
#      target does not link it: the wording library is the app's.
#   4. No Swift file of the BastionWording library imports SwiftUI, AppKit or BastionEngine,
#      so it stays Foundation-only and `swift test` covers it.
#   5. No Swift code in Bastion/, BastionDaemon/ or Packages/BastionCore uses `try!`,
#      `@unchecked Sendable`, a force unwrap (`value!`) or a force cast (`as!`).
#   6. The release scripts name the same GitHub repository as UpdateSource.swift, the one
#      place in Swift that pins it, so the one-line install, the release and the updater
#      agree on where releases come from.
#   7. scripts/install.sh and scripts/get-bastion.sh hold the same terminal output block.
#      Each is downloaded and run on its own, so neither can load a shared file.
#
# Checks 1 to 5 skip comments and string literals, so a comment that names a rule does not
# fail them.
#
# Usage: scripts/check-invariants.sh   (no arguments; exits 1 if a rule is broken)
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly repo_root
readonly project="$repo_root/Bastion.xcodeproj"
# Must match the target and product names in Bastion.xcodeproj and Packages/BastionCore/Package.swift.
readonly app_target="Bastion"
readonly daemon_target="BastionDaemon"
readonly engine_product="BastionEngine"
readonly core_product="BastionCore"
readonly wording_product="BastionWording"
readonly wording_sources="Packages/BastionCore/Sources/BastionWording"
readonly engine_sources="Packages/BastionCore/Sources/BastionEngine"
readonly update_source="Packages/BastionCore/Sources/BastionCore/Update/UpdateSource.swift"
readonly release_scripts=("scripts/make-release.sh" "scripts/get-bastion.sh")

failures=0

fail() {
    echo "error: $*" >&2
    failures=$((failures + 1))
}

# Prints the Swift files under the given folders, one per line. `.build` holds SwiftPM output.
swift_files() {
    find "$@" -name '*.swift' -not -path '*/.build/*' -type f | sort
}

# Reads Swift files and reports the banned constructs, as "path:line: what: code".
# Gotcha: a plain grep cannot tell code from text. "Done!" in a string or "no try!" in a
# comment would fail the check. So this scanner first blanks out comments and string
# literals (plain, raw, multi-line, with nested interpolation), keeping line numbers, and
# only then matches.
# Arguments: "imports" and the banned modules separated by "|" (for example
# "SwiftUI|AppKit"), or "constructs"; then the files.
scan_swift() {
    perl -e '
        use strict;
        use warnings;

        my $mode = shift @ARGV;
        my $modules = $mode eq "imports" ? shift @ARGV : "";
        our ($text, $length);

        # Returns (hashes, multiline, index after the opening quotes) when a literal starts at $i.
        sub literal_start {
            my ($i) = @_;
            my $k = $i;
            $k++ while $k < $length && substr($text, $k, 1) eq "#";
            return () unless $k < $length && substr($text, $k, 1) eq "\"";
            if ($k > $i && $i > 0 && substr($text, $i - 1, 1) =~ /\w/) {
                return ();
            }
            my $hashes = $k - $i;
            return ($hashes, 1, $k + 3) if substr($text, $k, 3) eq "\"\"\"";
            return ($hashes, 0, $k + 1);
        }

        # Index just after the closing delimiter of a literal whose body starts at $j.
        sub string_end {
            my ($j, $hashes, $multiline) = @_;
            my $close = ($multiline ? "\"\"\"" : "\"") . ("#" x $hashes);
            my $escape = "\\" . ("#" x $hashes);
            while ($j < $length) {
                if (substr($text, $j, length $escape) eq $escape) {
                    my $k = $j + length $escape;
                    if ($k < $length && substr($text, $k, 1) eq "(") {
                        $j = interpolation_end($k + 1);
                        next;
                    }
                    $j = $k + 1;
                    next;
                }
                return $j + length $close if substr($text, $j, length $close) eq $close;
                die "unterminated string literal\n" if !$multiline && substr($text, $j, 1) eq "\n";
                $j++;
            }
            die "unterminated string literal\n";
        }

        # Index just after the ")" that closes an interpolation whose code starts at $j.
        sub interpolation_end {
            my ($j) = @_;
            my $depth = 0;
            while ($j < $length) {
                my @literal = literal_start($j);
                if (@literal) {
                    $j = string_end($literal[2], $literal[0], $literal[1]);
                    next;
                }
                my $c = substr($text, $j, 1);
                if ($c =~ /[(\[{]/) {
                    $depth++;
                } elsif ($c =~ /[)\]}]/) {
                    return $j + 1 if $depth == 0;
                    $depth--;
                }
                $j++;
            }
            die "unterminated interpolation\n";
        }

        # The file with comments removed and each literal replaced by "", newlines kept.
        sub code_only {
            my $out = "";
            my $i = 0;
            while ($i < $length) {
                if (substr($text, $i, 2) eq "//") {
                    my $end = index($text, "\n", $i);
                    $i = $end < 0 ? $length : $end;
                    next;
                }
                if (substr($text, $i, 2) eq "/*") {
                    my ($depth, $j) = (0, $i);
                    while ($j < $length) {
                        if (substr($text, $j, 2) eq "/*") { $depth++; $j += 2; }
                        elsif (substr($text, $j, 2) eq "*/") { $depth--; $j += 2; last if $depth == 0; }
                        else { $j++; }
                    }
                    $out .= "\n" x (substr($text, $i, $j - $i) =~ tr/\n//);
                    $i = $j;
                    next;
                }
                my @literal = literal_start($i);
                if (@literal) {
                    my $end = string_end($literal[2], $literal[0], $literal[1]);
                    $out .= "\"\"" . ("\n" x (substr($text, $i, $end - $i) =~ tr/\n//));
                    $i = $end;
                    next;
                }
                $out .= substr($text, $i, 1);
                $i++;
            }
            return $out;
        }

        my $status = 0;
        for my $path (@ARGV) {
            open(my $handle, "<", $path) or die "cannot read $path: $!\n";
            local $/;
            $text = <$handle>;
            close($handle);
            $length = length $text;
            my $code = eval { code_only() };
            if (!defined $code) {
                print "$path:0: could not be scanned: $@";
                $status = 1;
                next;
            }
            my $number = 0;
            for my $line (split /\n/, $code, -1) {
                $number++;
                my @found;
                if ($mode eq "imports") {
                    push @found, "imports $1"
                        if $line =~ /^\s*(?:@\w+\s+)*(?:(?:public|package|internal|fileprivate|private)\s+)?import\s+(?:(?:typealias|struct|class|enum|protocol|let|var|func)\s+)?($modules)\b/;
                } else {
                    push @found, "try!" if $line =~ /\btry!/;
                    push @found, "\@unchecked Sendable" if $line =~ /\@unchecked\s+Sendable\b/;
                    # A postfix "!" right after a name, ")" or "]", and not part of "!=".
                    # "try!" is reported above, so it is skipped here.
                    my $rest = $line;
                    $rest =~ s/\btry!//g;
                    push @found, "force unwrap or force cast (!)" if $rest =~ /[\w)\]]!(?!=)/;
                }
                for my $what (@found) {
                    (my $shown = $line) =~ s/^\s+//;
                    print "$path:$number: $what: $shown\n";
                    $status = 1;
                }
            }
        }
        exit $status;
    ' "$@"
}

# Prints "product -> target" for every package product a target links.
package_links() {
    if xcrun --find xcodeproj >/dev/null 2>&1; then
        # Read-only query. Its output lists "Linked products:" as "    BastionCore -> Bastion".
        xcrun xcodeproj pkg list --project "$project" | sed -n -E 's/^[[:space:]]+([^[:space:]]+) -> ([^[:space:]]+)[[:space:]]*$/\1 -> \2/p'
    else
        # Fallback without the xcodeproj tool: read project.xcproj. A target entry starts with
        # its "name" (6 spaces deep); its package links follow as "product-name" entries.
        awk '
            /^      "name": "/ { target = $0; sub(/.*"name": "/, "", target); sub(/".*/, "", target) }
            /"product-name": "/ { product = $0; sub(/.*"product-name": "/, "", product); sub(/".*/, "", product); print product " -> " target }
        ' "$project/project.xcproj"
    fi
}

cd "$repo_root"

echo "Checking that the app does not import $engine_product..."
app_files=()
while IFS= read -r file; do
    app_files+=("$file")
done < <(swift_files Bastion)
if [[ ${#app_files[@]} -eq 0 ]]; then
    fail "found no Swift files under Bastion/; is this the repository root?"
elif ! report="$(scan_swift imports "$engine_product" "${app_files[@]}")"; then
    echo "$report" >&2
    fail "the app must never import $engine_product: policy is decided only in the daemon (AGENTS.md)."
fi

echo "Checking that the daemon and $engine_product do not import $wording_product..."
# The engine is scanned too: the daemon would link the wording through it.
daemon_files=()
while IFS= read -r file; do
    daemon_files+=("$file")
done < <(swift_files BastionDaemon)
engine_file_count=0
while IFS= read -r file; do
    daemon_files+=("$file")
    engine_file_count=$((engine_file_count + 1))
done < <(swift_files "$engine_sources")
if [[ ${#daemon_files[@]} -eq $engine_file_count ]]; then
    fail "found no Swift files under BastionDaemon/; is this the repository root?"
elif [[ $engine_file_count -eq 0 ]]; then
    fail "found no Swift files under $engine_sources; update engine_sources in this script."
elif ! report="$(scan_swift imports "$wording_product" "${daemon_files[@]}")"; then
    echo "$report" >&2
    fail "the daemon must never import $wording_product: it is the app's wording (Packages/BastionCore/Package.swift)."
fi

echo "Checking that $wording_product imports neither SwiftUI, AppKit nor $engine_product..."
wording_files=()
while IFS= read -r file; do
    wording_files+=("$file")
done < <(swift_files "$wording_sources")
if [[ ${#wording_files[@]} -eq 0 ]]; then
    fail "found no Swift files under $wording_sources; update wording_sources in this script."
elif ! report="$(scan_swift imports "SwiftUI|AppKit|$engine_product" "${wording_files[@]}")"; then
    echo "$report" >&2
    fail "$wording_product must stay Foundation-only and must not reach the policy (AGENTS.md)."
fi

echo "Checking the package products each target links..."
if ! links="$(package_links)"; then
    fail "could not read the package links of $project."
elif ! grep -qx "$core_product -> $app_target" <<<"$links" || ! grep -qx "$core_product -> $daemon_target" <<<"$links"; then
    # Both targets always link BastionCore. If a line is missing, the links were not read
    # correctly, and passing would hide a broken check.
    fail "could not find the package links of both targets in $project; update package_links in this script."
else
    if grep -qx "$engine_product -> $app_target" <<<"$links"; then
        fail "the $app_target target links $engine_product. Unlink it: only $daemon_target may link it (AGENTS.md)."
    fi
    if grep -qx "$wording_product -> $daemon_target" <<<"$links"; then
        fail "the $daemon_target target links $wording_product. Unlink it: only $app_target may link it."
    fi
fi

echo "Checking for try!, @unchecked Sendable, force unwraps and force casts..."
all_files=()
while IFS= read -r file; do
    all_files+=("$file")
done < <(swift_files Bastion BastionDaemon Packages/BastionCore)
if ! report="$(scan_swift constructs "${all_files[@]}")"; then
    echo "$report" >&2
    fail "banned constructs found; see AGENTS.md (no try!, no @unchecked Sendable, no force unwraps)."
fi

echo "Checking that the release scripts name the repository UpdateSource.swift pins..."
# Prints the value of `<name> = "<value>"` (Swift) or `readonly <name>="<value>"` (bash).
quoted_value() {
    local name="$1" file="$2"
    sed -n -E "s/^[[:space:]]*(public static let|readonly) $name ?= ?\"([^\"]*)\".*/\2/p" "$file" | head -n 1
}
owner="$(quoted_value owner "$update_source")"
repository="$(quoted_value repository "$update_source")"
if [[ -z "$owner" || -z "$repository" ]]; then
    fail "could not read owner and repository from $update_source; update quoted_value in this script."
else
    for script in "${release_scripts[@]}"; do
        if [[ "$(quoted_value github_owner "$script")" != "$owner" ]] \
            || [[ "$(quoted_value github_repository "$script")" != "$repository" ]]; then
            fail "$script must name the repository $owner/$repository, as $update_source does."
        fi
    done
    # The one-line install in the README and in get-bastion.sh's header fetches the script
    # from the same repository.
    for file in README.md scripts/get-bastion.sh; do
        grep -qF "https://raw.githubusercontent.com/$owner/$repository/main/scripts/get-bastion.sh" "$file" \
            || fail "$file must show the one-line install from $owner/$repository."
    done
fi

echo "Checking that install.sh and get-bastion.sh hold the same terminal output block..."
terminal_block() {
    sed -n '/^# >>> Terminal output\./,/^# <<< Terminal output\./p' "$1"
}
if [[ -z "$(terminal_block scripts/install.sh)" ]]; then
    fail "scripts/install.sh has no terminal output block; update terminal_block in this script."
elif [[ "$(terminal_block scripts/install.sh)" != "$(terminal_block scripts/get-bastion.sh)" ]]; then
    fail "the terminal output blocks of scripts/install.sh and scripts/get-bastion.sh differ."
fi

if [[ $failures -gt 0 ]]; then
    echo "check-invariants: $failures check(s) failed." >&2
    exit 1
fi
echo "check-invariants: all checks passed (${#all_files[@]} Swift files)."
