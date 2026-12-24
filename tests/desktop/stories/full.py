# More than fits: the rest is in the » list.
OPTIONS = dict(size=(640, 400), settings=dict(collapse=False, folders=[dict(path="~/Downloads")]))
for ws in range(1, 6):
    for name in ("foot", "htop", "btop", "nvim"): window(name, ws, f"{name} {ws}")
goto(1); start(); sleep(.3)
x, y, w, h = layers()["dockside"]; assert x >= 0 and x + w <= 640
picture("full")
def items(): return run('dock.dockWindows[0].sections.map(s => s.items.length)')
assert items() == [4] * 5
# With more apps still, it ends at the edge of the screen, and » has the rest.
for i in range(14): window(f"app{i}", 1)
sleep(.5); picture("fuller")
x, y, w, h = layers()["dockside"]; assert x >= 0 and x + w <= 640
until(lambda: run("!!dock.dockWindows[0].fit.overflow"))
click(text("»")); until(lambda: shows("OverflowMenu")); sleep(.3); picture("list")
x, y, w, h = rect("OverflowMenu"); assert x >= 0 and y >= 0 and x + w <= 640 and y + h <= 400
# By keys to the last app, which gets the focus.
key("Down", "Up", "Return"); until(lambda: shows("OverflowMenu"), False)
