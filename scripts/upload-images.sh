#!/usr/bin/env bash
# Sync the repo's tracked image files to s3://$BUCKET/signatures/<repo path>.
#
# Usage: scripts/upload-images.sh [--dry-run] [--force]
#   --dry-run  show what would happen, change nothing
#   --force    overwrite keys whose existing bytes differ (default: refuse)
#
# Idempotent: files already in S3 with identical bytes are skipped.
# Published images are immutable (old emails keep pointing at them), so an
# existing key with different bytes is an error unless --force is given.
# Prefer a new file name over --force.
set -u

BUCKET="${BUCKET:-ifort-email-signature-assets}"
PREFIX="signatures"
AWS_PROFILE="${AWS_PROFILE:-default}"
export AWS_PROFILE
CACHE_CONTROL="public, max-age=31536000, immutable"

dry=0; force=0
for arg in "$@"; do
  case "$arg" in
    --dry-run) dry=1 ;;
    --force) force=1 ;;
    -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

cd "$(cd "$(dirname "$0")/.." && pwd)" || exit 2

content_type() {
  case "${1,,}" in
    *.png) echo image/png ;;
    *.jpg|*.jpeg) echo image/jpeg ;;
    *.gif) echo image/gif ;;
    *.svg) echo image/svg+xml ;;
    *.webp) echo image/webp ;;
    *) return 1 ;;
  esac
}

tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT

# key<TAB>etag for everything already under the prefix
aws s3api list-objects-v2 --bucket "$BUCKET" --prefix "$PREFIX/" \
  --query 'Contents[].[Key,ETag]' --output text 2>"$tmp/err" \
  | grep -v '^None$' | tr -d '"' > "$tmp/remote"
if [ -s "$tmp/err" ]; then cat "$tmp/err" >&2; exit 2; fi

uploaded=0; skipped=0; conflicts=0; unknown=0
while IFS= read -r -d '' f; do
  ct=$(content_type "$f") || { echo "SKIP (not an image type) $f"; unknown=$((unknown+1)); continue; }
  key="$PREFIX/$(echo "$f" | sed 's#//*#/#g')"
  md5=$(md5sum "$f" | cut -d' ' -f1)
  remote_etag=$(awk -F'\t' -v k="$key" '$1==k {print $2}' "$tmp/remote")

  if [ -z "$remote_etag" ]; then action="UPLOAD"
  elif [ "$remote_etag" = "$md5" ]; then action="same  "
  elif [ "$force" -eq 1 ]; then action="FORCE "
  else action="CONFLICT"; fi

  case "$action" in
    same*) skipped=$((skipped+1)); [ "$dry" -eq 1 ] && echo "$action $key" ;;
    CONFLICT)
      conflicts=$((conflicts+1))
      echo "CONFLICT $key (S3 bytes differ; rename the file or use --force)" >&2 ;;
    *)
      echo "$action $key  ($ct)"
      if [ "$dry" -eq 0 ]; then
        aws s3api put-object --bucket "$BUCKET" --key "$key" --body "$f" \
          --content-type "$ct" --cache-control "$CACHE_CONTROL" >/dev/null \
          || { echo "FAILED $key" >&2; exit 1; }
      fi
      uploaded=$((uploaded+1)) ;;
  esac
done < <(git ls-files -z -- ':(icase)*.png' ':(icase)*.jpg' ':(icase)*.jpeg' ':(icase)*.gif' ':(icase)*.svg' ':(icase)*.webp')

verb="uploaded"; [ "$dry" -eq 1 ] && verb="would upload"
echo
echo "$verb: $uploaded   unchanged: $skipped   conflicts: $conflicts   skipped: $unknown"
[ "$conflicts" -eq 0 ]
