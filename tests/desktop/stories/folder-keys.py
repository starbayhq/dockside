# Keyboard selection works independently of pointer hover, including in
# a virtualized view and after returning from a nested folder.
OPTIONS = dict(size=(1140, 620), settings=dict(motion="reduced",
    folders=[dict(path="~/Downloads", sort="name", view="list")]))
records("xdg-open")
for i in range(104): put(f"Downloads/note-{i:03}.txt", "abc")
put("Downloads/sub/nested.txt", "inside")
away(); start()


def opened(): return shows("FolderPopup")
def look(): return shows("QuickLook")


def show(view):
    click(spot("FolderIcon"))
    until(lambda: shows("FolderPopup", view=view))
    text("note-000.txt")


def popup(expr):
    return run("""(() => {
        const overlay = windows().find(o => named(o) === "Overlay")
        const p = overlay.contentItem.children.find(i => i.item && named(i.item) === "FolderPopup").item
        const card = p.children.find(i => i.children.some(c => c.model !== undefined && c.contentY !== undefined))
        const view = card.children.find(c => c.visible && c.contentY !== undefined && c.model !== undefined)
        return """ + expr + "})()")


def selected():
    return popup("""(() => {
        const index = p.rows.indexOf(p.selectedEntry)
        const item = view.itemAtIndex(index)
        if (!item || item.y < view.contentY || item.y + item.height > view.contentY + view.height) return ""
        const mouse = item.children.find(c => c.entry && c.Accessible.selected)
        return mouse && mouse.Accessible.focused ? mouse.Accessible.name : ""
    })()""")


for view in ("list", "grid"):
    run(f'dock.editFolder(0, {{ view: "{view}" }})')
    until(lambda: run("dock.config.folders[0].view"), view)
    show(view)
    # Crossing other rows to reach the button or the text preview must
    # not change the file. Resting on another row still switches to it.
    point(text("note-000.txt"))
    until(lambda: popup("p.selectedEntry?.name"), "note-000.txt")
    click(text("Quick Look")); until(lambda: shows("QuickLook", isText=True))
    assert popup("p.lookEntry.name") == "note-000.txt"
    key("Home"); until(selected, "note-000.txt")
    point(spot("QuickLook")); stays(selected, "note-000.txt", .18)
    point(text("note-002.txt")); text("note-002.txt  ·  3 B")
    assert not popup("p.byKey")
    key("Escape"); until(look, False)
    point(text("note-001.txt")); key("space"); text("note-001.txt  ·  3 B")
    key("Escape"); until(look, False)
    # An unrelated change keeps a scrolled folder at the same spot.
    popup("view.positionViewAtIndex(62, ListView.Beginning)")
    offset = until(lambda: popup("view.contentY"))
    replacement = "changed" if view == "list" else "updated file"
    os.replace(put("changed", replacement), HOME + "/Downloads/note-095.txt")
    until(lambda: popup("p.rows[95].size"), len(replacement))
    assert popup("view.contentY") == offset
    # A pointer visit keeps the parent's scroll position, even when the
    # inner grid has fewer columns. It doesn't turn on keyboard mode.
    popup("view.positionViewAtEnd()")
    text("sub"); offset = popup("view.contentY - view.originY")
    click(text("sub")); text("nested.txt"); key("BackSpace")
    text("sub")
    until(lambda: popup("view.contentY - view.originY"), offset)
    assert popup("!p.byKey && !!view.itemAtIndex(104)")
    popup("view.positionViewAtBeginning()")
    # Even scrolling selected files under an idle pointer mustn't turn
    # keyboard navigation back into hovering.
    point(text("note-000.txt"))
    key("End"); until(selected, "sub")
    if view == "grid":
        # A side bar takes a column away while the last row has focus.
        columns = popup("card.cols")
        run('root.bar = { position: "left", barSize: 72 }')
        until(lambda: popup("card.cols"), columns - 1); until(selected, "sub")
        run("root.bar = null")
        until(lambda: popup("card.cols"), columns); until(selected, "sub")
    key("Return"); text("nested.txt")
    key("Home", "space"); until(look)
    key("BackSpace"); until(lambda: not look()); until(selected, "sub")
    key("Home", "Page_Down"); until(lambda: selected() not in ("", "note-000.txt"))
    key("Page_Up"); until(selected, "note-000.txt")
    key("Down" if view == "list" else "Right", "space")
    until(selected, "note-001.txt"); text("note-001.txt  ·  3 B")
    key("Down" if view == "list" else "Right")
    until(selected, "note-002.txt"); text("note-002.txt  ·  3 B")
    put("Downloads/aaa.txt", "another")
    until(lambda: popup("p.rows.length"), 106)
    assert selected() == "note-002.txt"
    click(text("Quick Look")); until(look, False)
    assert opened()
    # The picked file can be replaced at the same index with the same size.
    key("Home", "Down" if view == "list" else "Right"); until(selected, "note-000.txt")
    os.replace(put("replacement", "new"), HOME + "/Downloads/note-000.txt")
    until(lambda: popup("p.selectedEntry === null"))
    key("Return"); stays(opened, True, .2)
    assert not asked()
    os.remove(HOME + "/Downloads/aaa.txt"); until(lambda: popup("p.rows.length"), 105)
    key("Escape"); until(opened, False)

