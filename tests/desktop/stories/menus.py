# Menus by pointer and by keys.
OPTIONS = dict(size=(1280, 720), settings=dict(menuButton="menu"))
records("omarchy-menu")
apps_and_folder()

open_menu(app("foot"))
sleep(.3); picture("app")
left, _, span, short = layers()["dockside-overlay"]
assert span < pointer.w / 2
# The next menu can be at either end of the dock. Its opening click
# must land within the previous layer's span to receive the keyboard.
assert all(left <= spot(kind)[0] <= left + span for kind in ("AppsButton", "FolderIcon"))
assert short < run("dock.dockWindows[0].dockExtent + dock.dockWindows[0].popupRoom")
# Each window by its title, then what to do with them.
for words in ("Shell", "Logs", "New window on workspace 1", "Keep in dock", "Minimize", "Close all (2)"): text(words)
click(text("Minimize")); text("Minimize all (2)"); picture("minimize"); key("Escape", "Escape"); until(menu, False)
open_menu(app("foot")); click(text("Logs")); until(focused, "Logs"); until(menu, False)

# By keys: the first row is chosen from the start.
open_menu(app("htop")); key("Return"); until(focused, "htop"); until(menu, False)
# Focus can warp the pointer into the terminal. Send a distinct position
# inside the same icon so the compositor delivers a new pointer enter.
x, y = app("htop")
open_menu((x + 2, y)); key("Escape"); until(menu, False)

# The dock's own menu, from the apps button and from an empty spot.
open_menu(spot("AppsButton")); text("Dockside settings"); sleep(.3); picture("dock")
key("Escape"); until(menu, False)
click(spot("AppsButton")); until(asked, ["omarchy-menu toggle root"])

# The longest one, a folder's, fits on a small laptop's screen.
open_menu(spot("FolderIcon")); sleep(.3); picture("folder")
assert layers()["dockside-overlay"][3] > short
x, y, w, h = rect("", text="Remove from dock"); mx, my, mw, mh = rect("ContextMenu")
assert y + h < my + mh, "the menu is cut"
key("Escape"); until(menu, False)

# An app that isn't installed can't be kept or started, only used.
open_menu(app("htop")); text("Close")
if not os.path.exists("/usr/share/applications/htop.desktop"): assert not shows("", text="Keep in dock")
key("Escape"); until(menu, False)

# Closing asks the window itself.
open_menu(app("nvim", 3)); click(text("Close")); until(lambda: "3" not in spaces())
# With the pointer elsewhere, a click only closes the menu.
open_menu(app("foot")); click((480, 100)); until(menu, False)
assert spaces() == {"1": ["foot", "foot", "htop"], "2": ["btop"]}

# An outside close invalidates an open menu. After the next focus change
# another app can still open its own menu.
extra = window("nvim", 1)
open_menu(app("nvim"))
extra.kill(); until(menu, False)
click(app("htop")); until(focused, "htop")
open_menu(app("foot")); text("Shell"); text("Logs"); key("Escape"); until(menu, False)

# A focus change moves the check mark without replacing the rows or
# taking the selection away from the keyboard, including in Minimize.
config('{ cursor = { no_warps = true } }')
entries = "dock.dockWindows[0].menus.entries"
def change_focus(title, selected):
    address = next(c["address"] for c in clients() if c["title"] == title)
    index = run(f"{entries}.findIndex(e => e.text === '{title}')")
    run(f"root.rowChanges = [{entries}], true")
    dispatch(f'hl.dsp.focus({{ window = "address:{address}" }})')
    until(lambda: shows("", index=index, checked=True, glyph="check"))
    assert run(f"root.rowChanges[0] === {entries}")
    run("root.rowChanges = []")
    assert shows("", selected=True, glyph=selected)

away(); open_menu(app("foot"))
key("Up", "Up")
change_focus("Shell", "minimize")
key("Right"); text("Minimize all (2)")
change_focus("Logs", "back")
key("Escape"); until(lambda: shows("", selected=True, glyph="minimize"))
assert shows("", index=run(f"{entries}.findIndex(e => e.text === 'Logs')"), checked=True, glyph="check")
key("Escape"); until(menu, False)

# Both the stack and the number can switch workspace while a popup
# has the keyboard. The popup must let go once the user switches.
away(); run("dock.setOption('collapseSingle', true)")
until(lambda: shows("Section", ws=2, collapsed=True))
open_menu(app("foot")); click(spot("IconStack")); until(workspace, 2); until(menu, False)
click(spot("FolderIcon")); until(lambda: shows("FolderPopup"))
click(spot("Digit", text="1")); until(workspace, 1)
until(lambda: not shows("FolderPopup"))
away()

# One original window goes away, while its app stays on the workspace.
open_menu(app("foot")); click(text("Minimize")); text("Minimize all (2)")
extra = window("foot", 1, "Temporary")
until(menu, False)
until(lambda: run("dock.windows.filter(w => w.key === 'foot' && w.ws === 1).length"), 3)
open_menu(app("foot")); click(text("Minimize")); text("Minimize all (3)")
extra.kill(); until(menu, False)
open_menu(app("foot")); click(text("Minimize")); text("Minimize all (2)")
address = next(c["address"] for c in clients() if c["title"] == "Logs")
dispatch(f'hl.dsp.window.move({{ window = "address:{address}", workspace = "2", follow = false }})')
until(menu, False)
assert spaces() == {"1": ["foot", "htop"], "2": ["btop", "foot"]}
