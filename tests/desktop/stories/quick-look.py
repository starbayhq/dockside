# Quick Look can take the folder's place on a small screen. Scrolling a
# text excerpt must leave the selection and the folder's position alone.
OPTIONS = dict(size=(424, 300), settings=dict(motion="reduced",
    folders=[dict(path="~/Downloads", view="grid", sort="name")]))
records("xdg-open")
put("Downloads/Alpha.txt", "a" * 2400)
for i in range(34): put(f"Downloads/Text-{i:02}.txt", "short")
away(); start()


def preview(expr):
    return run("""(() => {
        const overlay = windows().find(o => named(o) === "Overlay")
        const q = overlay.contentItem.children.find(i => i.item && named(i.item) === "QuickLook")?.item
        if (!q) return null
        const art = q.children.find(i => i.children.some(c => c.contentY !== undefined))
        const page = art.children.find(c => c.contentY !== undefined)
        return """ + expr + "})()")


def ctrl(key):
    subprocess.run(["wtype", "-M", "ctrl", "-k", key, "-m", "ctrl"], check=True)


for edge in ("bottom", "left", "top", "right"):
    run(f'dock.setOption("position", "{edge}")')
    until(lambda: run("dock.position"), edge)
    click(spot("FolderIcon")); text("Alpha.txt")
    key("Home", "space"); until(lambda: shows("QuickLook", isText=True))
    x, y, w, h = rect("QuickLook")
    assert w >= 300 and h >= 200 and x >= 0 and y >= 0
    assert x + w <= pointer.w and y + h <= pointer.h
    assert preview("page.contentHeight > page.height")
    if edge == "bottom":
        point(spot("QuickLook")); pointer.wheel(1)
        until(lambda: preview("page.contentY > 0"))
        ctrl("Home"); until(lambda: preview("page.atYBeginning"))
        ctrl("Page_Down"); until(lambda: preview("page.contentY > 0"))
        ctrl("Page_Up"); until(lambda: preview("page.atYBeginning"))
        ctrl("End"); until(lambda: preview("page.atYEnd"))
        key("Right"); until(lambda: preview("q.excerpt"), "short")
        assert preview("page.atYBeginning")
        key("Left"); until(lambda: preview("q.excerpt?.length"), 2400)
        assert preview("page.atYBeginning")
        # Appending keeps the same passage in sight. Rewriting the
        # beginning of a file resets it, even when its size is unchanged.
        ctrl("Page_Down"); offset = until(lambda: preview("page.contentY"))
        with open(HOME + "/Downloads/Alpha.txt", "a") as f: f.write("more")
        until(lambda: preview("q.excerpt?.endsWith('more')"))
        assert preview("page.contentY") == offset
        put("Downloads/Alpha.txt", "b" * 2404)
        until(lambda: preview("q.excerpt?.startsWith('b')"))
        assert preview("page.atYBeginning")
        key("Right"); until(lambda: preview("q.entry.name"), "Text-00.txt")
    key("End"); text("Text-33.txt  ·  5 B")
    if edge in ("left", "bottom"): click(text("Close"))
    else: key("Escape")
    until(lambda: not shows("QuickLook"))
    text("Text-33.txt")
    key("space"); text("Text-33.txt  ·  5 B")
    if edge == "right":
        # Saving in place doesn't change the directory. The watch must
        # follow the file after an atomic save, too.
        until(lambda: preview("q.excerpt"), "short")
        put("Downloads/Text-33.txt", "first")
        until(lambda: preview("q.excerpt"), "first")
        with open(HOME + "/Downloads/Text-33.txt", "ab") as f: f.truncate(8 * 1024 * 1024 + 1)
        until(lambda: preview("!q.kind && !q.isText"))
        put("Downloads/Text-33.txt", "small")
        until(lambda: preview("q.excerpt"), "small")
        os.replace(put("other", "second"), HOME + "/Downloads/Text-33.txt")
        until(lambda: preview("q.excerpt"), "second")
        put("Downloads/Text-33.txt", "third")
        until(lambda: preview("q.excerpt"), "third")
        key("Return"); stays(lambda: shows("QuickLook"), True, .2)
        put("Downloads/Text-33.txt", "a" * 32767 + "żółć")
        until(lambda: preview("q.excerpt?.length"), 32767)
        ctrl("End"); until(lambda: preview("page.atYEnd"))
        text("Showing the first 32 KiB")
        put("Downloads/Text-33.txt", ""); text("Empty file")
        assert preview("page.atYBeginning && page.atYEnd")
        os.remove(HOME + "/Downloads/Text-33.txt")
        until(lambda: not shows("QuickLook"))
        assert shows("FolderPopup")
        key("Home", "space"); until(lambda: shows("QuickLook", isText=True))
        # Removing the last folder unloads the service behind its thumbs.
        run("dock.editFolder(0, null)")
        until(lambda: run("!dock.files"))
        until(lambda: not shows("QuickLook"))
    else:
        key("space", "Escape")
    until(lambda: not shows("FolderPopup"))
assert not asked()
