# Resting on a workspace shows it.
apps_and_folder()
def preview(): return run("dock.dockWindows[0].previewOpen")
point(spot("Section", ws=2)); until(preview); sleep(.6); picture("preview")
assert shows("Preview")
left, top, span, depth = layers()["dockside-overlay"]
x, y, w, h = rect("Preview")
assert left <= x and x + w <= left + span and top <= y and y + h <= top + depth
assert span < pointer.w
assert depth < run("dock.dockWindows[0].dockExtent + dock.dockWindows[0].popupRoom")
# From one to the next without closing, and gone with the pointer.
point(spot("Section", ws=3)); until(lambda: shows("Preview", ws=3))
x, y, w, h = rect("Preview")
left, top, span, _ = layers()["dockside-overlay"]
assert left <= x and x + w <= left + span
point((x + w / 2, y + h / 2)); sleep(.35); assert preview()
# Returning to the number crosses the same gap in the other direction.
# The picture stays up through both the close and the next hover delay.
pointer.jump(*spot("Digit", text="3"))
stays(lambda: shows("Preview", ws=3), True, .6)
away(); until(preview, False)
# Reusing the preview surface must leave room for the larger menu
# without drawing the unused ends of the strip.
open_menu(app("foot"))
x, y, w, h = rect("ContextMenu")
left, top, span, expanded = layers()["dockside-overlay"]
assert expanded > depth and span < pointer.w
assert left <= x and x + w <= left + span and top <= y and y + h <= top + expanded
key("Escape"); until(menu, False)
away(); until(lambda: "dockside-overlay" not in layers(), seconds=4)
# An icon shows its name.
point(app("htop")); until(lambda: shows("NameTip")); picture("name")
# Turn while the small preview's surface is still mapped. Its horizontal
# margins together are wider than the new vertical edge.
point(spot("Section", ws=2)); until(lambda: shows("Preview", ws=2))
assert pointer.w - layers()["dockside-overlay"][2] > pointer.h
away(); until(preview, False)
run('dock.setOption("position", "left")')
until(lambda: run("dock.dockWindows[0].panelLength"), pointer.h)
until(lambda: layers()["dockside-overlay"][3], pointer.h)
point(spot("Section", ws=3)); until(lambda: shows("Preview", ws=3))
x, y, w, h = rect("Preview")
left, top, width, height = layers()["dockside-overlay"]
assert left <= x and x + w <= left + width and top <= y and y + h <= top + height
away(); until(preview, False)
run('dock.setOption("position", "bottom")')
until(lambda: run("dock.dockWindows[0].panelLength"), pointer.w)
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

# A keyboard switch can bring the previewed workspace to the front without
# moving the pointer. Its picture should no longer cover the actual windows.
config('{ cursor = { no_warps = true } }')
point(spot("Section", ws=2)); until(lambda: shows("Preview", ws=2))
here = ask("cursorpos")
goto(2); until(lambda: shows("Section", ws=2, active=True))
until(preview, False)
assert ask("cursorpos") == here
