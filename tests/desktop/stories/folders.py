# A folder on the dock: its popup, Quick Look, files dropped into it, and on and off the dock.
OPTIONS = dict(settings=dict(folders=[dict(path="~/Downloads", sort="name", view="grid")]))
records("xdg-open")
apps_and_folder()
folder = lambda: spot("FolderIcon")
def opened(): return run("dock.dockWindows[0].folderOpen")
def readers(): return inside("FolderListing")

folder()
assert readers() == 0
# An unrelated settings edit or a turn must not restart a visible stack.
icon = "dock.dockWindows[0].folderIcon(0)"
run('dock.editFolder(0, { display: "stack" })')
until(lambda: run(f"{icon}.entries.length"), 3)
run(f"root.rowChanges = [{icon}.listing], true")
for edge in ("right", "bottom"):
    run(f'dock.setOption("position", "{edge}")')
    until(lambda: run("dock.position"), edge)
    until(lambda: run("dock.dockWindows[0].panelLength === dock.dockWindows[0].lengthOf(dock.dockWindows[0])"))
    assert run(f"{icon}.listing === root.rowChanges[0]")
run('root.rowChanges = [], dock.editFolder(0, { display: "folder" })')
until(readers, 0)
click(folder()); until(opened)
for name in ("Sub", "a.txt", "b.txt", "report.pdf", "song.mp3"): text(name)
assert readers() == 1
sleep(.3); picture("popup")
left, top, span, depth = layers()["dockside-overlay"]
x, y, w, h = rect("FolderPopup")
assert left <= x and x + w <= left + span
assert top <= y and y + h <= top + depth
# Down into a folder and back by keys, then a file.
click(text("Sub")); text("inner.txt"); until(readers, 0)
key("BackSpace"); text("report.pdf"); until(readers, 1)
point(text("a.txt")); sleep(.2)
card = rect("FolderPopup")
key("space"); until(lambda: shows("QuickLook")); sleep(.3); picture("look")
assert rect("FolderPopup") == card and layers()["dockside-overlay"][2] == pointer.w
key("Escape"); until(lambda: shows("QuickLook"), False); assert opened()
click(text("a.txt")); until(asked, [f"xdg-open {HOME}/Downloads/a.txt"])
until(opened, False); until(readers, 0)

# Even a close and reopen during the first scan leaves just one reader.
run("""(() => {
    const w = dock.dockWindows[0], icon = w.folderIcon(0)
    w.toggleFolder(icon); w.closeFolder(); w.toggleFolder(icon)
})()""")
text("a.txt"); until(readers, 1)
key("Escape"); until(opened, False); until(readers, 0)

# A new file shows up while it is open.
click(folder()); until(opened); text("a.txt"); put("Downloads/new.txt", "x"); text("new.txt")
key("Escape"); until(opened, False); until(readers, 0)

# A real thumbnail can be rounded in the grid and opened at full preview size.
if shutil.which("vipsthumbnail"):
    shutil.copy(TREE + "/preview.webp", HOME + "/Downloads/picture.webp")
    click(folder()); point(text("picture.webp"))
    until(lambda: shows("FileThumb", pictured=True, onDock=False))
    if run("dock.files.radius > 0 && dock.dockWindows[0].contentItem.GraphicsInfo.api !== GraphicsInfo.Software"):
        until(lambda: shows("RoundedMask"))
    key("space"); until(lambda: shows("QuickLook", imageOk=True))
    key("Escape"); until(lambda: not shows("QuickLook"))
    key("Escape"); until(opened, False); until(readers, 0)

# From another app: a file onto the folder is copied in, a folder beside it stays on the dock.
put("other/letter.txt", "dear"); os.makedirs(HOME + "/other/Music")
put("files.py", """import os, gi
gi.require_version("Gtk", "4.0"); gi.require_version("Gdk", "4.0")
from gi.repository import Gdk, GLib, Gtk
def item(name):
    source = Gtk.DragSource(actions=Gdk.DragAction.COPY)
    address = f"file://{os.environ['HOME']}/other/{name}\\r\\n".encode()
    source.set_content(Gdk.ContentProvider.new_for_bytes("text/uri-list", GLib.Bytes.new(address)))
    label = Gtk.Label(label=name, width_request=100, height_request=100)
    label.add_controller(source)
    return label
Gtk.init()
box = Gtk.Box(halign=Gtk.Align.START, valign=Gtk.Align.START)
for name in ("letter.txt", "Music"): box.append(item(name))
window = Gtk.Window(title="Files", decorated=False, child=box)
window.present()
GLib.MainLoop().run()
""")
goto(4); program("bash", "-c", "exec python3 ~/files.py > /home/out/files.log 2>&1"); until(lambda: focused() == "Files"); sleep(.3)
files = next(c for c in clients() if c["title"] == "Files")
def item(i): return files["at"][0] + 50 + 100 * i, files["at"][1] + 50

