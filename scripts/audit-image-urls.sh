#!/usr/bin/env bash
# Audit every image URL referenced by src="..." / background="..." in *.html.
#
# Usage: scripts/audit-image-urls.sh [--no-github] [DIR]
#   DIR          directory to scan (default: repo root)
#   --no-github  also fail if any github.com image URL remains
#
# Requests each unique URL and prints status, content-type, redirect count.
# Exit 0 only if every in-scope URL (github.com, assets.ifort.com.au) is 200
# with an image/* content-type (and, with --no-github, no github.com image URL
# remains). Third-party hosts are out of scope: failures there are shown as
# WARN and do not change the exit code.
set -u

no_github=0
dir=""
for arg in "$@"; do
  case "$arg" in
    --no-github) no_github=1 ;;
    -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
    -*) echo "unknown option: $arg" >&2; exit 2 ;;
    *) dir="$arg" ;;
  esac
done
dir="${dir:-$(cd "$(dirname "$0")/.." && pwd)}"
[ -d "$dir" ] || { echo "not a directory: $dir" >&2; exit 2; }

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# Unique http(s) URLs from src/background attributes; literal spaces -> %20.
find "$dir" -name '*.html' -not -path '*/.git/*' -print0 \
  | xargs -0 grep -hoiE "(src|background)=(\"[^\"]*\"|'[^']*')" 2>/dev/null \
  | sed -E "s/^[^=]*=[\"']//; s/[\"']\$//" \
  | grep -E '^https?://' \
  | sed 's/ /%20/g' \
  | sort -u > "$tmp/urls"

total=$(wc -l < "$tmp/urls")
[ "$total" -gt 0 ] || { echo "no image URLs found under $dir" >&2; exit 2; }

# group key: github.com/<org> for GitHub, otherwise the host name
group_of() { echo "$1" | sed -E 's#^https?://([^/]+)(/([^/]+))?.*#\1 \3#' \
  | awk '{ if ($1 ~ /github\.com$/) print $1 "/" $2; else print $1 }'; }

check() {
  url="$1"
  out=$(curl -sL -o /dev/null --max-time 30 \
    -w '%{http_code}\t%{content_type}\t%{num_redirects}' "$url" 2>/dev/null) \
    || out=$'000\t-\t0'
  printf '%s\t%s\n' "$out" "$url"
}
export -f check

tr '\n' '\0' < "$tmp/urls" | xargs -0 -n1 -P8 bash -c 'check "$0"' | sort -t$'\t' -k4 > "$tmp/results"

github_count=$(grep -c '://github.com/' "$tmp/urls" || true)

# Print grouped table
while IFS=$'\t' read -r status ctype redirects url; do
  g=$(group_of "$url")
  mark="ok"
  case "$status/$ctype" in
    200/image/*) ;;
    *) case "$url" in
         https://github.com/*|https://assets.ifort.com.au/*) mark="FAIL" ;;
         *) mark="WARN" ;;
       esac ;;
  esac
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$g" "$mark" "$status" "${ctype%%;*}" "$redirects" "$url"
done < "$tmp/results" | sort -t$'\t' -k1,1 -k6,6 > "$tmp/table"

echo "Scanned: $dir"
current=""
while IFS=$'\t' read -r g mark status ctype redirects url; do
  if [ "$g" != "$current" ]; then
    n=$(awk -F'\t' -v g="$g" '$1==g' "$tmp/table" | wc -l)
    printf '\n== %s (%s unique) ==\n' "$g" "$n"
    current="$g"
  fi
  printf '  %-4s %s %-10s redirects=%s  %s\n' "$mark" "$status" "$ctype" "$redirects" "$url"
done < "$tmp/table"

echo
echo "Unique image URLs:        $total"
echo "Remaining github.com URLs: $github_count"
fails=$(awk -F'\t' '$2=="FAIL"' "$tmp/table" | wc -l)
warns=$(awk -F'\t' '$2=="WARN"' "$tmp/table" | wc -l)
echo "Failing URLs (in scope):  $fails"
echo "Broken third-party URLs:  $warns (out of scope, not counted)"

fail=0
[ "$fails" -gt 0 ] && fail=1

if [ "$no_github" -eq 1 ] && [ "$github_count" -gt 0 ]; then
  echo "FAIL: --no-github set but $github_count github.com image URL(s) remain" >&2
  fail=1
fi
exit "$fail"
