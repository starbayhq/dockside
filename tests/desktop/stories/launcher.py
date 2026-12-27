# The real Omarchy grid, without Hatchway. Launches only record their arguments.
OPTIONS = dict(size=(1280, 720), settings=dict(pins=["nvim"], folders=[]))
records("uwsm-app")
put("bin/omarchy-shell", "#!/bin/sh\nexit 1\n", 0o755)
put(".local/share/applications/dock-test.desktop",
    "[Desktop Entry]\nType=Application\nName=Docktest\nExec=true\nIcon=utilities-terminal\n")
window("foot", 1)
start()
def grid(): return "omarchy-dock-apps" in layers()
def pins(): return run("dock.pins")
def search():
    until(grid); sleep(.3)
    type_in("docktest")
    return text("Docktest")

# A right click can keep the app or remove it without touching Omarchy's list.
click(spot("AppsButton"))
icon = search()
rclick(icon); click(text("Keep in Dock")); until(pins, ["nvim", "dock-test"])
rclick(icon); click(text("Remove from Dock")); until(pins, ["nvim"])
drag(icon, (640, 360)); until(grid, False); assert pins() == ["nvim"]

# Dropping before the first icon, then doing the same on a hidden vertical dock.
ipc("apps"); icon = search()
drag(icon, spot("AppsButton")); until(grid, False)
until(pins, ["dock-test", "nvim"])
run("dock.settings.change({ position: 'left', autohide: 'always' })")
until(lambda: run("dock.dockWindows[0].shown"), False)
ipc("apps"); icon = search()
drag(icon, (10, 425), drop=False)
until(lambda: run("dock.dockWindows[0].gridSlot"), 2)
pointer.button(0); until(grid, False)
until(lambda: saved().get("pins"), ["nvim", "dock-test"])
assert asked() == []

# Launching from the grid still works, as does middle-click on either kind of app.
ipc("apps"); search(); key("Return"); until(grid, False)
until(lambda: len(asked()), 1); assert asked()[0].endswith("dock-test.desktop")
run("dock.setOption('autohide', 'off')"); sleep(.4)
pointer.click(*app("foot"), code=0x112)
pointer.click(*spot("DockArt", 1), code=0x112)
until(lambda: len(asked()), 3)
assert [line.split()[-1] for line in asked()[1:]] == ["foot.desktop", "dock-test.desktop"]
# A second launch of the same app still has just one pending dot. The new
# terminal clears its own, leaving the other app's first launch in progress.
def dots(): return len(rects("LaunchDot", launching=True))
until(dots, 2)
window("foot", 1, "Another"); until(dots, 1)
assert run("!dock.isLaunching('foot') && dock.isLaunching('dock-test')")

# Closing the grid on a lock also releases the keyboard. A cancelled
# Hatchway request must not reopen the grid on a quick unlock.
ipc("apps"); until(grid)
run("root.sessionLocked = true"); until(grid, False)
run("root.sessionLocked = false")
assert not run("dock.isLaunching('dock-test')")
records("omarchy-shell", "sleep .4; exit 1")
ipc("apps"); until(lambda: len(asked()), 4)
run("root.sessionLocked = true"); run("root.sessionLocked = false")
stays(grid, False)

# With Hatchway installed there is just one launcher.
records("omarchy-shell")
ipc("apps"); until(lambda: len(asked()), 5)
assert asked()[-1] == "omarchy-shell hatchway toggle"
stays(grid, False)
