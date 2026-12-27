# More than fits: the rest is in the » list.
OPTIONS = dict(size=(640, 400), settings=dict(collapse=False, folders=[dict(path="~/Downloads", display="stack")]))
put("Downloads/note.txt")
for ws in range(1, 6):
    for name in ("foot", "htop", "btop", "nvim"): window(name, ws, f"{name} {ws}")
goto(1); start(); sleep(.3)
x, y, w, h = layers()["dockside"]; assert x >= 0 and x + w <= 640
picture("full")
def items(): return run('dock.dockWindows[0].sections.map(s => s.items.length)')
assert items() == [4] * 5
# With more apps still, it ends at the edge of the screen, and » has the rest.
extras = [window(f"app{i}", 1) for i in range(14)]
sleep(.5); picture("fuller")
x, y, w, h = layers()["dockside"]; assert x >= 0 and x + w <= 640
until(lambda: run("!!dock.dockWindows[0].fit.overflow"))
# Only the fitted prefix needs delegates. The list behind » still
# has every app, including ones that have never had a delegate.
def fitted():
    return run("""(() => {
        const w = dock.dockWindows[0]
        return [].concat(...w.sections.map(s => s.items.slice(0, w.fit.rows[s.id]?.count || 0).map(i => i.key)))
    })()""")
assert items() == [18, 4, 4, 4, 4]
assert 0 < len(fitted()) < sum(items())
until(lambda: inside("AppIcon"), len(fitted()))
# A stack in the overflow list is idle until opened, and goes idle again on close.
icon = "dock.dockWindows[0].folderIcon(0)"
assert run("dock.dockWindows[0].fit.folders === 0")
def idle(): return run(icon + ".listing === null")
until(idle)
run(f"dock.dockWindows[0].toggleFolder({icon})")
text("note.txt")
key("Escape"); until(idle)
click(text("»")); until(lambda: shows("OverflowMenu")); sleep(.3); picture("list")
assert run("""(() => {
    const list = windows().find(o => named(o) === "Overlay").contentItem.children
        .find(i => i.item && named(i.item) === "OverflowMenu").item
    return list.rows.filter(e => e.kind === "app").length
})()""") == sum(items()) - len(fitted())
x, y, w, h = rect("OverflowMenu"); assert x >= 0 and y >= 0 and x + w <= 640 and y + h <= 400
# By keys to the last app, which gets the focus.
key("Down", "Up", "Return"); until(lambda: shows("OverflowMenu"), False)

# On a side edge the overflow label still fits, with the panel already
# sized before the pointer enters it.
away()
run('dock.setOption("position", "right")')
until(lambda: run('dock.position === "right" && dock.dockWindows[0].fit.overflow'))
sleep(.4)
before = layers()["dockside"]
pointer.jump(*text("»"))
until(lambda: shows("NameTip", text=run('dock.t("overflow.more")')))
x, y, width, height = rect("NameTip")
assert before == layers()["dockside"] and before[0] <= x and x + width <= before[0] + before[2]

# The shorter edge cuts through the active row. Remove a visible app
# and click the next one, which previously had no delegate.
away(); goto(1); sleep(.5)
was = fitted()
assert not all(f"app{i}" in was for i in range(len(extras)))
index = next(i for i in range(len(extras)) if f"app{i}" in was)
extras[index].kill()
until(lambda: query("windowCount"), 33)
added = until(lambda: {key for key in fitted() if key.startswith("app") and key not in was})
until(lambda: inside("AppIcon"), len(fitted()))
name = next(iter(added))
click(app(name)); until(focused, name)

# Turning back restores the rest without recreating the closed app.
away()
run('dock.setOption("position", "bottom")')
until(lambda: run('dock.position === "bottom"'))
until(lambda: len(fitted()) > len(was))
until(lambda: inside("AppIcon"), len(fitted()))
assert f"app{index}" not in fitted()
