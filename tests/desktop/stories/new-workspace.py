# A new workspace appears only if a drop reaches the advertised slot.
OPTIONS = dict(settings=dict(collapse=False, motion="reduced"), language="pl")
config('{ input = { follow_mouse = 0 }, cursor = { no_warps = true } }')
window("foot", 1, "Shell"); window("foot", 1, "Logs")
window("htop", 1); editor = window("nvim", 2)
goto(1); away(); start()


def dragging(): return run("dock.dockWindows[0].iconDragging")
def locations(): return {c["title"]: c["workspace"]["id"] for c in clients() if c["class"] == "foot"}


def offer(ws, target):
    assert inside("WorkspaceTarget") == 0
    before = rect("Section", ws=2)
    drag(app("foot", ws), app("nvim", 2), drop=False)
    until(dragging)
    until(lambda: shows("WorkspaceTarget", ws=target))
    assert rect("Section", ws=2) == before
    point(spot("WorkspaceTarget"))
    until(lambda: shows("NameTip", text=f"Nowy pulpit {target}"))


def release():
    pointer.button(0); until(dragging, False); away()
    until(lambda: inside("WorkspaceTarget"), 0)
    until(lambda: run("dock.dockWindows[0].centering === 1"))


offer(1, 3)
picture("new")
release()
until(locations, {"Shell": 3, "Logs": 3})
assert workspace() == 1

# If the number gets used before the drop, don't add the windows to that
# workspace and don't offer a different number under the same pointer.
run('dock.setOption("position", "right")')
until(lambda: run("dock.dockWindows[0].vertical"))
offer(3, 4)
window("btop", 4)
until(lambda: not shows("WorkspaceTarget"))
until(dragging, False)
assert not run("dock.dockWindows[0].newWorkspace")
release()
assert locations() == {"Shell": 3, "Logs": 3}

# The dock reserves the return address of a minimized window too.
window("editor", 7)
until(lambda: focused() == "editor" and run("dock.focusedWindow?.ws") == 7)
ipc("minimize"); until(lambda: run("dock.minimizedWindows[0]?.originWs"), 7)
goto(1); until(lambda: run("dock.activeWs"), 1)
offer(3, 8)
release()
until(locations, {"Shell": 8, "Logs": 8})
assert workspace() == 1

# Losing a cell can slide a different workspace or + under the pointer.
x, y = app("nvim", 2)
drag(app("foot", 8), (x, y), drop=False)
until(lambda: run("dock.dockWindows[0].dropSection?.ws"), 2)
editor.kill()
until(dragging, False)
point(x, y + 1); point(x, y)
release()
stays(locations, {"Shell": 8, "Logs": 8}, .25)
