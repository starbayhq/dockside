# Changes from another settings writer while the keyboard is in a menu.
OPTIONS = dict(settings=dict(motion="reduced", folders=[
    dict(path="~/Downloads", name="One"), dict(path="~/Downloads", name="Two")]))
put("Downloads/a")
records("xdg-open")
window("foot", 1); away(); start()


def folder_menu():
    ipc("menu"); until(lambda: shows("OverflowMenu"))
    key("End", "Menu"); text("Remove from dock")


# Two shortcuts can point to one directory. The former index and path
# still agree after a swap, but Remove would take off the wrong shortcut.
folder_menu(); key("End")
run("dock.settings.change({ folders: dock.config.folders.slice().reverse() })")
until(menu, False)
assert run("dock.config.folders.map(f => f.name)") == ["Two", "One"]
folder_menu()
run("dock.settings.change({ folders: [] })")
until(menu, False); until(lambda: run("dock.files === null"))
assert not asked()

# An open app doesn't move when pinned. Only its check mark changes.
ipc("menu"); until(lambda: shows("OverflowMenu"))
key("Right"); text("Keep in dock")
key("End", "Up", "Up")
until(lambda: shows("", selected=True, glyph="pin", checked=False))
run("dock.settings.change({ pins: ['foot'] })")
until(lambda: shows("", selected=True, glyph="pin", checked=True))
key("Return"); until(menu, False)
assert run("dock.config.pins") == []

open_menu(spot("AppsButton"))
until(lambda: shows("", glyph="hide", checked=False))
run('dock.setOption("autohide", "smart")')
until(lambda: shows("", glyph="hide", checked=True))
key("Down", "Return"); until(menu, False)
assert run("dock.config.autohide") == "off"

# Hover and accessibility both identify the destination. When the other
# shortcut disappears, the ordinary short name is enough again.
away()
run("dock.settings.change({ folders: [{path:'~/work/Reports'}, {path:'~/home/Reports'}] })")
pointer.jump(*spot("FolderIcon", index=0))
until(lambda: shows("NameTip", text="work/Reports"))
assert run("""dock.dockWindows[0].folderIcon(0).children.some(
    i => named(i) === "IconMouse" && i.Accessible.name === "work/Reports"
        && i.Accessible.description === "~/work/Reports")""")
away()
run("dock.settings.change({ folders: dock.config.folders.slice(0, 1) })")
until(lambda: run("dock.config.folders.length"), 1)
pointer.jump(*spot("FolderIcon"))
until(lambda: shows("NameTip", text="Reports"))
