# What changes under the user's hands, with animations on.
OPTIONS = dict(settings=dict(motion="reduced", collapse=False, folders=[dict(path="~/Downloads", sort="name", view="fan")]))
records("xdg-open")
apps_and_folder()
dragging = lambda: run("dock.dockWindows[0].dragging")
def numbers(): return run("dock.dockWindows[0].sections.map(s => s.id)")

# An app closes while its icon is being dragged: the dock lets go and goes on.
drag(app("nvim", 3), spot("Section", ws=1), drop=False); until(dragging)
started[-1].kill(); until(lambda: "3" not in spaces()); until(dragging, False); pointer.button(0)
window("foot", 4); goto(1); until(numbers, [1, 2, 4]); until(lambda: inside("Section"), 3)
# Also one that is kept in the dock, and is taken off it or opens meanwhile.
run("dock.togglePin('nvim')"); until(lambda: shows("PinnedRow")); sleep(.3)
drag(spot("DockArt"), (480, 200), drop=False); until(dragging)
late = window("nvim", 4); until(dragging, False); pointer.button(0); away(); assert run("dock.pins") == ["nvim"]
late.kill(); goto(1); until(lambda: shows("PinnedRow")); sleep(.5)
drag(spot("DockArt"), (480, 200), drop=False); until(dragging)
run("dock.togglePin('nvim')"); until(dragging, False); pointer.button(0); away()
assert run("dock.config.pins") == []; sleep(.8)

# The file under the press becomes another one: it is not opened.
def opened(): return run("dock.dockWindows[0].folderOpen")
click(spot("FolderIcon")); until(opened); point(text("b.txt")); sleep(.3); pointer.button(1)
os.rename(HOME + "/Downloads/b.txt", HOME + "/Downloads/z.txt"); text("z.txt"); sleep(.2); pointer.button(0)
sleep(.4); assert asked() == [] and opened()
# A replacement at exactly the same position and path must not take the press either.
def version(): return run("dock.dockWindows[0].openFolderItem.entries.find(e => e.name === 'a.txt').key")
before = version()
point(text("a.txt")); sleep(.2); pointer.button(1)
os.replace(put("replacement", "same!\n"), HOME + "/Downloads/a.txt")
until(lambda: version() != before); pointer.button(0)
sleep(.3); assert asked() == [] and opened()
click(text("a.txt")); until(asked, [f"xdg-open {HOME}/Downloads/a.txt"]); until(opened, False)

# The folder changes while a file is dragged out of it, onto another folder: the drag goes on, and the dock after it.
os.makedirs(HOME + "/Into"); run("dock.addFolder('~/Into')"); until(lambda: len(rects("FolderIcon")), 2)
busy = lambda: run("[dock.dockWindows[0].draggingOut, dock.dockWindows[0].folderOpen, dock.dockWindows[0].fitFrozen]")
# A same-name replacement after pickup can't stand in for the file.
# Release immediately, before the directory watch has time to rescan.
records("omarchy-notification-send"); os.remove(HOME + "/asked")
click(spot("FolderIcon")); until(opened)
drag(text("a.txt"), spot("FolderIcon", 1), drop=False)
until(lambda: run("dock.dockWindows[0].fileDrop.target?.folder.path"), "~/Into")
os.replace(put("changed", "other\n"), HOME + "/Downloads/a.txt")
pointer.button(0); until(busy, [False] * 3)
until(asked, ["omarchy-notification-send Some files could not be copied."])
assert not os.listdir(HOME + "/Into")
away()

# A directory of the same name can't take the pending shortcut either.
click(spot("FolderIcon")); until(opened)
drag(text("Sub"), spot("AppsButton"), drop=False)
until(lambda: run("dock.dockWindows[0].fileDrop.adds"))
os.rename(HOME + "/Downloads/Sub", HOME + "/Downloads/old")
os.mkdir(HOME + "/Downloads/Sub")
pointer.button(0); until(busy, [False] * 3)
stays(lambda: len(saved()["folders"]), 2, .3)
away()

for n, many in enumerate((1, 9)): # Still a fan, then too many for one.
    name = ("a.txt", "z.txt")[n]
    click(spot("FolderIcon")); until(opened); at = text(name); sleep(.3)
    drag(at, spot("FolderIcon", 1), hold=.3, drop=False); until(lambda: busy()[0])
    for i in range(many): put(f"Downloads/{n}{i}.txt")
    sleep(.8); pointer.move(*spot("FolderIcon", 1)); sleep(.3); pointer.button(0)
    until(busy, [False] * 3); until(lambda: name in os.listdir(HOME + "/Into")); away()
run("dock.editFolder(1, null)"); until(lambda: len(rects("FolderIcon")), 1); sleep(.5)

# A copy goes on when the folder leaves the dock, and says so if it fails.
os.remove(HOME + "/asked")
put("bin/cp", '#!/bin/bash\nsleep .6\nexec /usr/bin/cp "$@"\n', 0o755)
def copy(*names): run("dock.files.copyInto(dock.config.folders[0], %s)" % json.dumps([put(f"other/{n}", n) for n in names]))
def there(): return sorted(n for n in os.listdir(HOME + "/Downloads") if n in ("one", "two", "three") or n.startswith("."))
copy("one", "two"); sleep(.3); run("dock.editFolder(0, null)"); until(lambda: run("dock.files === null"))
until(there, ["one", "two"]); sleep(.3); assert asked() == [] and there() == ["one", "two"]
run("dock.addFolder('~/Downloads')"); until(lambda: run("dock.files !== null"))
copy("three"); os.remove(HOME + "/other/three"); run("dock.editFolder(0, null)")
until(asked, ["omarchy-notification-send Some files could not be copied."]); assert there() == ["one", "two"]

# The dragged folder leaves the settings and another takes the same slot.
run("dock.addFolder('~/Downloads')"); until(lambda: shows("FolderIcon")); sleep(.4)
drag(spot("FolderIcon"), (480, 200), drop=False); until(dragging)
run("dock.settings.change({ folders: [{ path: '~/Into' }] })")
pointer.button(0); until(dragging, False)
assert run("dock.config.folders.map(f => f.path)") == ["~/Into"]
