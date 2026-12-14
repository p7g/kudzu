#!/bin/bash
# Format the Smalltalk code in src/ with Pharo's own formatter (the browser's Format command).
#
#   scripts/format.sh           rewrite src/ in place
#   scripts/format.sh --check   change nothing; exit 1 if anything is not formatted
#
# Needs a Pharo VM and a Pharo 13 image. Set PHARO_VM and PHARO_IMAGE, or install them at
# /opt/pharo/vm/bin/pharo and /opt/pharo/image/Pharo.image. The image is copied, never modified.
#
# The packages are loaded into the image, every method is formatted, and the packages are
# written back out with the same Tonel writer that Iceberg uses. A method whose formatted
# source would not parse to the same code is left alone and reported.

set -euo pipefail

mode=write
case "${1:-}" in
  --check) mode=check ;;
  "") ;;
  *) echo "usage: $0 [--check]" >&2; exit 2 ;;
esac

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
vm="${PHARO_VM:-/opt/pharo/vm/bin/pharo}"
image="${PHARO_IMAGE:-/opt/pharo/image/Pharo.image}"
[ -x "$vm" ] || { echo "No Pharo VM at $vm (set PHARO_VM)" >&2; exit 2; }
[ -f "$image" ] || { echo "No Pharo image at $image (set PHARO_IMAGE)" >&2; exit 2; }

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cp "$image" "$work/format.image"
cp "${image%.image}.changes" "$work/format.changes"
cp "$(dirname "$image")"/*.sources "$work/"

status=0
# Run in $work, so that anything the image writes (PharoDebug.log, ...) stays out of the caller's directory.
(cd "$work" && KUDZU_SRC="$root/src" KUDZU_OUT="$work/out" \
  "$vm" --headless "$work/format.image" st --quit "$root/scripts/format.st" \
  > "$work/log" 2>&1) || status=$?
grep -vE '^(MetacelloNotification|Fetched|Loaded|Loading)' "$work/log" || true
[ $status = 0 ] && [ -d "$work/out" ] || { echo "Formatting failed; src/ is unchanged." >&2; exit 2; }

packages=$(cd "$work/out" && ls)
if [ "$mode" = check ]; then
  status=0
  for package in $packages; do
    diff -ru "$root/src/$package" "$work/out/$package" || status=1
  done
  [ $status = 0 ] && echo "src/ is formatted." || echo "src/ is not formatted; run scripts/format.sh." >&2
  exit $status
fi

for package in $packages; do
  rm -rf "${root:?}/src/$package"
  cp -r "$work/out/$package" "$root/src/$package"
done
echo "Wrote src/."
