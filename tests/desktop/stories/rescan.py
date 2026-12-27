# A full folder can update in place. A press belongs to the original
# file, even when another file briefly takes its place and moves back.
OPTIONS = dict(settings=dict(folders=[dict(path="~/Downloads", display="stack", sort="name", view="grid")]))
records("xdg-open")
put("Downloads/a.txt", "first")
last = put("Downloads/z.txt", "last")
first = HOME + "/Downloads/0.txt"
for i in range(150): put(f"Downloads/file-{i}.txt")
if shutil.which("vipsthumbnail"): shutil.copy(TREE + "/preview.webp", HOME + "/Downloads/b.webp")
start()

for view in ("grid", "list"):
    if view == "list":
        until(lambda: "dockside-overlay" not in layers())
        run("dock.editFolder(0, { view: 'list' })")
        until(lambda: run("dock.config.folders[0].view"), view)
    until(lambda: run("dock.dockWindows[0].folderIcon(0).entries.length"), 3)
    click(spot("FolderIcon")); until(lambda: shows("FolderPopup", view=view))
    point(text("a.txt")); sleep(.2)
    card = rect("FolderPopup")
    x, y, w, h = card
    left, top, width, height = layers()["dockside-overlay"]
    assert width < pointer.w and left <= x and x + w <= left + width
    assert top <= y and y + h <= top + height
    if shutil.which("vipsthumbnail"):
        until(lambda: shows("FileThumb", pictured=True, onDock=False))
    pointer.button(1)
    os.rename(last, first); text("0.txt")
    os.rename(first, last); until(lambda: not shows("", text="0.txt"))
    pointer.button(0); sleep(.2)
    assert asked() == [] and shows("FolderPopup", view=view)
    # Space must still find the current entry under a stationary pointer.
    key("space"); text("a.txt  ·  5 B")
    assert rect("FolderPopup") == card and layers()["dockside-overlay"][2] == pointer.w
    key("Escape"); until(lambda: not shows("QuickLook"))
    key("Escape"); until(lambda: not shows("FolderPopup"))
