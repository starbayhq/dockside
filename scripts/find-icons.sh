#!/bin/bash
# Finds the file of each icon named, for the dock to draw.
#
#   find-icons.sh <name>...     "<name>\t<file>" lines, no line for a name
#                               without an icon
#
# An icon the desktop's Omarchy set draws in the theme's colors comes first,
# then app and device icons, the user's before the system's, and SVG before PNG.
# Qt's own lookup can answer "zoom" with a magnifying glass, and
# doesn't see an icon that was installed after the shell started.
shopt -s nullglob

drawn=$HOME/.local/state/omarchy/current/icons
IFS=: read -ra bases <<< "$HOME/.icons:${XDG_DATA_HOME:-$HOME/.local/share}/icons:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
for i in "${!bases[@]}"; do (( i < 2 )) || bases[i]=${bases[i]%/}/icons; done

# The smallest of these files that is large enough for the dock (128 px, by the
# size in their path), or else the largest: reading a 1024 px picture for a
# small icon takes time and memory.
fitting() {
  local file size best=0
  found=""
  for file; do
    size=1
    [[ $file =~ /([0-9]+)(x[0-9]+)?(@[0-9]+x?)?/ ]] && size=${BASH_REMATCH[1]}
    if (( best < 128 ? size > best : size >= 128 && size < best )); then best=$size found=$file; fi
  done
}

find_icon() {
  local name=$1 base files
  found=$drawn/$name.svg
  [[ -f $found ]] && return
  for base in "${bases[@]}"; do
    [[ -d $base ]] || continue
    files=("$base"/{hicolor,Adwaita,AdwaitaLegacy}/*/{apps,devices}/"$name".svg "$base"/*/*/{apps,devices}/"$name".svg "$base"/*/{apps,devices}/*/"$name".svg)
    (( ${#files[@]} )) && { found=${files[0]}; return; }
  done
  for base in "${bases[@]}"; do
    [[ -d $base ]] || continue
    files=("$base"/{hicolor,Adwaita,AdwaitaLegacy}/*/{apps,devices,mimetypes}/"$name".png)
    (( ${#files[@]} )) || files=("$base"/*/*/{apps,devices}/"$name".png "$base"/*/{apps,devices}/*/"$name".png)
    (( ${#files[@]} )) && { fitting "${files[@]}"; return; }
  done
  for found in /usr/share/pixmaps/"$name".{svg,png} ""; do [[ -f $found ]] && return; done
}

for name; do
  [[ -n $name && $name != */* && $name != *[[:cntrl:]*?[]* ]] || continue
  find_icon "$name"
  [[ -n $found ]] && printf '%s\t%s\n' "$name" "$found"
done
exit 0
