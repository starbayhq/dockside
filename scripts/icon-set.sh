#!/bin/bash
# Draws an Omarchy icon set for the dock alone, so the dock can show a set
# other than the one `omarchy icons set` put on the whole desktop.
#
#   icon-set.sh list        set names, one per line ("original" included)
#   icon-set.sh <set>       "<icon name>\t<file>" lines the dock uses in place
#                           of the desktop's own
#
# A set is drawn like omarchy-theme-set-icons does it (the user's
# ~/.config/omarchy/icons/<set> laid over the built-in one, *.svg.tpl rendered
# in the current theme's colors) but into the dock's cache, never into the
# hicolor links Omarchy owns. Every icon those links replace and the chosen set
# does not draw gets its packaged file back, so "original" is every app's own
# icon whatever the desktop set is.

set -u
shopt -s nullglob

OMARCHY_PATH=${OMARCHY_PATH:-/usr/share/omarchy}
USER_SETS="$HOME/.config/omarchy/icons"
CURRENT="$HOME/.local/state/omarchy/current"
LINKS="${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor/scalable/apps"

if [[ ${1:-} == "list" ]]; then
  { for d in "$OMARCHY_PATH/icons"/*/ "$USER_SETS"/*/; do d=${d%/}; echo "${d##*/}"; done; echo original; } | sort -u
  exit 0
fi

SET=${1:-}
# The name is joined into paths.
[[ $SET =~ ^[a-z0-9_][a-z0-9._+-]*$ ]] || { echo "bad set name" >&2; exit 1; }
OUT="${XDG_CACHE_HOME:-$HOME/.cache}/dockside/icons/$SET"
DIRS=("$OMARCHY_PATH/icons/$SET" "$USER_SETS/$SET")
BATCH=256

umask 077
for directory in "${OUT%/icons/*}" "${OUT%/*}"; do
  [[ ! -L $directory ]] && mkdir -p -- "$directory" && [[ -O $directory ]] || exit 1
done
[[ ! -L $OUT && ( ! -e $OUT || -d $OUT ) ]] || exit 1
stage=$(mktemp -d "${OUT%/*}/.stage.XXXXXX") || exit 1
src=""
trap 'rm -rf "$stage" ${src:+"$src"}' EXIT

# Copy one layer at a time. Templates win within a directory, then the
# user's files win over either kind of built-in icon. A plain SVG can go
# straight to the stage. Only templates need to pass through the renderer.
copy_layer() {
  local dir=$1 suffix=$2 dest=$3 icon name other i
  local -a files=() replaced=()
  for icon in "$dir"/*."$suffix"; do
    # A set cloned from git keeps its symlinks out, as Omarchy does.
    [[ -f $icon && ! ( -L $icon && -e $dir/.git ) ]] || continue
    name=${icon##*/}
    [[ $name != *[[:cntrl:]]* ]] || continue
    files+=("$icon")
    if [[ $suffix == svg ]]; then other="$src/$name.tpl"; else other="$stage/${name%.tpl}"; fi
    [[ ! -e $other ]] || replaced+=("$other")
  done
  # Bound the command lines even for large sets. Removing the destination
  # also lets a later layer replace a read-only file of the same kind.
  for ((i = 0; i < ${#replaced[@]}; i += BATCH)); do
    rm -f -- "${replaced[@]:i:BATCH}" || exit 1
  done
  for ((i = 0; i < ${#files[@]}; i += BATCH)); do
    cp --remove-destination -t "$dest" -- "${files[@]:i:BATCH}" || exit 1
  done
}

if [[ $SET != original ]]; then
  src=$(mktemp -d) || exit 1
  for dir in "${DIRS[@]}"; do
    copy_layer "$dir" svg "$stage"
    copy_layer "$dir" svg.tpl "$src"
  done
  # In Papercraft the three waves show through the disc onto the paper
  # layer. Darken that layer only in the dock's copy of the stock template.
  # Leave the user's own artwork alone.
  if [[ $SET == papercraft ]]; then
    for name in spotify-client omarchy-spotify; do
      icon="$OMARCHY_PATH/icons/$SET/$name.svg.tpl"
      user="$USER_SETS/$SET/$name.svg"
      [[ -f $icon && ! -L $icon && ! -e $user && ! -e $user.tpl ]] || continue
      sed 's/{{ icon_paper }}/#121212/g' "$icon" > "$src/$name.svg.tpl" || exit 1
    done
  fi
  for icon in "$stage"/*.svg; do
    [[ -s $icon ]] || exit 1
  done
  omarchy-theme-set-templates --icons "$CURRENT/theme" "$stage" "$src" >/dev/null 2>&1 || exit 1
  # The renderer can return success when a palette is missing.
  for icon in "$src"/*.svg.tpl; do
    name=${icon##*/}
    [[ -s "$stage/${name%.tpl}" ]] || exit 1
  done
fi

# Publish in one rename. After an exchange the trap removes the previous set.
if [[ -d $OUT ]]; then
  mv -T --exchange --no-copy -- "$stage" "$OUT" || exit 1
else
  mv -T --no-copy -- "$stage" "$OUT" || exit 1
fi

for icon in "$OUT"/*.svg; do
  name=${icon##*/}
  printf '%s\t%s\n' "${name%.svg}" "$icon"
done

packaged_icon() {
  local name=${1%.svg} f size found=""
  local -a pngs=()
  for f in /usr/share/icons/hicolor/scalable/apps/"$name".svg \
           /var/lib/flatpak/exports/share/icons/hicolor/scalable/apps/"$name".svg \
           /usr/share/pixmaps/"$name".svg; do
    [[ -f $f ]] && { found=$f; break; }
  done
  if [[ -z $found ]]; then
    # Largest PNG, packaged or the user's own. Only sort when there's a choice.
    for f in /usr/share/icons/hicolor/*/apps/"$name".png "${LINKS%/scalable/apps}"/*/apps/"$name".png; do
      [[ -f $f || -L $f ]] || continue
      size=${f%/apps/*}
      pngs+=("${size##*/}"$'\t'"$f")
    done
    if (( ${#pngs[@]} > 1 )); then
      mapfile -td '' pngs < <(printf '%s\0' "${pngs[@]}" | sort -zV)
    fi
    if (( ${#pngs[@]} )); then
      found=${pngs[-1]#*$'\t'}
    elif [[ -f /usr/share/pixmaps/$name.png || -L /usr/share/pixmaps/$name.png ]]; then
      found=/usr/share/pixmaps/$name.png
    fi
  fi
  [[ -n $found ]] && printf '%s\t%s\n' "$name" "$found"
}

# Restore only the desktop links the chosen set doesn't already cover.
links=()
for link in "$LINKS"/*.svg; do
  [[ -L $link && ! -f $OUT/${link##*/} ]] && links+=("$link")
done
for ((i = 0; i < ${#links[@]}; i += BATCH)); do
  batch=("${links[@]:i:BATCH}")
  mapfile -td '' targets < <(readlink -z -- "${batch[@]}")
  for j in "${!batch[@]}"; do
    # A link removed mid-scan leaves a hole in readlink's output.
    if (( ${#targets[@]} == ${#batch[@]} )); then
      target=${targets[j]}
    else
      target=$(readlink -- "${batch[j]}")
    fi
    [[ $target == "$CURRENT/icons/"* ]] && packaged_icon "${batch[j]##*/}"
  done
done
exit 0
