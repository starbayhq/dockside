# Invoke Qt's accessibility actions with no pointer on the dock.
OPTIONS = dict(language="pl", settings=dict(pins=["test-pin"], folders=[dict(path="~/Downloads", name="Files")]))
config('{ cursor = { no_warps = true } }')
put(".local/share/applications/test-pin.desktop",
    "[Desktop Entry]\nType=Application\nName=Test Pin\nExec=true\n")
put(".local/share/applications/htop.desktop",
    "[Desktop Entry]\nType=Application\nName=Process List\nExec=true\n")
records("uwsm-app")
apps_and_folder(); away()

assert action("Test Pin")
until(asked, ["uwsm-app -- gtk-launch -- test-pin.desktop"])
records("omarchy-menu")
button = "dock.dockWindows[0].appsButton"
assert run(button + ".Accessible.name") == "Aplikacje"
run("dock.setOption('menuButton','menu')")
until(lambda: action("Menu Omarchy"))
until(lambda: asked()[-1], "omarchy-menu toggle root")
# Even a stale reference can't invoke the action while hidden or locked.
run("dock.setOption('menuButton','hidden')"); until(lambda: run(button + ".visible"), False)
run(button + ".Accessible.pressAction()")
run("dock.setOption('menuButton','menu')"); until(lambda: run(button + ".visible"))
run("root.sessionLocked = true"); until(lambda: run("!dock.dockShown"))
run(button + ".Accessible.pressAction()")
stays(lambda: len(asked()), 2, .2)
run("root.sessionLocked = false"); until(lambda: run("dock.dockShown"))
run("dock.setOption('menuButton','grid')")
assert action("Pulpit 2")
until(workspace, 2)
until(lambda: shows("Section", ws=2, active=True))
assert action("Pulpit 1", "scrollDownAction")
until(focused, "Shell")
until(lambda: shows("Section", ws=1, active=True))
until(lambda: action("Process List"))
until(focused, "htop")
assert action("Files")
until(lambda: shows("FolderPopup"))
key("Escape"); until(lambda: not shows("FolderPopup"))
ipc("minimize"); until(lambda: shows("MinimizedTile", app="htop"))
until(lambda: action("Process List — htop"))
until(focused, "htop")
until(lambda: not shows("MinimizedTile"))

# A folded stack has its own action. Its individual buttons are available
# after it opens, even if the pointer has never visited the dock.
for count in range(1, 4):
    ipc("minimize")
    until(lambda: query("minimizedCount"), count)
until(lambda: shows("MinimizedGroup", folded=True, unfold=0))
assert action("Zminimalizowane okna")
until(lambda: shows("MinimizedGroup", folded=False, unfold=1))
# Locking ends this interaction even without any pointer exit.
run("root.sessionLocked = true"); until(lambda: run("!dock.dockShown"))
run("root.sessionLocked = false"); until(lambda: run("dock.dockShown"))
until(lambda: shows("MinimizedGroup", folded=True, unfold=0))
assert action("Zminimalizowane okna")
until(lambda: action("Process List — htop"))
until(focused, "htop")
until(lambda: query("minimizedCount"), 2)
until(lambda: run("""dock.dockWindows.every(w => w.centering === 1 && !w.stackExpanded
                       && w.hotKey !== "minimized" && !w.openItems.includes("minimized"))"""))
