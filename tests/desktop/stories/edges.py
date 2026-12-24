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
    open_menu(app("foot")); sleep(.3); picture(edge + "-menu"); assert inside("ContextMenu"); key("Escape"); until(menu, False)
    click(spot("FolderIcon")); text("a.txt"); sleep(.3); picture(edge + "-folder"); assert inside("FolderPopup"); key("Escape")
    until(lambda: run("dock.dockWindows[0].folderOpen"), False)
    point(spot("Section", ws=2)); until(lambda: run("dock.dockWindows[0].previewOpen")); sleep(.3); assert inside("Preview")
    away(); until(lambda: run("dock.dockWindows[0].previewOpen"), False)
# The bar has that edge now, so the dock moves on.
run('root.bar = { position: "top", barSize: 26 }'); until(lambda: run("dock.position"), "bottom")
