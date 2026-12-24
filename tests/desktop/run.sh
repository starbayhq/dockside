#!/bin/bash
# Plays a story on a desktop of its own: Hyprland with the dock and a few
# windows, inside a headless Sway, in a sandbox with an empty home folder and no
# network. Nothing of it reaches the desktop it is started from.
#
#   run.sh stories/<name> [folder for pictures and logs]
set -eu
here=$(dirname "$(realpath "$0")")

if [[ ${1:-} != --inside ]]; then
  out=${2:-$(mktemp -d)}
  mkdir -p "$out"
  # Hyprland needs a graphics card that Sway can draw on without a display.
  card=""
  for node in /sys/class/drm/renderD*; do
    [[ $(basename "$(readlink "$node/device/driver")") == nvidia ]] || card=/dev/dri/${node##*/}
  done
  [[ -n $card ]] || { echo "no graphics card to draw on"; exit 77; }
  exec bwrap --ro-bind / / --dev /dev --dev-bind "$card" "$card" --proc /proc --tmpfs /tmp --tmpfs /run/user --tmpfs /home \
    --ro-bind "${TREE:-$here/../..}" /home/tree --ro-bind "$here" /home/kit --bind "$out" /home/out \
    --dir /run/user/1000 --dir /home/tester --unshare-net --unshare-pid --unshare-ipc --die-with-parent --clearenv \
    --setenv HOME /home/tester --setenv USER tester --setenv XDG_RUNTIME_DIR /run/user/1000 --setenv PATH /home/tester/bin:/usr/bin \
    --setenv LANG C.UTF-8 --setenv OMARCHY_PATH /usr/share/omarchy --setenv CARD "$card" \
    --setenv DBUS_SESSION_BUS_ADDRESS unix:path=/run/user/1000/no-bus --setenv DBUS_SYSTEM_BUS_ADDRESS unix:path=/run/user/1000/no-bus \
    --setenv QT_QPA_PLATFORM wayland --setenv QS_DISABLE_FILE_WATCHER 1 --setenv QS_NO_CRASH_HANDLER 1 --setenv LIBGL_DEBUG quiet \
    --chdir /home/tester /bin/bash /home/kit/run.sh --inside "$1"
fi

wait_for() { for _ in {1..200}; do [[ -S $1 ]] && return; sleep .02; done; echo "no $1"; exit 1; }
prlimit --core=1:1 --pid $$
mkdir -p ~/bin
printf 'xwayland disable\nswaybg_command -\noutput * mode %s@60Hz\ndefault_border none\n' "$(python3 -B /home/kit/desktop.py size "$2")" > ~/sway.conf
WLR_BACKENDS=headless WLR_RENDERER=gles2 WLR_RENDER_DRM_DEVICE=$CARD WLR_HEADLESS_OUTPUTS=1 WLR_LIBINPUT_NO_DEVICES=1 \
  sway -c ~/sway.conf > /home/out/sway.log 2>&1 &
wait_for "$XDG_RUNTIME_DIR/wayland-1"
python3 -I /home/kit/relay.py > /home/out/relay.log 2>&1 &
wait_for "$XDG_RUNTIME_DIR/wayland-relay"
cat > ~/hyprland.lua <<'C'
hl.config({ animations = { enabled = false }, misc = { disable_hyprland_logo = true, disable_splash_rendering = true, disable_watchdog_warning = true }, xwayland = { enabled = false } })
C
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
