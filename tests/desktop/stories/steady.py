# The dock stays put when what the pointer rests on goes away.
OPTIONS = dict(settings=dict(collapse=False, pins=["nvim"]))
apps_and_folder(); started[-1].kill()
def start_at(): return run("dock.dockWindows[0].bodyStart")
def furthest(act, seconds=.7):
    """How far the dock ever is from where it was, while it changes. It may slide to its new middle."""
    before, most, end = start_at(), 0, None
    act(); end = time.monotonic() + seconds
    while time.monotonic() < end: most = max(most, abs(start_at() - before))
    return most
for motion in ("off", "reduced"):
    run(f"dock.setOption('motion', '{motion}')"); sleep(.4)
    # The last app of a workspace closes under the pointer.
    p = window("nvim", 5); goto(1); point(app("nvim", 5)); sleep(.4)
    far = furthest(p.kill); print(motion, "workspace", far); assert far < 70, far
    away(); sleep(.8)
    # The last kept app leaves the dock.
    run("dock.config.pins.length || dock.togglePin('nvim')"); until(lambda: shows("PinnedRow")); sleep(.5)
    point(spot("DockArt")); sleep(.3)
    far = furthest(lambda: run("dock.togglePin('nvim')")); print(motion, "pin", far); assert far < 70, far
    # Gone while the pointer was away, it leaves nothing behind for when it is back.
    run("dock.togglePin('nvim')"); until(lambda: shows("PinnedRow")); sleep(.5); point(spot("DockArt")); sleep(.2); away(); sleep(.8)
    run("dock.togglePin('nvim')"); sleep(.8)
    folder = spot("FolderIcon"); far = furthest(lambda: point(folder)); print(motion, "back", far); assert far < 5, far
    away(); sleep(.8)

# A kept app opens and closes: its icon trades places with the one at the front, and the dock keeps its size.
def wide(): return run("dock.dockWindows[0].bodyItem.width")
run("dock.config.pins.length || dock.togglePin('nvim')"); goto(1); until(lambda: shows("PinnedRow")); sleep(.8)
def widths(act, seconds=.8):
    act(); end, seen = time.monotonic() + seconds, []
    while time.monotonic() < end: seen.append(wide())
    return seen
before = wide(); opened = []
for what, act in (("opens", lambda: opened.append(window("nvim", 1))), ("closes", lambda: opened[0].kill())):
    seen = widths(act); print(what, before, min(seen), max(seen)); assert max(seen) - min(seen) <= 8 and abs(seen[-1] - before) <= 8, (what, before, seen)
