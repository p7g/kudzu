#!/bin/bash
# Run a few real turns against the Messages API, to check that a setup works end to end:
# a plain eval, fix-and-continue on a broken method, and growing a new tool. Prints what
# the agent does and, for each request, the tokens it used (so you can see the cache work).
#
#   scripts/try.sh [model]      default model: claude-haiku-5-5
#
# Needs ANTHROPIC_API_KEY, and a Pharo VM and Pharo 13 image as for scripts/test.sh
# (PHARO_VM and PHARO_IMAGE, or /opt/pharo). The image is copied, never modified.
# Set KUDZU_BASE_URL to send the requests somewhere other than https://api.anthropic.com.

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
vm="${PHARO_VM:-/opt/pharo/vm/bin/pharo}"
image="${PHARO_IMAGE:-/opt/pharo/image/Pharo.image}"
[ -x "$vm" ] || { echo "No Pharo VM at $vm (set PHARO_VM)" >&2; exit 2; }
[ -f "$image" ] || { echo "No Pharo image at $image (set PHARO_IMAGE)" >&2; exit 2; }
[ -n "${ANTHROPIC_API_KEY:-}" ] || { echo "Set ANTHROPIC_API_KEY first." >&2; exit 2; }

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cp "$image" "$work/try.image"
cp "${image%.image}.changes" "$work/try.changes"
cp "$(dirname "$image")"/*.sources "$work/"

cd "$work"
KUDZU_SRC="$root/src" KUDZU_MODEL="${1:-claude-haiku-5-5}" \
  "$vm" --headless "$work/try.image" st --quit "$root/scripts/try.st" 2>&1 |
  grep -a -vE '^(MetacelloNotification|Fetched|Loaded|Loading)'
