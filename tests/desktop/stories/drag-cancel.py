# Escape cancels a dock drag before release, then the app gets the keyboard back.
OPTIONS = dict(size=(820, 460), settings=dict(previews=False, collapse=False, motion="reduced",
    pins=["nvim", "btop"], folders=[dict(path="~/Downloads")]))
config('{ cursor = { no_warps = true }, input = { follow_mouse = 0 } }')
put("Downloads/hello.txt")
window("one", 2)
window("foot", 1, "Reader", ("sh", "-c", 'stty raw -echo; cat > "$HOME/typed"'))
away(); start()


def held(): return run("dock.dockWindows[0].dragging")
def typed(): return open(HOME + "/typed", "rb").read()
def state():
    return spaces(), run("[dock.position, dock.config.pins, dock.config.folders.map(f => f.path)]")


def cancel(source, target):
    before = state()
    drag(source, target, drop=False)
    until(held)
    key("Escape"); until(held, False)
    # Continued motion with the button still down must not restart the drag.
    pointer.move(target[0] + 3, target[1] + 3)
    pointer.button(0); away()
    stays(state, before, .2)
    assert not menu() and "dockside-move" not in layers()
    assert not run("dock.dockWindows[0].fitFrozen")


cancel(spot("FolderIcon"), (450, 130))
cancel(spot("DockArt"), spot("DockArt", 1))
cancel(spot("AppsButton"), (20, 250))
cancel(spot("Digit", text="1"), spot("Digit", text="2"))
cancel(app("foot"), spot("Section", ws=2))
type_in("ready"); until(typed, b"ready")

# A second button can't turn a right press into a drag before lift.
for source, target in [(spot("Digit", text="1"), spot("Digit", text="2")),
                       (spot("AppsButton"), (20, 250))]:
    before = state()
    point(source); pointer.button(1, 0x111); pointer.button(1)
    pointer.move(*target, ms=280)
    assert not held()
    pointer.button(0); pointer.button(0, 0x111); away()
    stays(state, before, .2)
    assert not menu()

# A new panel can trigger a release before the actual button comes up.
put("bin/omarchy-shell", "#!/bin/sh\nexit 1\n", 0o755)
for command, panel in [("settings", "dockside-settings"), ("apps", "omarchy-dock-apps")]:
    before = state()
    drag(spot("FolderIcon"), (450, 130), drop=False); until(held)
    ipc(command); until(lambda: panel in layers())
    until(held, False)
    key("Escape"); until(lambda: panel not in layers())
    pointer.button(0); away()
    stays(state, before, .2)

# Releasing normally still commits the next drag and returns focus.
drag(spot("DockArt"), spot("DockArt", 1))
until(lambda: run("dock.config.pins"), ["btop", "nvim"])
type_in("again"); until(typed, b"readyagain")

# A new window may interrupt the grab. Moving the pointer then delivers
# a release even with the button still down. Never remove a shortcut on it.
for kind in ("FolderIcon", "DockArt", "AppsButton"):
    before = state()[1]
    drag(spot(kind), (10, 150), drop=False); until(held)
    other = window("other", 1)
    until(held, False)
    point(12, 150); pointer.button(0); away()
    stays(lambda: state()[1], before, .2)
    other.kill(); until(lambda: query("windowCount"), 2)
