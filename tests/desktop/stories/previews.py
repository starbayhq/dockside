# Resting on a workspace shows it.
apps_and_folder()
def preview(): return run("dock.dockWindows[0].previewOpen")
point(spot("Section", ws=2)); until(preview); sleep(.6); picture("preview")
assert shows("Preview")
# From one to the next without closing, and gone with the pointer.
point(spot("Section", ws=3)); sleep(.4); assert preview()
away(); until(preview, False); until(lambda: "dockside-overlay" not in layers(), seconds=4)
# An icon shows its name.
point(app("htop")); until(lambda: shows("NameTip")); picture("name")
# A locked session shows no pictures.
run("root.sessionLocked = true"); point(spot("Section", ws=2)); sleep(1)
assert not run("dock.outputs.active")
