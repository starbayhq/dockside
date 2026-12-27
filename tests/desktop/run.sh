#!/bin/bash
# Plays a story on a desktop of its own: Hyprland with the dock and a few
# windows, inside a headless Sway, in a sandbox with an empty home folder and no
# network. Nothing of it reaches the desktop it is started from.
#
#   run.sh stories/<name> [folder for pictures and logs]
set -eu
here=$(dirname "$(realpath "$0")")
DOCKSIDE_HZ=${DOCKSIDE_HZ-60}
DOCKSIDE_SCALE=${DOCKSIDE_SCALE-2}
case $DOCKSIDE_SCALE in
  2|1.5) ;;
  *) echo "DOCKSIDE_SCALE must be 2 or 1.5" >&2; exit 2 ;;
esac
case $DOCKSIDE_HZ in
  60|120|144) ;;
  *) echo "DOCKSIDE_HZ must be 60, 120 or 144" >&2; exit 2 ;;
esac

if [[ ${1:-} != --inside ]]; then
  out=${2:-$(mktemp -d)}
  mkdir -p "$out"
  # Hyprland needs a graphics card that Sway can draw on without a display.
  card=""
  for node in /sys/class/drm/renderD*; do
    [[ -c /dev/dri/${node##*/} ]] || continue
    [[ $(basename "$(readlink "$node/device/driver")") == nvidia ]] || card=/dev/dri/${node##*/}
  done
  [[ -n $card ]] || { echo "no graphics card to draw on"; exit 77; }
  exec bwrap --ro-bind / / --dev /dev --dev-bind "$card" "$card" --proc /proc --tmpfs /tmp --tmpfs /run/user --tmpfs /home \
    --ro-bind "${TREE:-$here/../..}" /home/tree --ro-bind "$here" /home/kit --bind "$out" /home/out \
    --dir /run/user/1000 --dir /home/tester --unshare-net --unshare-pid --unshare-ipc --die-with-parent --clearenv \
    --setenv HOME /home/tester --setenv USER tester --setenv XDG_RUNTIME_DIR /run/user/1000 --setenv PATH /home/tester/bin:/usr/bin \
    --setenv LANG C.UTF-8 --setenv OMARCHY_PATH /usr/share/omarchy --setenv CARD "$card" --setenv DOCKSIDE_HZ "$DOCKSIDE_HZ" --setenv DOCKSIDE_SCALE "$DOCKSIDE_SCALE" \
    --setenv DBUS_SESSION_BUS_ADDRESS unix:path=/run/user/1000/no-bus --setenv DBUS_SYSTEM_BUS_ADDRESS unix:path=/run/user/1000/no-bus \
    --setenv QT_QPA_PLATFORM wayland --setenv QS_DISABLE_FILE_WATCHER 1 --setenv QS_NO_CRASH_HANDLER 1 --setenv LIBGL_DEBUG quiet \
    --chdir /home/tester /bin/bash /home/kit/run.sh --inside "$1"
fi

wait_for() { for _ in {1..200}; do [[ -S $1 ]] && return; sleep .02; done; echo "no $1"; exit 1; }
prlimit --core=1:1 --pid $$
if [[ $2 == measure-per-frame || $2 == measure-stock-per-frame ]]; then
  export MEASURE_PER_FRAME=1
  set -- --inside "${2%-per-frame}-active"
fi
if [[ $2 == measure-frames || $2 == measure-stock-frames ]]; then
  export MEASURE_FRAMES=1
  set -- --inside "${2%-frames}"
fi
if [[ $2 == measure-stock || $2 == measure-stock-active ]]; then
  export MEASURE_STOCK=1
  set -- --inside "${2/-stock/}"
elif [[ $2 == measure-replay ]]; then
  export MEASURE_REPLAY=1
  set -- --inside measure-soak
elif [[ $2 == measure-retention || $2 == measure-extended ]]; then
  if [[ $2 == measure-extended ]]; then export MEASURE_EXTENDED=1; fi
  export MEASURE_RETENTION=1
  set -- --inside measure-soak
fi
mkdir -p ~/bin
size=$(python3 -B /home/kit/desktop.py size "$2")
printf 'xwayland disable\nswaybg_command -\noutput * mode %s@%sHz\ndefault_border none\n' "$size" "$DOCKSIDE_HZ" > ~/sway.conf
WLR_BACKENDS=headless WLR_RENDERER=gles2 WLR_RENDER_DRM_DEVICE=$CARD WLR_HEADLESS_OUTPUTS=1 WLR_LIBINPUT_NO_DEVICES=1 \
  sway -c ~/sway.conf > /home/out/sway.log 2>&1 &
wait_for "$XDG_RUNTIME_DIR/wayland-1"
python3 -I /home/kit/relay.py > /home/out/relay.log 2>&1 &
wait_for "$XDG_RUNTIME_DIR/wayland-relay"
cat > ~/hyprland.lua <<'C'
hl.config({ animations = { enabled = false }, misc = { disable_hyprland_logo = true, disable_splash_rendering = true, disable_watchdog_warning = true }, xwayland = { enabled = false } })
C
# A startup reload can undo the mode set by set_display() and fall back to 60 Hz.
if [[ $2 == measure || $2 == measure-active || $2 == measure-refresh ]]; then
  scale=$DOCKSIDE_SCALE
  if [[ $2 == measure-refresh ]]; then scale=2; fi
  printf 'hl.monitor({ output = "", mode = "%s@%s", position = "auto", scale = %s })\n' "$size" "$DOCKSIDE_HZ" "$scale" >> ~/hyprland.lua
fi
if [[ $2 == measure-active || $2 == measure-refresh ]]; then
  echo 'hl.config({ animations = { enabled = true }, input = { follow_mouse = 0 } })' >> ~/hyprland.lua
fi
export HYPRLAND_NO_CRASHREPORTER=1 HYPRLAND_NO_RT=1 HYPRLAND_NO_SD_NOTIFY=1 HYPRLAND_NO_SD_VARS=1 HYPRLAND_NO_SD_TARGET=1
WAYLAND_DISPLAY=wayland-relay Hyprland --config ~/hyprland.lua > /home/out/hyprland.log 2>&1 &
for _ in {1..200}; do
  HYPRLAND_INSTANCE_SIGNATURE=$(ls "$XDG_RUNTIME_DIR/hypr" 2>/dev/null | head -1)
  [[ -n $HYPRLAND_INSTANCE_SIGNATURE && -S $XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.socket2.sock ]] && break
  sleep .02
done
export HYPRLAND_INSTANCE_SIGNATURE WAYLAND_DISPLAY=wayland-2
wait_for "$XDG_RUNTIME_DIR/wayland-2"
exec python3 -B /home/kit/desktop.py play "$2"
