# Dock clicks are inside the popup's keyboard grab. The next key
# should still reach the app, even when the clicked icon was in focus.
OPTIONS = dict(size=(640, 440), settings=dict(menuButton="menu", motion="reduced", collapse=False,
    pins=["test-pin"], folders=[dict(path="~/Downloads")]))
config('{ cursor = { no_warps = true }, input = { follow_mouse = 0 } }')
put(".local/share/applications/test-pin.desktop",
    "[Desktop Entry]\nType=Application\nName=Test Pin\nExec=true\n")
put("Downloads/file.txt")
records("uwsm-app"); records("omarchy-menu")
window("nvim", 2)
window("htop", 1)
window("foot", 1, "Reader", ("sh", "-c", 'while read -r line; do echo "$line" >> "$HOME/typed"; done'))
away(); start()


def send(word):
    until(focused, "Reader")
    until(lambda: run("!dock.dockWindows[0].overlayWanted"))
    type_in(word); key("Return")
    until(lambda: os.path.exists(HOME + "/typed") and word in open(HOME + "/typed").read().splitlines())


click(spot("FolderIcon")); until(lambda: shows("FolderPopup"))
click(app("foot")); send("folder")
click(app("htop")); until(focused, "htop")
open_menu(app("htop")); click(app("foot")); send("menu")

open_menu(app("foot")); click(spot("DockArt"))
until(asked, ["uwsm-app -- gtk-launch -- test-pin.desktop"])
assert not menu()
open_menu(app("foot")); click(spot("AppsButton"))
until(lambda: "omarchy-menu toggle root" in asked())
assert not menu()

goto(2); until(focused, "nvim"); ipc("minimize")
until(lambda: shows("MinimizedTile")); goto(1); away()
open_menu(app("foot")); click(spot("MinimizedTile"))
until(focused, "nvim"); until(menu, False)