# A same-size symlink target can change without a preview key or a new name.
os.symlink(put("one.txt", "one"), HOME + "/Downloads/aaa.txt")
show("grid"); key("Home"); until(selected, "aaa.txt")
os.symlink(put("two.txt", "two"), HOME + "/new-link")
os.replace(HOME + "/new-link", HOME + "/Downloads/aaa.txt")
until(lambda: popup("p.selectedEntry === null"))
key("Return"); stays(opened, True, .2)
assert not asked()
key("Escape"); until(opened, False)
os.remove(HOME + "/Downloads/aaa.txt")

# Without a keyboard selection Enter retains its original meaning.
show("grid"); key("Return"); until(opened, False)
directory = f"xdg-open {HOME}/Downloads"
until(asked, [directory])
show("grid"); key("Home", "Right", "Return"); until(opened, False)
file = f"xdg-open {HOME}/Downloads/note-001.txt"
until(asked, [directory, file])
show("grid"); key("End"); until(selected, "sub")
subprocess.run(["wtype", "-M", "ctrl", "-k", "Return", "-m", "ctrl"], check=True)
until(asked, [directory, file, directory]); until(opened, False)

# A fan grows up from a bottom dock and down from a top dock. Files past
# the last blade can be opened in Files, never selected out of sight.
run('dock.setOption("iconSize", 24)')
run('dock.editFolder(0, {view: "fan"})')
for edge, step in (("bottom", "Up"), ("top", "Down")):
    run(f'dock.setOption("position", "{edge}")')
    until(lambda: run("dock.position"), edge)
    show("fan")
    key(step, "space", step); text("note-001.txt  ·  3 B")
    key("End", step); text("note-009.txt  ·  3 B")
    key("Escape", "Escape"); until(opened, False)

# A subfolder at the tip can move beyond the fan while we are inside it.
os.remove(HOME + "/Downloads/note-009.txt")
put("Downloads/note-009.txt/inner.txt", "inside")
show("fan")
key("End", "Return"); text("inner.txt")
put("Downloads/aaa.txt", "new")
key("BackSpace"); until(lambda: shows("FolderPopup", view="fan"))
until(lambda: popup("p.rows.length"), 106)
assert popup("p.selectedEntry === null")
key("Return"); stays(lambda: shows("FolderPopup", view="fan"), True, .2)
key("Escape"); until(opened, False)

# A partial scan forces a grid without changing the files in the list.
os.symlink("missing", HOME + "/Downloads/broken")
show("grid"); key("End", "space"); until(look); until(selected, "sub")
# Refresh the row objects while the same preview remains open.
put("Downloads/zzz.txt", "last")
until(lambda: popup("p.rows.length"), 107)
assert look() and selected() == "sub"
os.remove(HOME + "/Downloads/broken")
until(lambda: shows("FolderPopup", view="fan"))
until(look, False)
assert popup("p.selectedEntry === null")
key("Return"); stays(lambda: shows("FolderPopup", view="fan"), True, .2)
