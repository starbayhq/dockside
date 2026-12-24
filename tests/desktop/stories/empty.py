# Workspaces come with their first app and go with the last.
OPTIONS = dict(settings=dict(pins=["btop"]))
start()
def numbers(): return [s for s in run("dock.dockWindows[0].sections.map(s => s.id)")]
def shown(): return len(rects("Section"))
def lines(): return len(rects("Divider"))
wide = lambda: run("dock.dockWindows[0].bodyItem.width")

# Nothing is open: no numbers, and one line between the kept app and the folder.
assert numbers() == [] and shown() == 0 and lines() == 1
narrow = wide(); picture("nothing")

# The first app brings its workspace, and the dock grows to make room.
nvim = window("nvim", 1); until(numbers, [1]); until(lambda: rects("Section")[0][2] > 50); until(lines, 2)
window("foot", 3); until(numbers, [1, 3])
# On an empty one there is only its number, with nothing behind it.
goto(2); until(numbers, [1, 2, 3]); sleep(.4); picture("on an empty one")
x, y, w, h = rect("Section", ws=2)
assert w < 30, w
assert run("(() => { let c; const look = i => { if (i.ws === 2 && i.highlight) c = i.highlight.color.a; Array.from(i.children).forEach(look) }; look(dock.dockWindows[0].contentItem); return c })()") == 0
goto(1); until(numbers, [1, 3]); until(shown, 2)

# Closing them takes them away again, and quick changes leave none behind.
for ws in (4, 5, 4, 6, 1): goto(ws)
until(numbers, [1, 3]); until(shown, 2)
for p in started[1:]: p.kill()
until(numbers, []); until(shown, 0); until(wide, narrow); assert lines() == 1

# All five can always show.
run("dock.setOption('defaultSpaces', true)"); until(shown, 5); sleep(.3); picture("always five")
# With nothing to show there is no dock.
run("dock.settings.change({ defaultSpaces: false, menuButton: 'hidden', pins: [], folders: [] })")
until(lambda: run("dock.dockWindows[0].bodyItem.visible"), False)
window("foot", 1); until(lambda: run("dock.dockWindows[0].bodyItem.visible")); until(shown, 1)
