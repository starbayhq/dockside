# Let a workspace and the minimized stack take turns on a short dock.
OPTIONS = dict(size=(360, 240), settings=dict(iconSize=36, previews=False, menuButton="hidden",
    pins=[], folders=[], minimizedPreviews=False, motion="reduced"))
config('{ cursor = { no_warps = true }, input = { follow_mouse = 0 } }')
for app_id in ("btop", "htop", "nvim", "test"): window(app_id, 2)
window("foot", 1)
for n in range(5): window(f"m{n}", 1)
goto(1); away(); start()
for n in range(1, 6):
    ipc("minimize"); until(lambda: query("minimizedCount"), n)

until(lambda: shows("MinimizedGroup", folded=True))
assert action("Minimized windows")
until(lambda: shows("MinimizedGroup", folded=False))
pointer.jump(*spot("Digit", text="2"))
until(lambda: len(rects("AppIcon", ws=2)), 4)
assert shows("MinimizedGroup", folded=True)
away(); until(lambda: shows("Section", ws=2, collapsed=True))

# On a shorter edge even the numbers won't all fit when we open a row.
# Keep both apps reachable, then as many numbers as fit, in order.
for n in range(3, 11): window(f"other{n}", n)
goto(1); away()
run('dock.setOption("position", "right")')
until(lambda: run('dock.position === "right" && dock.dockWindows[0].fit.overflow'))
until(lambda: inside("Section"), 10)
pointer.jump(*spot("Digit", text="2"))
until(lambda: len(rects("AppIcon", ws=2)), 1)
assert len(rects("AppIcon", ws=1)) == 1
ids = run("dock.dockWindows[0].fit.ids")
assert 2 <= len(ids) < 10 and ids == [str(n + 1) for n in range(len(ids))], ids
click(app("btop", 2)); until(workspace, 2)
