#!/bin/bash
# Run each pair in sequence. The desktop jobs share a GPU and can distort
# each other's CPU counters and frame timing if run concurrently.
set -eu
umask 077
here=$(dirname "$(realpath "$0")")
current=$(realpath "$here/../..")
usage() {
  echo "Usage: $0 BEFORE_DIR [active|per-frame|per-frame-all|refresh|measure|scale|all]  or  $0 --stock [active|per-frame|per-frame-all|measure|all]  or  $0 --retention|--extended" >&2
  exit 2
}
(( $# == 1 || $# == 2 )) || usage
mode=${2-active}
options=()
case $1 in
  --stock)
    case $mode in active|per-frame|per-frame-all|measure|all) ;; *) usage ;; esac
    baseline=$current
    options+=(--stock) ;;
  --retention|--extended)
    (( $# == 1 )) || usage
    mode=${1#--} ;;
  *)
    [[ -f "$1/Dockside.qml" ]] || usage
    baseline=$(realpath -- "$1")
    case $mode in active|per-frame|per-frame-all|refresh|measure|scale|all) ;; *) usage ;; esac ;;
esac
cache=${XDG_CACHE_HOME:-$HOME/.cache}
mkdir -p "$cache"
out=$(mktemp -d "$cache/dockside-bench.XXXXXXXX")
echo "Saving reports in $out"
status=0

# Report every regression in a multi-rate run. A missing or broken
# measurement still stops the run immediately.
check() {
  local rc=0
  python3 -B "$@" || rc=$?
  if (( rc == 1 )); then status=1; elif (( rc != 0 )); then exit "$rc"; fi
}

pairs() {
  local workload=$1 folder=$2 story=measure-$1 first n side dir
  local -a order
  [[ $workload != measure ]] || story=measure
  first=$story
  if (( ${#options[@]} )); then first=${story/#measure/measure-stock}; fi
  for n in 1 2 3; do
    order=(before after)
    if (( n == 2 )); then order=(after before); fi
    for side in "${order[@]}"; do
      echo "$workload run $n ($side)"
      dir="$folder/$side/$n"
      if [[ $side == before ]]; then
        TREE=$baseline "$here/run.sh" "$first" "$dir"
      else
        TREE=$current "$here/run.sh" "$story" "$dir"
      fi
    done
  done
  check "$here/compare.py" "${options[@]}" \
    --before "$folder"/before/*/"$workload.json" --after "$folder"/after/*/"$workload.json"
}

memory() {
  TREE=$current "$here/run.sh" "measure-$1" "$out/$1"
  check "$here/retention.py" "$out/$1/retention.json"
}

case $mode in
  per-frame-all)
    for hz in 60 120 144; do
      for scale in 2 1.5; do
        DOCKSIDE_HZ=$hz DOCKSIDE_SCALE=$scale pairs per-frame "$out/$hz/${scale}x"
      done
    done ;;
  all)
    for hz in 60 120 144; do
      DOCKSIDE_HZ=$hz pairs active "$out/$hz/active"
      if [[ $1 != --stock ]]; then DOCKSIDE_HZ=$hz pairs refresh "$out/$hz/refresh"; fi
    done
    if [[ $1 != --stock ]]; then DOCKSIDE_HZ=60 memory extended; fi ;;
  retention|extended) memory "$mode" ;;
  *) pairs "$mode" "$out" ;;
esac
exit "$status"
