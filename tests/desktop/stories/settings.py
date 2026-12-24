# The settings panel, by pointer and by keys.
OPTIONS = dict(settings=dict(iconSize=40, keep="this"), expected=[r"omarchy"])
apps_and_folder()
open_menu(spot("AppsButton")); click(text("Dockside settings")); until(lambda: "dockside-settings" in layers()); sleep(.4)
picture("appearance")
pages = [("Icons", "Icon size"), ("Behavior", "Dock position"), ("Workspaces", "Always show workspaces 1–5"), ("Folders", "Add"), ("About", "Version " + json.load(open(TREE + "/manifest.json"))["version"])]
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

# All of it by keys: a choice, a switch and a slider, which come into view, and a folder.
def focus():
    """What has the keyboard, by its words."""
    return run("(() => { let f = ''; const look = i => { if (i.activeFocus) f = i.title || i.label || i.text || named(i); Array.from(i.children).forEach(look) };"
               " look(windows().find(w => named(w) === 'SettingsPanel').contentItem); return f })()")
def tab_to(words):
    for _ in range(40):
        key("Tab"); sleep(.02)
        if focus() == words: return
    raise AssertionError(f"Tab never gets to {words}")
ipc("settingsPage", "appearance"); until(lambda: "dockside-settings" in layers()); sleep(.3)
tab_to("Black"); key("Return"); until(lambda: saved().get("background"), "black"); assert focus() == "Black"
tab_to("Opacity"); key("Right", "Right", "Left"); until(lambda: saved().get("opacity"), 37)
tab_to("Border"); key("space"); until(lambda: saved().get("border"), True)
tab_to("Extra compact"); key("space"); until(lambda: saved().get("density"), "dense")
x, y, w, h = rect("HintButton", title="Extra compact"); px, py, pw, ph = layers()["dockside-settings"]
assert py < y and y + h < py + ph - 42, "out of view"
sleep(.2); picture("by-keys")
# The arrows go to another page from anywhere, and the keyboard with them.
key("Down"); text("Icon size"); until(focus, "Card"); tab_to("Icon size"); key("Left"); until(lambda: saved().get("iconSize"), 39)
ipc("settingsPage", "folders"); text("Add"); tab_to("Remove"); key("Return"); until(lambda: saved()["folders"], [])
until(focus, "Card"); key("Escape"); until(lambda: "dockside-settings" in layers(), False)

# What has the keyboard is hidden by a click: the keyboard goes back to the panel.
ipc("settingsPage", "appearance"); until(lambda: "dockside-settings" in layers()); text("Dock shadow"); tab_to("Dock shadow")
click(text("None")); until(lambda: saved().get("background"), "none"); until(focus, "Card")
key("space"); sleep(.3); assert "shadow" not in saved(), "a hidden switch still works"
# What has the keyboard stays in view as folders fill the page.
for n in range(14): os.makedirs(f"{HOME}/many/{n}")
run("dock.settings.change({ folders: %s })" % json.dumps([dict(path=f"~/many/{n}") for n in range(12)]))
ipc("settingsPage", "folders"); until(lambda: run("dock.config.folders.length"), 12); tab_to("TextInput")
for n in (12, 13):
    type_in(f"~/many/{n}"); key("Return"); until(lambda: len(saved()["folders"]), n + 1); sleep(.3)
    assert focus() == "TextInput"
    x, y, w, h = rect("TextInput"); px, py, pw, ph = layers()["dockside-settings"]
    assert py < y and y + h < py + ph - 42, "out of view"
