# Every stack can open without a compressed layout or an overflow button.
# A side dock still needs the longest app/folder name before the first hover.
OPTIONS = dict(size=(1020, 1020), settings=dict(position="right", hover="lift", folders=[dict(path="~/Downloads")]))
put("Downloads/one")
for ws in (1, 2, 3):
    for app_id in ("foot", "btop", "htop"): window(app_id, ws)
goto(1); away(); start()
for scale in (2, 1.5, 1.25):
    set_display(scale)
    until(lambda: run("dock.dockWindows[0].pixelScale"), scale)
    pointer.w, pointer.h = run("[Quickshell.screens[0].width, Quickshell.screens[0].height]")
    sleep(.4)
    # The removed strip should be an exact number of physical pixels,
    # even when the original panel itself had a fractional pixel width.
    left, top, width, height = layers()["dockside"]
    for target in (app("foot"), spot("FolderIcon")):
        pointer.jump(*target)
        until(lambda: shows("NameTip"))
        tx, ty, tw, th = rect("NameTip")
        assert left <= tx and tx + tw <= left + width and 0 <= ty and ty + th <= height
        assert layers()["dockside"] == (left, top, width, height)
        assert run("""(() => {
            const w = dock.dockWindows[0]
            const tip = w.contentItem.children.find(i => named(i) === "NameTip")
            const trimmed = w.gap + tip.overflowWidth - w.panelRoom
            return !w.fit.overflow && trimmed > 0 && Number.isInteger(trimmed * w.pixelScale)
        })()""")
    away(); sleep(.4)
    # A side dock crops the top and bottom of the keyboard menu layer.
    # Going into a submenu and back mustn't move the original card.
    ipc("menu")
    card = rect("OverflowMenu")
    key("Right"); text("Close")
    for kind in ("ContextMenu", "OverflowMenu"):
        x, y, w, h = rect(kind)
        ox, oy, ow, oh = layers()["dockside-overlay"]
        assert oh < pointer.h and (oy * scale).is_integer()
        assert ox <= x and x + w <= ox + ow and oy <= y and y + h <= oy + oh
        if kind == "OverflowMenu": assert (x, y, w, h) == card
        key("Escape")
    until(menu, False)

# A small change to the longest name fits in the same cell. Resizing
# under the pointer on the right can cancel the existing app hover.
pointer.jump(*app("foot"))
until(lambda: shows("NameTip"))
run("dock.settings.change({ folders: [{ path: '~/Downloads', name: 'Downloads!' }] })")
until(lambda: run("dock.config.folders[0].name"), "Downloads!")
sleep(.4)
assert layers()["dockside"] == (left, top, width, height)
assert shows("NameTip")
pointer.jump(*spot("FolderIcon"))
until(lambda: shows("NameTip", text="Downloads!"))
x, y, w, h = rect("NameTip")
assert left <= x and x + w <= left + width
