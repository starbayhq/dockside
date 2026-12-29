# A delayed reply from Hatchway mustn't take the keyboard from a newer action.
OPTIONS = dict(size=(1280, 720), settings=dict(folders=[dict(path="~/Downloads")]))
put("Downloads/one.txt")
put("bin/omarchy-shell", "#!/bin/sh\nexit 1\n", 0o755)
window("foot", 1); away(); start()


def grid(): return "omarchy-dock-apps" in layers()
def settings(): return "dockside-settings" in layers()
def probes(): return asked().count("omarchy-shell hatchway toggle")
def pending():
    before = probes()
    ipc("apps"); until(probes, before + 1)


# Closing the open grid makes no new request, even with the button hidden.
run('dock.setOption("menuButton", "hidden")')
ipc("apps"); until(grid)
records("omarchy-shell", 'if [ "$1" = hatchway ]; then sleep .6; fi; exit 1')
ipc("apps"); until(grid, False)
assert probes() == 0
pending(); ipc("apps")
stays(grid, False, .8)

# A delayed fallback mustn't steal the drag or its Escape key.
source = spot("FolderIcon")
pending(); pointer.jump(*source); pointer.button(1); pointer.move(450, 150)
until(lambda: run("dock.dockWindows[0].iconDragging"))
stays(grid, False, .8)
key("Escape"); until(lambda: not run("dock.dockWindows[0].dragging"))
pointer.button(0); away()
assert run("dock.config.folders[0].path") == "~/Downloads"

pending(); open_menu(app("foot"))
stays(menu, True, .8); assert not grid()
key("Escape"); until(menu, False)
pending(); click(spot("FolderIcon"))
until(lambda: shows("FolderPopup"))
stays(grid, False, .8); key("Escape"); until(lambda: not shows("FolderPopup"))
pending(); ipc("settingsPage", "icons"); until(settings)
# Discard the empty folder overlay now. Unmapping it two seconds later
# can leave Settings visible while sending keystrokes to another window.
until(lambda: run('windows().every(w => named(w) !== "Overlay")'), seconds=.6)
stays(grid, False, .8); key("Down"); text("Dock position")
pending(); ipc("settingsPage", "icons"); text("Icon size")
stays(grid, False, .8); key("Escape"); until(settings, False)

# Settings also takes over cleanly when the grid is already there.
put("bin/omarchy-shell", "#!/bin/sh\nexit 1\n", 0o755)
open_menu(app("foot"))
ipc("apps"); until(grid); until(menu, False)
ipc("settingsPage", "icons"); until(settings); until(grid, False)
key("Down"); text("Dock position"); key("Escape"); until(settings, False)
