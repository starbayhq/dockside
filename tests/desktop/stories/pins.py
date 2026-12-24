# Apps kept in the dock.
OPTIONS = dict(settings=dict(pins=["btop", "not.installed", "foot"]))
records("uwsm-app")
apps_and_folder()
def pins(): return run("dock.pins")
def place(i): return spot("DockArt", i)

# One that is not installed stays in the settings and out of sight.
assert pins() == ["btop", "foot"]
open_menu(app("nvim", 3)); click(text("Keep in dock")); until(pins, ["btop", "foot", "nvim"])
until(lambda: saved()["pins"], ["btop", "not.installed", "foot", "nvim"])
away(); sleep(.5); picture("pins")

# A click goes to its app on any workspace, brings a minimized one back, and starts one that is closed.
click(place(0)); until(workspace, 2); assert focused() == "btop"
ipc("minimize"); until(lambda: "2" not in spaces())
goto(3); click(place(0)); until(lambda: spaces().get("3"), ["btop", "nvim"])
open_menu(app("btop", 3)); click(text("Close")); until(lambda: spaces().get("3"), ["nvim"])
until(menu, False); assert asked() == []
click(place(0)); until(asked)
assert len(asked()) == 1 and asked()[0].startswith("uwsm-app ") and "btop" in asked()[0]

# Dragged along the row, and off the dock.
drag(place(0), place(2)); until(pins, ["foot", "nvim", "btop"])
drag(place(1), (place(1)[0], 200)); until(pins, ["foot", "btop"])
until(lambda: saved()["pins"], ["not.installed", "foot", "btop"])
# The menu takes it off too, and the last one leaves nothing behind.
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
