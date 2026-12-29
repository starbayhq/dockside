#!/bin/bash
# Copies files into a folder:
#   copy-into.sh [--say <failed> <left over in %1>] [--entry <version>] <folder> <file>...
# With --say it notifies the user itself, since it can outlive the dock.
#
# Stage each item on the destination filesystem. A competing drop, a directory
# or even a dangling symlink must never become the target of a recursive copy.
set -eu
failed="" leftover="" stage=""
if [[ $1 == --say ]]; then failed=$2; leftover=$3; shift 3; fi
finish() {
  local status=$? words=$failed
  trap - EXIT
  if [[ $stage ]]; then
    # cp can leave read-only copies behind on an error. Only adjust the
    # directories in our unpublished copy, never symlinks or the source.
    if [[ -d $stage/item && ! -L $stage/item ]]; then
      find -P "$stage" -type d -exec chmod u+rwx -- {} \; 2>/dev/null || :
    fi
    rm -rf -- "$stage" || status=1 words=${leftover//"%1"/"${stage##*/}"}
  fi
  if (( status )) && [[ $words ]]; then omarchy-notification-send "$words" || :; fi
  exit "$status"
}
trap finish EXIT

# Only a drag from a Dockside folder carries a listing version. Its
# watcher may not have seen a replacement yet when the button comes up.
entry=""
if [[ $1 == --entry ]]; then
  [[ $# == 4 && $2 ]] || exit 1
  entry=$2; shift 2
fi
check_entry() {
  if [[ $entry == *-* ]]; then
    # Like cp -rT, compare a symlink itself, not what it points to.
    [[ $(stat -c '%d-%i' -- "$1") == "$entry" ]]
  elif [[ $entry ]]; then
    python3 -BIS "${BASH_SOURCE[0]%/*}/previews.py" check "$1" "$entry"
  fi
}

dest=$1; shift
[[ -d $dest && $# -gt 0 ]] || exit 1
# Keep staging, cleanup and publishing on the same filesystem even if
# the mountpoint or directory name is reused during a long copy.
requested=$dest
exec {folder}< "$requested"
dest=/proc/self/fd/$folder
limit=$(getconf NAME_MAX "$dest")
[[ $limit =~ ^[1-9][0-9]*$ ]] || exit 1
# Count bytes for the filesystem, but trim whole UTF-8 characters below.
LC_ALL=C.UTF-8
fits() {
  local LC_ALL=C
  (( ${#1} <= limit ))
}

stage=$(mktemp -d -- "$dest/.dockside-XXXXXXXX")

for src in "$@"; do
  src=${src%/}
  [[ $src == /* && ( -e $src || -L $src ) ]] || exit 1
  [[ ${src%/*}/ -ef $dest ]] && continue
  name=${src##*/}
  [[ $name && $name != . && $name != .. ]] || exit 1
  # cp can traverse most of a large tree before it encounters its own
  # staging directory. Reject the drop up front, including through aliases.
  if [[ ! -L $src && -d $src ]]; then
    relative=$(realpath -e --relative-base="$src" -- "$dest")
    [[ $relative == /* ]] || exit 1
  fi
  check_entry "$src"
  cp -rT -- "$src" "$stage/item"
  check_entry "$src"
  [[ $dest -ef $requested && ( -e $stage/item || -L $stage/item ) ]] || exit 1

  stem=$name; ext=""
  if [[ ! -d $src && $name == ?*.* ]]; then stem=${name%.*}; ext=".${name##*.}"; fi
  suffix=""; n=2
  while [[ -e $stage/item || -L $stage/item ]]; do
    # If the extension alone leaves no space for a number, treat the
    # whole name as the stem.
    if ! fits "$suffix$ext"; then stem+=$ext; ext=""; fi
    while ! fits "$stem$suffix$ext"; do
      [[ $stem ]] || exit 1
      stem=${stem%?}
    done
    target="$dest/$stem$suffix$ext"
    # --update=none leaves the staged item in place if a name is taken.
    [[ $dest -ef $requested ]] || exit 1
    if [[ ! -e $target && ! -L $target ]]; then
      mv -T --no-copy --update=none -- "$stage/item" "$target"
    fi
    suffix=" $n"; n=$((n + 1))
  done
  [[ $dest -ef $requested && ( -e $target || -L $target ) ]] || exit 1
done
