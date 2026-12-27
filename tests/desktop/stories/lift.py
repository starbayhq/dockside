# Pins and folders lift inward while their hit targets stay in the row.
OPTIONS = dict(settings=dict(autohide="off", motion="theme", hover="lift", pins=["btop"],
                             folders=[dict(path="~/Downloads", display="icon")]))
config('{ animations = { enabled = true }, input = { follow_mouse = 0 } }')
put("Downloads/first.txt", "one")
away(); start()
until(lambda: run("dock.animates"))
until(lambda: len(rects("DockArt")), 2)


def pictures():
    return {(x + w / 2, y + h / 2) for x, y, w, h in rects("SmoothIcon")}


for edge in ("bottom", "right"):
    run(f'dock.setOption("position", "{edge}")')
    until(lambda: run("dock.position"), edge); sleep(.5)
    dx, dy = run("((w) => [w.inwardX, w.inwardY].map(v => v * Math.round(w.iconSize * .18)))(dock.dockWindows[0])")
    for i in range(2):
        target = spot("DockArt", i)
        assert target in pictures()
        run("root.frames = []")
        pointer.jump(*target); sleep(.25)
        assert shows("DockArt", hover="lift") and run("root.frames.length") >= 3
        run("root.frames = null")
        assert (target[0] + dx, target[1] + dy) in pictures()
        assert spot("DockArt", i) == target
        # Re-enter while lowering, then leave before the lift finishes.
        pointer.jump(40, 40); sleep(.05)
        pointer.jump(*target); sleep(.05)
        pointer.jump(40, 40); sleep(.25)
        assert target in pictures() and not shows("DockArt", hover="lift")

# The card and app badge travel together. An interrupted lift must
# leave the snapshot and the tile's original click target intact.
window("foot", 1, "Lifted")
until(focused, "Lifted")
sleep(.5)  # Let the terminal finish resizing before taking its still.
ipc("minimize")
until(lambda: shows("MinimizedTile", pictured=True))
for edge in ("bottom", "right"):
    run(f'dock.setOption("position", "{edge}")')
    until(lambda: run("dock.position"), edge); sleep(.5)
    target = spot("MinimizedTile")
    rest = rect("Image", cache=False)
    dx, dy = run("((w) => [w.inwardX, w.inwardY].map(v => v * Math.round(w.iconSize * .18)))(dock.dockWindows[0])")
    run("root.frames = []")
    pointer.jump(*target); sleep(.25)
    assert run("root.frames.length") >= 3
    run("root.frames = null")
    raised = rect("Image", cache=False)
    assert raised == (rest[0] + dx, rest[1] + dy, *rest[2:])
    assert spot("MinimizedTile") == target
    pointer.jump(40, 40); sleep(.05)
    pointer.jump(*target); sleep(.05)
    pointer.jump(40, 40); sleep(.25)
    assert rect("Image", cache=False) == rest
click(spot("MinimizedTile"))
until(focused, "Lifted")
