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

# A picture of each, gone as soon as they are turned off.
goto(2); ipc("minimize"); until(tiles, 1); away()
def pictures(): return run("(() => { let n = 0; const look = i => { if (named(i) === 'MinimizedTile' && i.picture) n++; Array.from(i.children).forEach(look) }; look(dock.dockWindows[0].contentItem); return n })()")
until(pictures, 1); sleep(.3); picture("with a picture")
run("dock.setOption('minimizedPreviews', false)"); until(pictures, 0); run("dock.setOption('minimizedPreviews', true)"); until(pictures, 1)
# Minimized while the dock is away, it gets one when the dock comes out, however long that takes.
run("dock.settings.change({ autohide: 'always' })"); until(lambda: run("dock.dockWindows[0].shown"), False)
goto(1); ipc("minimize"); until(lambda: run("dock.minimizedWindows.length"), 2); sleep(11); assert pictures() == 1
point(480, 538); until(pictures, 2)
# The screen is locked just as one is taken: it is taken after.
run("dock.settings.change({ autohide: 'off' })"); until(lambda: run("dock.dockWindows[0].shown"))
run("""(() => { let g = null; const look = i => { if (named(i) === 'MinimizedGroup') g = i; Array.from(i.children).forEach(look) }
  look(dock.dockWindows[0].contentItem)
  const lock = () => { if (g.subject) { g.subjectChanged.disconnect(lock); root.sessionLocked = true } }
  g.subjectChanged.connect(lock); return true })()""")
window("foot", 1); ipc("minimize"); until(lambda: run("root.sessionLocked")); sleep(1); assert pictures() == 2
run("root.sessionLocked = false"); until(pictures, 3)