# A new folder in the same slot mustn't inherit the pending copy.
os.makedirs(HOME + "/Other")
drag(item(0), folder(), drop=False)
text("Copy into “Downloads”")
run("dock.editFolder(0, { path: '~/Other' })")
until(lambda: run("dock.dockWindows[0].folderIcon(0)?.path"), HOME + "/Other")
pointer.button(0)
until(lambda: not run("dock.dockWindows[0].fileDrop.active"))
stays(lambda: os.listdir(HOME + "/Other"), [], .35)
assert not os.path.exists(HOME + "/Downloads/letter.txt")
run("dock.editFolder(0, { path: '~/Downloads' })")
until(lambda: run("dock.dockWindows[0].folderIcon(0)?.path"), HOME + "/Downloads")

# A file held at the edge is still there after the usual hide delay.
run('dock.setOption("autohide", "always")'); away()
until(lambda: not run("dock.dockShown"))
drag(item(0), (480, 538), hold=.25, drop=False)
until(lambda: run("dock.dockShown"))
stays(lambda: run("dock.dockShown"), True, .9)
pointer.move(*folder()); text("Copy into “Downloads”"); picture("drop-into"); pointer.button(0)
until(lambda: os.path.exists(HOME + "/Downloads/letter.txt")); assert os.path.exists(HOME + "/other/letter.txt")
away(); until(lambda: not run("dock.dockShown"))
run('dock.setOption("autohide", "off")'); until(lambda: run("dock.dockShown"))
# The hint describes a directory on hover. Check again on release.
drag(item(1), spot("AppsButton"), drop=False); text("Add “Music” to the dock")
os.rename(HOME + "/other/Music", HOME + "/other/original")
put("other/Music", "a file")
pointer.button(0); until(lambda: not run("dock.dockWindows[0].fileDrop.active"))
stays(lambda: len(saved()["folders"]), 1, .35)
os.replace(HOME + "/other/Music", HOME + "/other/music.txt")
os.rename(HOME + "/other/original", HOME + "/other/Music")
drag(item(1), spot("AppsButton"), hold=.6, drop=False); picture("drop-add"); text("Add “Music” to the dock"); pointer.button(0)
until(lambda: [f["path"] for f in saved()["folders"]], ["~/Downloads", HOME + "/other/Music"])
until(lambda: len(rects("FolderIcon")), 2)

# Off the dock.
x, y, w, h = rects("FolderIcon")[1]
drag((x + w / 2, y + h / 2), (x, 200)); until(lambda: [f["path"] for f in saved()["folders"]], ["~/Downloads"])
open_menu(folder()); picture("menu")
# The last row, which can be below the edge of a small screen.
text("Remove from dock"); key("Up", "Return"); until(lambda: saved()["folders"], [])
until(lambda: shows("FolderIcon"), False)

# A quick release counts even if the directory check is slow. Moving
# away before release and dropping a plain file both leave the row alone.
put("bin/test", '#!/bin/sh\nsleep .9\nexec /usr/bin/test "$@"\n', 0o755)
def pending(): return run("dock.dockWindows[0].fileDrop.active && !dock.dockWindows[0].fileDrop.adds")
drag(item(1), spot("AppsButton"), hold=.04, drop=False); until(pending)
point(450, 280); pointer.button(0)
until(pending, False)
drag(item(0), spot("AppsButton"), hold=.04, drop=False); until(pending)
pointer.button(0); until(pending, False)
stays(lambda: saved()["folders"], [], 1.1)
drag(item(1), spot("AppsButton"), hold=.04, drop=False); until(pending)
pointer.button(0); until(pending, False)
until(lambda: [f["path"] for f in saved()["folders"]], [HOME + "/other/Music"])
