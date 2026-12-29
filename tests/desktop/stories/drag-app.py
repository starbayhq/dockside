# A drag belongs to the windows picked up, even while their app changes.
OPTIONS = dict(settings=dict(collapse=False, motion="reduced"))
config('{ input = { follow_mouse = 0 }, cursor = { no_warps = true } }')
window("foot", 1, "Shell")
logs = window("foot", 1, "Logs")
window("htop", 1)
# Visiting and moving to an existing workspace also work beyond the
# two-digit range of the whole-workspace reorder operation.
window("nvim", 100)
goto(1); away(); start()


def locations():
    return {c["title"]: c["workspace"]["id"] for c in clients() if c["class"] == "foot"}


def dragging(): return run("dock.dockWindows[0].iconDragging")


# A second press on the original icon must not lose the release either.
for target in (app("foot"), spot("AppsButton"), spot("FolderIcon")):
    x, y = target
    drag(target, (x + 10, y), drop=False)
    until(lambda: run("dock.dockWindows[0].dragging"))
    pointer.button(1, 0x111); pointer.button(0, 0x111)
    stays(lambda: run("dock.dockWindows[0].dragging"), True, .12)
    pointer.button(0)
    until(lambda: not run("dock.dockWindows[0].dragging"))
    assert not menu()

x, y = app("nvim", 100)
drag(app("foot"), (x, y), drop=False)
until(lambda: run("dock.dockWindows[0].dropSection?.ws"), 100)
# A second button over another icon can't steal the drag or open its menu.
for button in (0x111, 0x112):
    pointer.button(1, button); pointer.button(0, button)
    stays(dragging, True, .15)
    assert not menu()

window("foot", 1, "New")
until(lambda: query("windowCount"), 5)
logs.kill(); until(lambda: query("windowCount"), 4)
assert dragging() and locations() == {"Shell": 1, "New": 1}
point(x + 2, y); point(x, y); pointer.button(0)
until(dragging, False)
until(locations, {"Shell": 100, "New": 1})
