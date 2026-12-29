# Moving a window to another workspace, and a whole workspace to another number.
OPTIONS = dict(settings=dict(layoutIcons=True, collapse=False))
state = HOME + "/.local/state/omarchy/workspace-layouts/"
put(state + "3.lua", 'o.workspace_mode({ workspace = "3", mode = "scrolling" })\n')
dispatch('(function() o = { workspace_mode = function(s) hl.workspace_rule({ workspace = s.workspace, layout = s.mode }) end }; return hl.dsp.no_op() end)()')
apps_and_folder()
layout = lambda ws: run(f"dock.spaces.layoutOf({ws})")
until(lambda: layout(3), "scrolling"); assert layout(1) == "dwindle"
sleep(.3); picture("layouts")

drag(app("htop"), spot("Section", ws=3)); until(spaces, {"1": ["foot", "foot"], "2": ["btop"], "3": ["htop", "nvim"]})
def number(ws):
    x, y, w, h = rect("Section", ws=ws)
    return x + 12, y + h / 2
drag(number(3), number(1), drop=False); sleep(.2)
# A right click during the lift must neither drop the workspace early
# nor lose the left release and leave the dock stuck in drag mode.
pointer.button(1, 0x111); pointer.button(0, 0x111)
stays(lambda: run("dock.dockWindows[0].workspaceDrag.held"), True, .2)
assert not menu()
# The lift uses the full headroom, with no jump as the panel expands.
assert run("""(() => {
    const w = dock.dockWindows[0], drag = w.workspaceDrag
    return drag.held && drag.valid && Math.abs(drag.travel.y) < 2 && w.panelDepth === w.dockExtent + w.tipRoom
})()""")
picture("moving"); pointer.button(0)
until(spaces, {"1": ["htop", "nvim"], "2": ["foot", "foot"], "3": ["btop"]})
until(lambda: run("dock.spaces.reordering"), False)
# The layout went along, in its file and on the dock.
assert not os.path.exists(state + "3.lua") and "scrolling" in open(state + "1.lua").read()
until(lambda: (layout(1), layout(3)), ("scrolling", "dwindle"))
# Omarchy changes one and drops another.
put(state + "2.lua", 'o.workspace_mode({ workspace = "2", mode = "floating" })\n'); until(lambda: layout(2), "floating")
put(state + "2.lua", 'o.workspace_mode({ workspace = "2", mode = "scrolling" })\n'); until(lambda: layout(2), "scrolling")
os.remove(state + "2.lua"); until(lambda: layout(2), "dwindle")

# One with minimized windows stays where it is, and the dock says so.
records("omarchy-notification-send")
goto(3); ipc("minimize"); until(lambda: "3" not in spaces())
for c in clients():
    if c["class"] == "btop": tags = c["tags"]
if "omarchy-minimized-from-3" in "".join(tags):
    # The client disappears from Hyprland before its tile takes its place.
    # Don't aim the next drag at the old positions of the workspace numbers.
    away()
    until(lambda: shows("MinimizedTile") and run("""(() => {
        const w = dock.dockWindows[0]
        return w.centering === 1 && w.bodyItem.width === w.fit.width && !w.workspaceDrag.source
    })()"""))
    before = spaces(); drag(number(1), number(3)); until(asked, ["omarchy-notification-send Could not reorder workspaces."], 5); assert spaces() == before
