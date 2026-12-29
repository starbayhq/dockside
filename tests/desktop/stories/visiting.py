# A workspace moved onto a full display keeps its original ID. Omarchy
# calls it a guest. Each dock still follows what its own display shows.
OPTIONS = dict(size=(1440, 720), settings=dict(pins=["foot"], collapse=False, defaultSpaces=True))
config('{ input = { follow_mouse = 0 }, cursor = { no_warps = true } }')
first = ask("monitors")[0]["name"]
put(".local/state/omarchy/monitors/workspaces", f"0\t{first}\t{first}\n1\tSECOND\tSECOND\n")
window("htop", 1, "Home"); window("foot", 2, "Visitor"); window("foot", 2, "Visitor 2"); goto(1)
subprocess.run(["hyprctl", "output", "create", "headless", "SECOND"], stdout=subprocess.DEVNULL, check=True)
until(lambda: len(ask("monitors")), 2)
dispatch('hl.dsp.focus({ monitor = "SECOND" })')
for ws in range(11, 21): window(f"app{ws}", ws)
goto(12)
# Load only the workspace commands in the otherwise bare compositor.
dispatch("""(function()
  package.path = "/usr/share/omarchy/?.lua;" .. package.path
  o = {bind_expressions={}}
  require("default.hypr.monitor-workspaces")
  return hl.dsp.no_op()
end)()""")
away(); start()


def locations():
    return dict(run("""dock.dockWindows.map(w => [w.screen.name, [
        w.monitorWs, w.pins.includes("foot"),
        w.sections.filter(s => s.items.some(i => i.key === "foot")).map(s => s.id)
    ]])"""))


goto(2); until(locations, {first: [2, False, [2]], "SECOND": [12, True, []]})
dispatch('o.workspaces.move_to_monitor("SECOND")')
until(locations, {first: [1, True, []], "SECOND": [2, False, [2]]})
until(lambda: shows("Digit", text="[2]"))
second = 'dock.dockWindows.find(w => w.screen.name === "SECOND")'
assert run(f"{second}.workspaceName(12)") == "Workspace 2"
assert run(f"{second}.workspaceName(2)") == "Visiting workspace 2"
home = f'dock.dockWindows.find(w => w.screen.name === "{first}")'
# The empty-looking slot at home cannot show the visitor's windows or
# accept a drop that would take an app to another display.
slot = f"{home}.workspaceDrag.sections.itemAt(1)"
run(f"{home}.showPreview({slot})")
until(lambda: shows("Preview", ws=2, pictures=False) and shows("", text="On SECOND"))
run(f"{home}.closePreview()")
assert run(f"""(() => {{
    const w = {home}, app = w.sectionsById[1].items[0]
    w.startDrag(Qt.point(0, 0), {{ key: app.key, ws: 1, windows: app.windows }})
    const slot = {slot}
    w.dragAt = slot.mapToItem(w.contentItem, slot.width / 2, slot.height / 2)
    return slot.ws === 2 && w.inside(slot, w.dragAt) && !w.dropSection
}})()""")
run(f"{home}.endDrag({home}.dragAt)")

# Moving a number can't pick up a visitor on the other display, land on
# its slot, or shuffle that slot along the way. Local empty slots work.
assert run(f"""(() => {{
    const drag = {home}.workspaceDrag
    drag.start({slot}, Qt.point(0, 0))
    if (drag.held) return false
    drag.start(drag.sections.itemAt(2), Qt.point(0, 0))
    const safe = drag.held && !drag.path(0).length && !drag.path(1).length && drag.path(3).join() === "3,4"
    drag.cancel()
    return safe
}})()""")

# Switching to the local number and back to the visitor keeps them distinct.
ipc("minimize"); until(lambda: run("dock.minimizedWindows[0]?.originWs"), 2)
run(f"{second}.goTo(12)"); until(workspace, 12)
until(lambda: run(f"{second}.monitorWs"), 12)
run(f"{second}.menus.openMinimized({second}.bodyItem, dock.minimizedWindows[0])")
until(lambda: shows("", text="Restore to workspace [2]"))
run(f"{second}.menus.close()")
run(f"{second}.goTo(2)"); until(workspace, 2)
until(lambda: locations()["SECOND"][0], 2)
run("dock.restoreMinimized(dock.minimizedWindows[0], 2)")
until(lambda: query("minimizedCount"), 0)
assert next(c["workspace"]["id"] for c in clients() if c["title"] == "Home") == 1

# Clicking the slot on its home display reclaims it from the other one.
run(f"{home}.goTo(2)")
until(lambda: locations()[first], [2, False, [2]])
until(lambda: locations()["SECOND"][1:], [True, []])
until(lambda: focused() in ("Visitor", "Visitor 2"))
until(lambda: not shows("Digit", text="[2]"))

# An unplug can take the restore destination away while its menu is open.
goto(13); until(lambda: run("dock.focusedWindow?.ws"), 13)
ipc("minimize"); until(lambda: run("dock.minimizedWindows[0]?.originWs"), 13)
goto(11); goto(2); until(lambda: run("dock.activeWs"), 2)
run(f"{home}.menus.openMinimized({home}.bodyItem, dock.minimizedWindows[0])")
until(menu); text("Restore to workspace 3 on SECOND")
subprocess.run(["hyprctl", "output", "remove", "SECOND"], check=True, stdout=subprocess.DEVNULL)
until(lambda: run("dock.dockWindows.length"), 1)
until(menu, False); assert query("minimizedCount") == 1
