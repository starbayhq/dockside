# Resting on a workspace shows it.
apps_and_folder()
def preview(): return run("dock.dockWindows[0].previewOpen")
point(spot("Section", ws=2)); until(preview); sleep(.6); picture("preview")
assert shows("Preview")
_, top, _, depth = layers()["dockside-overlay"]
x, y, w, h = rect("Preview")
assert top <= y and y + h <= top + depth
assert depth < run("dock.dockWindows[0].dockExtent + dock.dockWindows[0].popupRoom")
# From one to the next without closing, and gone with the pointer.
point(spot("Section", ws=3)); sleep(.4); assert preview()
away(); until(preview, False)
# Reusing the preview surface for a menu must restore the full room.
open_menu(app("foot"))
until(lambda: layers()["dockside-overlay"][3] > depth)
assert shows("ContextMenu")
key("Escape"); until(menu, False)
away(); until(lambda: "dockside-overlay" not in layers(), seconds=4)
# An icon shows its name.
point(app("htop")); until(lambda: shows("NameTip")); picture("name")
# A lock dismisses popups even while the monitor is on. Unlocking does
# not reopen a menu that previously held the keyboard.
point(spot("Section", ws=2)); until(preview)
run("root.sessionLocked = true")
until(lambda: run("[dock.dockShown, dock.animates, dock.outputs.active]"), [False] * 3)
assert not preview()
away(); run("root.sessionLocked = false")
open_menu(app("foot")); run("root.sessionLocked = true"); until(menu, False)
ipc("apps"); ipc("settings"); sleep(.4)
assert not run("dock.settingsOpen") and "omarchy-dock-apps" not in layers()
run("root.sessionLocked = false"); until(lambda: shows("AppsButton")); assert not menu()
