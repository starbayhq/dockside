# Apps by workspace: what is where, and a click that goes there.
window("foot", 1, "Shell"); window("foot", 1, "Logs"); window("htop", 1); window("nvim", 3); goto(1)
start()

# Workspaces with something open. One icon for an app, a mark for each window.
order = "dock.dockWindows[0].sections.map(s => [Number(s.id), s.items.map(i => i.key)])"
assert run(order) == [[1, ["foot", "htop"]], [3, ["nvim"]]]
assert shows("AppIcon", key="foot", ws=1) and shows("AppIcon", key="nvim", ws=3)
assert layers().keys() == {"dockside"}
picture("dock")

# A click goes to the next window of that app, wherever it is.
goto(1)
click(app("htop")); until(focused, "htop")
click(app("foot")); first = until(lambda: focused() in ("Shell", "Logs") and focused())
click(app("foot")); until(focused, "Logs" if first == "Shell" else "Shell")
click(app("nvim", 3)); until(focused, "nvim"); assert workspace() == 3
click(spot("Section", ws=1)); until(workspace, 1); goto(2)
picture("two")

# Windows come and go.
window("btop", 2); until(lambda: shows("AppIcon", key="btop", ws=2))
away(); sleep(.6)  # back to the center
open_menu(app("btop", 2))
click(text("Close")); until(lambda: "2" not in spaces()); until(lambda: not shows("AppIcon", key="btop", ws=2))

# The overlay is there only while something needs it.
until(lambda: "dockside-overlay" not in layers(), seconds=4)
