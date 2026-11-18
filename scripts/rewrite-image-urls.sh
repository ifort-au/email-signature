#!/usr/bin/env bash
# Rewrite GitHub-hosted image URLs in tracked *.html to the CloudFront host:
#   https://github.com/(ifort-au|ifort-safetytech)/email-signature/blob/main/<path>?raw=true
#   -> https://assets.ifort.com.au/signatures/<path>
# '//' inside <path> is collapsed to '/'; %20 and everything else is kept.
#
# Usage: scripts/rewrite-image-urls.sh [--apply]
#   (default) dry-run: print replacement counts per file, change nothing
#   --apply   edit files in place (bytes outside the URLs are untouched)
#
# Exit non-zero if any github.com/(ifort-au|ifort-safetytech)/email-signature
# reference would remain after the rewrite.
set -u

apply=0
case "${1:-}" in
  "") ;;
  --apply) apply=1 ;;
  -h|--help) sed -n '2,13p' "$0"; exit 0 ;;
  *) echo "unknown option: $1" >&2; exit 2 ;;
esac

cd "$(cd "$(dirname "$0")/.." && pwd)" || exit 2

NEW_BASE="https://assets.ifort.com.au/signatures"
export NEW_BASE APPLY="$apply"

git ls-files -z '*.html' | xargs -0 perl -e '
  my ($files, $total, $left) = (0, 0, 0);
  for my $f (@ARGV) {
    open(my $in, "<:raw", $f) or die "$f: $!";
    local $/; my $s = <$in>; close $in;
    my $n = ($s =~ s{https://github\.com/(?:ifort-au|ifort-safetytech)/email-signature/blob/main/([^"\x27\s?<>]+)\?raw=true}
                    {my $p = $1; $p =~ s{/{2,}}{/}g; "$ENV{NEW_BASE}/$p"}ge);
    my $rest = () = $s =~ m{github\.com/(?:ifort-au|ifort-safetytech)/email-signature}g;
    if ($n) {
      printf "%4d  %s\n", $n, $f;
      $files++; $total += $n;
      if ($ENV{APPLY}) { open(my $out, ">:raw", $f) or die "$f: $!"; print $out $s; close $out; }
    }
    if ($rest) { printf STDERR "UNMATCHED %d github reference(s) left in %s\n", $rest, $f; $left += $rest; }
  }
  printf "\n%s %d replacements across %d files; %d unmatched github references\n",
         ($ENV{APPLY} ? "Applied" : "Dry-run:"), $total, $files, $left;
  exit($left ? 1 : 0);
'
