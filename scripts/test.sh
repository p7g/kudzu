#!/bin/bash
# Load src/ into a copy of a Pharo 13 image and run its tests. Exits 1 if any test fails.
#
# Needs a Pharo VM and a Pharo 13 image. Set PHARO_VM and PHARO_IMAGE, or install them at
# /opt/pharo/vm/bin/pharo and /opt/pharo/image/Pharo.image. The image is copied, never modified.

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
vm="${PHARO_VM:-/opt/pharo/vm/bin/pharo}"
image="${PHARO_IMAGE:-/opt/pharo/image/Pharo.image}"
[ -x "$vm" ] || { echo "No Pharo VM at $vm (set PHARO_VM)" >&2; exit 2; }
[ -f "$image" ] || { echo "No Pharo image at $image (set PHARO_IMAGE)" >&2; exit 2; }

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cp "$image" "$work/test.image"
cp "${image%.image}.changes" "$work/test.changes"
cp "$(dirname "$image")"/*.sources "$work/"

status=0
# Run in $work, so that anything the image writes (PharoDebug.log, ...) stays out of the caller's directory.
(cd "$work" && KUDZU_SRC="$root/src" \
  "$vm" --headless "$work/test.image" st --quit "$root/scripts/test.st" \
  > "$work/log" 2>&1) || status=$?
grep -vE '^(MetacelloNotification|Fetched|Loaded|Loading)' "$work/log" || true
# The image can quit without finishing the script and still exit 0, so insist on the summary.
if ! grep -qE '^[0-9]+ passed, [0-9]+ failed$' "$work/log"; then
  echo "The image stopped before the tests finished (exit status $status); the last test named above is where." >&2
  exit 1
fi
exit $status
