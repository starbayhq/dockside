# Apps kept in the dock. One is at the front only while it isn't open: then it shows with its windows.
OPTIONS = dict(settings=dict(pins=["btop", "not.installed", "foot"]))
records("uwsm-app")
apps_and_folder()
_, *foots, htop, btop, nvim = started
def pins(): return run("dock.pins")
def front(): return run("dock.dockWindows[0].pins")
def place(i): return spot("DockArt", i)
def drawn(): return len(rects("DockArt")) - len(rects("FolderIcon"))
def fits(): return run("dock.dockWindows[0].bodyItem.width === dock.dockWindows[0].fit.width")

# One that is not installed stays in the settings and out of sight, and open ones are on their workspaces.
assert pins() == ["btop", "foot"] and front() == [] and not shows("PinnedRow")
open_menu(app("nvim", 3)); click(text("Keep in dock")); until(pins, ["btop", "foot", "nvim"])
until(lambda: saved()["pins"], ["btop", "not.installed", "foot", "nvim"])
away(); sleep(.5); assert front() == [] and drawn() == 0 and fits(); picture("open")

# Closed, each has its place at the front, in the order of the settings. A click starts it, and once it is open it leaves the front.
nvim.kill(); until(front, ["nvim"]); until(drawn, 1); assert not shows("AppIcon", key="nvim") and fits()
for p in foots: p.kill()
until(front, ["foot", "nvim"]); until(drawn, 2); away(); sleep(.5); picture("closed")
click(place(1)); until(asked); away()
assert len(asked()) == 1 and asked()[0].startswith("uwsm-app ") and "nvim" in asked()[0] and front() == ["foot", "nvim"]
assert shows("LaunchDot", launching=True)
nvim = window("nvim", 4); until(front, ["foot"]); until(drawn, 1); assert len(rects("AppIcon", key="nvim")) == 1
assert not shows("LaunchDot", launching=True)

# Minimized, it is among the minimized ones, and back at the front when it is closed there.
goto(2); ipc("minimize"); until(lambda: shows("MinimizedTile", app="btop")); assert front() == ["foot"]
open_menu(spot("MinimizedTile", app="btop")); click(text("Close")); until(front, ["btop", "foot"]); until(drawn, 2)

# Its menu closes when the app opens meanwhile, and lists the way to take it off when it is on its workspace.
away(); open_menu(place(1)); text("Open"); foot = window("foot", 1); until(menu, False); until(front, ["btop"])
# The pin is still shrinking as the new window grows into its row.
# Wait for the row to recenter before aiming the next right click.
away()
until(lambda: fits() and run("dock.dockWindows[0].centering === 1") and not shows("Section", ws=1, changing=True))
open_menu(app("foot")); text("Keep in dock"); key("Escape"); until(menu, False); foot.kill()

# Dragged along the row, past one that is open, and off the dock.
until(front, ["btop", "foot"]); away(); sleep(.4); drag(place(0), place(1)); until(pins, ["foot", "btop", "nvim"])
nvim.kill(); until(front, ["foot", "btop", "nvim"]); btop = window("btop", 2); until(front, ["foot", "nvim"]); until(drawn, 2)
away(); sleep(.4); drag(place(1), place(0)); until(pins, ["nvim", "foot", "btop"]); until(front, ["nvim", "foot"])
away(); sleep(.4); drag(place(0), place(1)); until(pins, ["foot", "nvim", "btop"])
away(); sleep(.4); drag(place(1), (place(1)[0], 200)); until(pins, ["foot", "btop"])
until(lambda: saved()["pins"], ["not.installed", "foot", "btop"])
# One opens while another is dragged past it: that one goes after the last that is left, and is never lost.
def keep(*names): run("dock.settings.change({ pins: %s })" % json.dumps(names))
dragging = lambda: run("dock.dockWindows[0].dragging")
def let_go():
    # A window that opened has the pointer, until it moves.
    x, y = run("[dock.dockWindows[0].dragAt.x, dock.dockWindows[0].dragAt.y]"); y += layers()["dockside"][1]
    pointer.button(0); point(x - 2, y); point(x, y); until(dragging, False)
btop.kill(); keep("foot", "btop", "nvim"); until(drawn, 3); away(); sleep(.4)
drag(place(0), place(2), drop=False); until(dragging); btop = window("btop", 2); until(front, ["foot", "nvim"])
let_go(); until(pins, ["btop", "nvim", "foot"]); until(lambda: saved()["pins"], pins()); until(drawn, 2)
# One closes, and its return leaves no room for the one that is dragged: all have their place after.
away(); sleep(.4); drag(place(1), place(0), drop=False); until(dragging); btop.kill()
until(front, pins()); let_go(); until(drawn, 3); assert fits() and len(pins()) == 3
keep("not.installed", "foot", "btop"); away(); sleep(.4)
# The menu takes it off too, and the last one leaves nothing behind.
until(front, ["foot", "btop"]); until(drawn, 2)
for name in ("foot", "btop"):
    away(); open_menu(place(0)); click(text("Keep in dock")); until(lambda: name in pins(), False)
until(lambda: saved()["pins"], ["not.installed"]); assert not shows("PinnedRow")

# It holds so many, and says so instead of taking one more. Ones that aren't installed don't count.
records("omarchy-notification-send")
os.remove(HOME + "/asked")
names = json.loads(run("JSON.stringify(Array.from(DesktopEntries.applications.values).map(a => a.id).filter(id => id !== 'nvim').slice(0, 24))"))
save(autohide="off", onboardingSeen=True, pins=["not.installed", *names[:23]]); until(lambda: len(pins()), 23)
run("dock.togglePin('nvim')"); until(lambda: len(pins()), 24); assert asked() == []
until(lambda: "nvim" in saved()["pins"])
run(f"dock.togglePin('{names[23]}')"); until(asked); assert "24" in asked()[0]
sleep(.4); assert len(pins()) == 24 and len(saved()["pins"]) == 25 and names[23] not in saved()["pins"]
