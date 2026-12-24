#!/bin/bash
# Makes the pictures in docs/screenshots from the dock itself. Needs what the
# desktop tests need, ImageMagick and Omarchy's Papercraft icons.
set -eu
here=$(dirname "$(realpath "$0")")
docs=$here/../../docs/screenshots
work=$(mktemp -d)
mkdir -p "$docs"

for scene in dock-dawn dock-day guide; do "$here/run.sh" "pictures/$scene" "$work/$scene" & done
wait
# The dock alone, with the same space all around.
for time in dawn day; do
  color=$(magick "$work/dock-$time/dock.png" -format '%[pixel:p{0,0}]' info:)
  magick "$work/dock-$time/dock.png" -trim +repage -bordercolor "$color" -border 36 -strip "$docs/dock-$time.png"
done
for name in preview menu folder settings; do magick "$work/guide/$name.png" -strip -quality 90 "$docs/$name.webp"; done
# For places that list plugins.
magick "$work/guide/whole.png" -strip -quality 90 "$here/../../preview.webp"
echo "$work"
