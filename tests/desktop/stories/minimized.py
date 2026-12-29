# Minimized windows wait on the dock.
OPTIONS = dict(settings=dict(collapse=False))
apps_and_folder()
def tiles(): return len(rects("MinimizedTile"))
goto(3); ipc("minimize"); until(tiles, 1)
assert spaces()["special:minimized"] == ["nvim"] and "3" not in spaces()
goto(1); open_menu(app("foot")); click(text("Minimize")); click(text("Minimize all (2)")); until(tiles, 3)
away(); sleep(1); picture("tiles")
# Holding a stack still opens it on release, even after the hover delay.
pointer.jump(*spot("MinimizedGroup")); pointer.button(1)
stays(lambda: shows("MinimizedGroup", folded=True), True, .7)
pointer.button(0); until(lambda: shows("MinimizedGroup", folded=False))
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
# The pointer may still be over the menu when a shortcut switches the
# workspace. Its original "here" is no longer a valid destination.
goto(1); until(lambda: run("dock.dockWindows[0].monitorWs"), 1)
open_menu(spot("MinimizedTile")); text("Restore to workspace 2")
goto(2); until(menu, False); assert tiles() == 1
away()
def pictures(): return run("(() => { let n = 0; const look = i => { if (named(i) === 'MinimizedTile' && i.picture) n++; Array.from(i.children).forEach(look) }; look(dock.dockWindows[0].contentItem); return n })()")
until(pictures, 1); sleep(.3); picture("with a picture")
run("dock.setOption('minimizedPreviews', false)"); until(pictures, 0)
# Turn previews off after the frame arrives but before the queued copy.
# The old view mustn't grab a picture or interfere with the next request.
run("""(() => {
    let group
    const find = i => { if (named(i) === "MinimizedGroup") group = i; Array.from(i.children).forEach(find) }
    find(dock.dockWindows[0].contentItem)
    const loader = group.children.find(i => named(i) === "Loader")
    const loaded = () => {
        const view = loader.item
        if (!view) return
        loader.itemChanged.disconnect(loaded)
        const stop = () => {
            if (!view.hasContent) return
            view.hasContentChanged.disconnect(stop)
            dock.setOption("minimizedPreviews", false)
        }
        view.hasContentChanged.connect(stop)
        stop()
    }
    loader.itemChanged.connect(loaded)
    dock.setOption("minimizedPreviews", true)
    return true
})()""")
until(lambda: not run("dock.config.minimizedPreviews"))
stays(pictures, 0, .1)
run("dock.setOption('minimizedPreviews', true)"); until(pictures, 1)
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

# A hidden stack can lose several windows in one refresh. One returns
# before Qt can remove the rows. Only that tile should survive the batch.
kept = run("""(() => {
    root.sessionLocked = true
    const tiles = dock.dockWindows[0].minimizedTiles, keep = tiles.at(1)
    tiles.sync([])
    if (tiles.at(1)) return null
    tiles.sync([keep])
    return keep.address
})()""")
assert kept
until(lambda: run("dock.dockWindows[0].minimizedTiles.count"), 1)
assert run("dock.dockWindows[0].minimizedTiles.at(0).address") == kept
run("dock.dockWindows[0].minimizedTiles.sync(dock.minimizedWindows)")
run("root.sessionLocked = false")
until(tiles, 3)
