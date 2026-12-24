# The settings panel, by pointer and by keys.
OPTIONS = dict(settings=dict(iconSize=40, keep="this"), expected=[r"omarchy"])
apps_and_folder()
open_menu(spot("AppsButton")); click(text("Dockside settings")); until(lambda: "dockside-settings" in layers()); sleep(.4)
picture("appearance")
pages = [("Icons", "Icon size"), ("Behavior", "Dock position"), ("Workspaces", "Always show workspaces 1–5"), ("Folders", "Add"), ("About", "Version 1.2.3")]
for name, sign in pages:
    ipc("settingsPage", name.lower()); text(sign); sleep(.2); picture(name.lower())

ipc("settingsPage", "behavior"); click(text("Left")); until(lambda: run("dock.position"), "left")
until(saved, {"autohide": "off", "onboardingSeen": True, "iconSize": 40, "keep": "this", "position": "left"})
click(text("Bottom")); until(lambda: run("dock.position"), "bottom")
ipc("settingsPage", "workspaces"); click(text("Always show workspaces 1–5")); until(lambda: saved().get("defaultSpaces"), True)
until(lambda: len(rects("Section")), 5)
# A folder by its path, typed.
ipc("settingsPage", "folders"); click(text("~/path/to/folder")); type_in("~/Downloads/Sub"); key("Return")
until(lambda: [f["path"] for f in saved().get("folders", [])], ["~/Downloads", "~/Downloads/Sub"]); until(lambda: len(rects("FolderIcon")), 2)
# One that is there already is not added again.
type_in(HOME + "/Downloads/"); key("Return"); sleep(.4); assert len(saved()["folders"]) == 2
click(text("Remove")); until(lambda: [f["path"] for f in saved()["folders"]], ["~/Downloads/Sub"])
key("Escape"); until(lambda: "dockside-settings" in layers(), False)
