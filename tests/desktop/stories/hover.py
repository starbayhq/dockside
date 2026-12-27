# Transfer the zoom between neighboring icons, then reverse a fold
# while the last icon is shrinking. Check the rendered artwork itself.
OPTIONS = dict(size=(1200, 900), settings=dict(hover="scale", motion="theme", position="right",
                                              folders=[dict(path="~/Downloads", display="stack")]))
config('{ animations = { enabled = true }, input = { follow_mouse = 0 } }')
put("Downloads/one.txt", "one")
clients_by_color = {}
for color in ("red", "blue"):
    put(f".local/state/omarchy/current/icons/{color}.svg",
        '<svg xmlns="http://www.w3.org/2000/svg" width="40" height="40">'
        f'<rect width="40" height="40" fill="{color}"/></svg>')
    clients_by_color[color] = window(color, 1)
window("foot", 2); window("htop", 2)
goto(1); away(); start()
until(lambda: run("dock.animates"))
panel = "dock.dockWindows[0]"
red, blue = app("red"), app("blue")
red_name, blue_name = run('[dock.nameFor("red"), dock.nameFor("blue")]')
crop = "%d,%d %dx%d" % rect("Section", ws=1)


def areas():
    data = subprocess.run(["grim", "-g", crop, "-t", "ppm", "-"], check=True,
                          capture_output=True).stdout.split(b"\n255\n", 1)[1]
    colors = [r - b for r, b in zip(data[::3], data[2::3])]
    return sum(c > 180 for c in colors), sum(c < -180 for c in colors)


rest = until(lambda: min(sizes := areas()) > 300 and sizes)
shadow = rect("Shadow")
pointer.jump(*red); sleep(.25)
assert run(f"!!{panel}.hoverRow")
assert rect("Shadow") == shadow
# The unvisited blue icon stays in the card and remains visible.
assert run(f"{panel}.artLayer.children.length") == 1
assert shows("NameTip", text=red_name)
first, second = areas()
assert first > 1.2 * rest[0] and abs(second - rest[1]) < .05 * rest[1]
run("root.frames = []")
pointer.jump(*blue); sleep(.04)
pointer.jump(*red); sleep(.04)
pointer.jump(*blue); sleep(.25)
assert run("root.frames.length") > 3
run("root.frames = null")
first, second = areas()
assert abs(first - rest[0]) < .05 * rest[0] and second > 1.2 * rest[1]
assert run(f"{panel}.artLayer.children.length") == 2
assert shows("NameTip", text=blue_name)
assert app("red") == red and app("blue") == blue

pointer.jump(40, 40)
until(lambda: not shows("NameTip"))
assert run(f"{panel}.artLayer.children.length") == 0
assert rect("Shadow") == shadow
pointer.jump(*blue)
until(lambda: shows("NameTip", text=blue_name))
assert run(f"{panel}.artLayer.children.length") == 1
pointer.jump(40, 40)
until(lambda: not shows("NameTip"))
goto(2)
until(lambda: shows("AppIcon", ws=2) and shows("AppIcon", ws=1))
goto(1)
until(lambda: shows("Section", ws=1, active=True) and not shows("AppIcon", ws=2))
assert app("red") == red and app("blue") == blue
assert all(abs(now - was) < .05 * was for now, was in zip(areas(), rest))
click(red); until(focused, "red")

# Jump from a fully lifted folder into the row. The source must include
# the outgoing thumbnail's outer edge while the folder is lowering.
away()
run('dock.setOption("density", "dense")')
run('dock.setOption("iconSize", 64)')
run('dock.setOption("hover", "lift")')
until(lambda: run(f"{panel}.iconSize"), 64)
sleep(.4)
red = app("red")
pointer.jump(*spot("FolderIcon")); sleep(.25)
left = rect("FileThumb", onDock=True)[0] - layers()["dockside"][0]
pointer.jump(*red)
until(lambda: run(f"!!{panel}.hoverRow"))
assert run(f"{panel}.contentItem.children.find(i => i.sourceItem === {panel}.bodyItem).x") <= left

# A departing cell must finish shrinking in the grid. Its artwork
# must disappear before the remaining app goes back above the card.
clients_by_color["blue"].kill()
until(lambda: not shows("AppIcon", key="blue"))
until(lambda: run(f"!!{panel}.hoverRow"))
assert run(f"{panel}.artLayer.children.length") == 1

# A theme can set the body font independently of the caption height.
# Enlarging the text must let it extend outside the cached rectangle.
tip = f'{panel}.contentItem.children.find(i => named(i) === "NameTip")'
assert run(f"{tip}.layer.enabled")
run(f"{tip}.children.find(i => i.visible && i.text !== undefined).font.pixelSize = 40")
until(lambda: not run(f"{tip}.layer.enabled"))
assert shows("NameTip", text=red_name)
