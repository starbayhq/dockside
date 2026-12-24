# Minimized windows wait on the dock.
OPTIONS = dict(settings=dict(collapse=False))
apps_and_folder()
def tiles(): return len(rects("MinimizedTile"))
goto(3); ipc("minimize"); until(tiles, 1)
assert spaces()["special:minimized"] == ["nvim"] and "3" not in spaces()
goto(1); open_menu(app("foot")); click(text("Minimize")); click(text("Minimize all (2)")); until(tiles, 3)
away(); sleep(1); picture("tiles")
# They lie in a stack, which opens under the pointer.
def tile(app):
    away(); sleep(.3); point(spot("MinimizedGroup")); sleep(.4)
    return spot("MinimizedTile", app=app)
# A click brings one here, the menu back to where it was.
click(tile("nvim")); until(lambda: spaces().get("1"), ["htop", "nvim"]); until(tiles, 2)
goto(2); open_menu(tile("foot"))
text("Restore here"); click(text("Restore to workspace 1")); until(lambda: spaces().get("1"), ["foot", "htop", "nvim"])
open_menu(tile("foot")); click(text("Close")); until(tiles, 0)
assert spaces() == {"1": ["foot", "htop", "nvim"], "2": ["btop"]}
