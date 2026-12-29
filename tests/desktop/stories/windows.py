# Apps by workspace: what is where, and a click that goes there.
put(".local/share/applications/omarchy-terminal.desktop",
    "[Desktop Entry]\nType=Application\nName=Terminal\nExec=omarchy-launch-terminal\nCategories=System;\n")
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
# Focusing a tile must leave the order Alt+Tab walks alone.
def tiled_order(): return [c["title"] for c in clients() if c["workspace"]["id"] == 1]
before = tiled_order()
terminals = run("dock.windows.filter(w => w.key === 'foot').map(w => w.toplevel.title)")
def marked(title):
    bar = terminals.index(title) if title else -1
    return shows("AppIcon", key="foot", ws=1, marks=dict(count=2, bar=bar), focusedMark=bar)
until(lambda: marked(None))
click(app("foot")); first = until(lambda: focused() in ("Shell", "Logs") and focused())
until(lambda: marked(first))
# Hyprland warped the pointer to the tile. Give the virtual pointer some
# travel back into the icon, or it only sends its last coordinates again.
x, y = app("foot")
second = "Logs" if first == "Shell" else "Shell"
click((x + 2, y)); until(focused, second); until(lambda: marked(second))
assert tiled_order() == before
# A focus switch from outside the dock moves the bar too.
address = next(c["address"] for c in clients() if c["title"] == first)
dispatch(f'hl.dsp.focus({{ window = "address:{address}" }})')
until(lambda: marked(first))
# Two activations in the same event loop turn must take two steps even
# though Wayland hasn't reported the first focus change yet.
click(app("htop")); until(focused, "htop"); until(lambda: marked(None))
run("""(() => {
    const item = dock.dockWindows[0].sectionsById[1].items.find(i => i.key === "foot")
    dock.activate(item)
    dock.activate(item)
    return true
})()""")
until(focused, terminals[1]); until(lambda: marked(terminals[1]))
assert tiled_order() == before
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

# A generic Terminal pin owns the windows of the terminal it launches, until
# that terminal gets its own pin. A change takes effect while the windows stay.
run("dock.togglePin('omarchy-terminal')")
until(lambda: run(order)[0][1], ["omarchy-terminal", "htop"])
until(lambda: run("dock.dockWindows[0].pins"), [])
run("dock.togglePin('foot')")
until(lambda: run(order)[0][1], ["foot", "htop"])
until(lambda: run("dock.dockWindows[0].pins"), ["omarchy-terminal"])

# Moving a live window to a special workspace leaves its process known, but
# its icon must leave the row. Bringing it back restores the icon.
goto(1); until(lambda: shows("AppIcon", key="htop"))
htop = next(c for c in clients() if c["class"] == "htop")
def move_htop(ws):
    dispatch(f'hl.dsp.window.move({{ window = "address:{htop["address"]}", workspace = "{ws}", follow = false }})')
move_htop("special:scratchpad")
until(lambda: shows("AppIcon", key="htop"), False)
until(lambda: run(f'dock.mappedWindows.some(w => !w.toplevel && w.pid === {htop["pid"]})'))
move_htop("1")
until(lambda: shows("AppIcon", key="htop"))
