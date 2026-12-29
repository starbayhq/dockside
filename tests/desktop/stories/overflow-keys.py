# A keyboard trip from » to a window's menu, then back to the same row.
OPTIONS = dict(size=(484, 340), settings=dict(collapse=False, motion="reduced",
    folders=[dict(path="~/Downloads", name="My Downloads")]))
config('{ cursor = { no_warps = true }, input = { follow_mouse = 0 } }')
put("Downloads/one.txt")
apps = [window(f"x{i:02}", 1) for i in range(23)]
window("foot", 1, "Shell"); window("foot", 1, "Logs")
away(); start()


def selection():
    return run("""(() => {
        const overlay = windows().find(o => named(o) === "Overlay")
        const menu = overlay?.contentItem.children.find(i => i.item && named(i.item) === "OverflowMenu")?.item
        if (!menu?.visible) return null
        const list = menu.children.find(c => c.currentIndex !== undefined), row = list.currentItem
        if (!row?.Accessible.focused || row.y < list.contentY || row.y + row.height > list.contentY + list.height) return null
        const y = row.y - list.contentY
        if (menu.children.some(i => named(i) === "Fade" && i.visible
            && i.height > (i.atTop ? y : list.height - y - row.height))) return null
        return [list.currentIndex, row.Accessible.name, list.contentY]
    })()""")


def checked():
    return run("""(() => {
        const overlay = windows().find(o => named(o) === "Overlay")
        const menu = overlay.contentItem.children.find(i => i.item && named(i.item) === "OverflowMenu").item
        const list = menu.children.find(c => c.currentIndex !== undefined)
        return Array.from(list.contentItem.children).filter(i => i.checked && i.Accessible.checked)
            .map(i => i.Accessible.name)
    })()""")


# Open on the hidden app. When another app takes focus, only the mark
# moves. Keep the user's selection and scroll position.
until(lambda: run("dock.focusedWindow?.key"), "foot")
click(text("»")); until(lambda: (s := selection()) and s[1] == "1 · Foot" and s[2] > 0)
assert checked() == ["1 · Foot"]
key("End"); saved = until(lambda: (s := selection()) and s[1] == "My Downloads" and s)
for title, name in (("x22", "1 · x22"), ("Logs", "1 · Foot")):
    address = next(c["address"] for c in clients() if c["title"] == title)
    dispatch(f'hl.dsp.focus({{ window = "address:{address}" }})')
    until(checked, [name])
    assert selection() == saved
point(spot("OverflowMenu")); key("End")
until(lambda: (s := selection()) and s[1] == "My Downloads")
pointer.wheel(-25); until(lambda: not selection())
key("Return", "Menu"); stays(lambda: shows("OverflowMenu"), True, .2)
assert not shows("FolderPopup")
# Resume at the bottom of the page we just scrolled to.
key("Up"); until(lambda: (s := selection()) and s[0] > 0 and s[2] == 0)
pointer.wheel(2); until(lambda: not selection()); sleep(.35)
key("Page_Up"); until(lambda: (s := selection()) and s[0] > 0 and s[2] > 0)
key("End", "Up")
original = until(selection)
assert original[1].endswith("Foot") and original[2] > 0
for method in ("F10", "Right"):
    if method == "F10":
        subprocess.run(["wtype", "-M", "shift", "-k", "F10", "-m", "shift"], check=True)
    else:
        key(method)
    until(lambda: shows("ContextMenu"))
    assert not selection()
    key("End", "Up", "Right"); text("Minimize all (2)")
    key("Escape"); until(lambda: shows("", selected=True, glyph="minimize"))
    key("Left" if method == "Right" else "Escape"); until(selection, original)

key("Down", "Menu"); text("Remove from dock")
key("Escape"); until(lambda: (s := selection()) and s[1] == "My Downloads")
# The list can change behind the menu. Follow the same app, even when
# the index where it used to be now belongs to the folder.
key("Up", "Right"); text("Close all (2)")
apps[-1].kill(); until(lambda: query("windowCount"), 24)
key("Escape"); until(lambda: (s := selection()) and s[:2] == [original[0] - 1, original[1]])
key("space"); until(focused, "Shell"); until(menu, False)
assert inside("OverflowMenu") == 0

# Dismissing from outside leaves neither menu holding the keyboard.
click(text("»")); until(selection)
key("End", "Up", "Menu"); text("Close all (2)")
click((10, 5)); until(menu, False)
assert inside("OverflowMenu") == 0

# A stale accessibility reference cannot queue a menu behind a lock.
more = "dock.dockWindows[0].overflowButton"
run("root.sessionLocked = true"); until(lambda: not run("dock.dockShown"))
run(more + ".Accessible.pressAction()")
assert not menu()
run("root.sessionLocked = false"); until(lambda: run("dock.dockShown"))
assert not menu()
run(more + ".Accessible.pressAction()"); until(selection)
key("Escape"); until(menu, False)

# Same-named shortcuts remain distinguishable even if neither icon fits.
put("work/Reports/annual.txt"); put("personal/Reports/bills.txt")
run("dock.settings.change({ folders: [{path:'~/personal/Reports'}, {path:'~/work/Reports'}] })")
until(lambda: run("dock.config.folders.length"), 2)
click(text("»")); until(selection)
key("End"); until(lambda: (s := selection()) and s[1] == "work/Reports")
key("Up"); until(lambda: (s := selection()) and s[1] == "personal/Reports")
key("Return"); text("bills.txt")
key("Escape"); until(lambda: not shows("FolderPopup"))
