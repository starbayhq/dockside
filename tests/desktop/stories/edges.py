# The other edges of the screen: everything opens toward the middle and stays on it.
OPTIONS = dict(settings=dict(position="left", folders=[dict(path="~/Downloads", sort="name")]))
apps_and_folder()
def inside(kind):
    for x, y, w, h in rects(kind): assert x >= 0 and y >= 0 and x + w <= 960.5 and y + h <= 540.5, (kind, x, y, w, h)
    return rects(kind)
for edge in ("left", "right", "top"):
    save(**dict(saved(), position=edge)); until(lambda: run("dock.position"), edge); sleep(.5)
    x, y, w, h = rect("AppsButton")
    assert dict(left=x < 20, right=x + w > 940, top=y < 20)[edge], (edge, x, y, w, h)
    if edge in ("left", "right"):
        # Size for the names ahead of time. Resizing under a stationary
        # pointer can cancel a hover on the right edge.
        away()
        assert run("dock.dockWindows[0].panelRoom < dock.dockWindows[0].tipRoom")
        depth = layers()["dockside"][2]
        targets = {name: app(name) for name in ("foot", "htop")}
        for name in ("foot", "htop", "foot"):
            pointer.jump(*targets[name])
            until(lambda: run("dock.dockWindows[0].hovered?.key"), name)
            tx, ty, tw, th = rect("NameTip")
            left, top, width, height = layers()["dockside"]
            assert width == depth and left <= tx and tx + tw <= left + width
            assert app(name) == targets[name]
        away(); sleep(.5)
        pointer.jump(*spot("Section", ws=2))
        until(lambda: shows("Preview"))
        assert layers()["dockside"][2] == depth
        x, y, w, h = rect("Preview")
        left, top, width, height = layers()["dockside-overlay"]
        assert left <= x and x + w <= left + width and top <= y and y + h <= top + height
        if edge == "left": assert height < pointer.h
        away(); until(lambda: not shows("Preview"))
    open_menu(app("foot")); sleep(.3); picture(edge + "-menu"); assert inside("ContextMenu"); key("Escape"); until(menu, False)
    click(spot("FolderIcon")); text("a.txt"); sleep(.3); picture(edge + "-folder"); assert inside("FolderPopup"); key("Escape")
    until(lambda: run("dock.dockWindows[0].folderOpen"), False)
    point(spot("Section", ws=2)); until(lambda: run("dock.dockWindows[0].previewOpen")); sleep(.3); assert inside("Preview")
    away(); until(lambda: run("dock.dockWindows[0].previewOpen"), False)
# The bar has that edge now, so the dock moves on.
run('root.bar = { position: "top", barSize: 26 }'); until(lambda: run("dock.position"), "bottom")
# Drag the button to a free edge. The preview moves first, the dock on release.
sleep(.4)
drag(spot("AppsButton"), (4, 270), drop=False)
until(lambda: "dockside-move" in layers())
assert run("dock.position") == "bottom" and layers()["dockside-move"][0] == 0
pointer.button(0); until(lambda: saved().get("position"), "left")
until(lambda: "dockside-move" not in layers()); sleep(.4)
drag(spot("AppsButton"), (953, 10)); until(lambda: saved().get("position"), "right")
assert "omarchy-dock-apps" not in layers()
# A new, long app name still gets the full allowance before the hover.
away()
long_name = "org.long-id-for-a-desktop-application-with-a-long-name"
window(long_name, 1)
until(lambda: shows("AppIcon", key=long_name))
until(lambda: run("dock.dockWindows[0].panelRoom === dock.dockWindows[0].tipRoom"))
sleep(.4)
left, _, width, _ = layers()["dockside"]
pointer.jump(*app(long_name))
until(lambda: shows("NameTip", text=long_name))
tx, _, tw, _ = rect("NameTip")
assert left == tx and tx + tw <= left + width
