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
until(lambda: run("dock.dockWindows[0].exclusiveZone"), 0)
assert not run("dock.dockShown")
window("foot", 1); until(lambda: run("dock.dockWindows[0].bodyItem.visible")); until(shown, 1)
until(lambda: run("dock.dockWindows[0].exclusiveZone > 0"))

# The same with animations, which let a workspace shrink away before it goes: nothing stays behind, whatever goes together.
run("dock.settings.change({ motion: 'reduced', menuButton: 'grid', pins: ['btop'], folders: [{ path: '~/Downloads' }] })")
until(numbers, [1]); goto(3); until(numbers, [1, 3]); sleep(.3)
def tidy(sections): return [inside("Section"), run("dock.dockWindows[0].bodyItem.width === dock.dockWindows[0].fit.width")] == [sections, True]
until(lambda: tidy(2)); started[-1].kill(); until(numbers, []); until(lambda: tidy(0)); assert lines() == 1
run("dock.setOption('defaultSpaces', true)"); until(numbers, [1, 2, 3, 4, 5]); until(lambda: tidy(5))
run("dock.setOption('defaultSpaces', false)"); until(numbers, []); until(lambda: tidy(0))
# Turned off again on the way in, or on the way out.
for on in (True, False, True, False): run(f"dock.setOption('defaultSpaces', {str(on).lower()})"); sleep(.04)
until(lambda: tidy(0)); assert lines() == 1

# Removing the last button also dismisses its menu and releases the
# edge reveal. Adding it back must not revive the old interaction.
away()
run("dock.settings.change({ pins: [], folders: [], autohide: 'always' })")
until(lambda: not run("dock.dockShown"))
point(480, 538); until(lambda: run("dock.dockShown"))
open_menu(spot("AppsButton")); away()
run('dock.setOption("menuButton", "hidden")')
until(lambda: run("!dock.dockWindows[0].hasItems && !dock.dockWindows[0].overlayWanted"))
assert not menu()
run('dock.setOption("menuButton", "grid")')
until(lambda: run("dock.dockWindows[0].hasItems"))
assert not run("dock.dockShown")
ipc("menu"); until(lambda: shows("OverflowMenu"))
key("Escape"); until(menu, False)
