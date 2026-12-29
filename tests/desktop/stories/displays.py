# A second display gets a dock of its own, and takes it along when it goes.
window("foot", 1, "One"); start()
def docks(): return run("dock.dockWindows.map(w => w.screen.name).sort()")
def outputs(): return sorted(m["name"] for m in ask("monitors"))
first = docks(); assert len(first) == 1
def second(what): subprocess.run(["hyprctl", "output", *what], stdout=subprocess.DEVNULL, check=True)

def connect():
    second(["create", "headless", "SECOND"])
    both = sorted(first + ["SECOND"])
    until(outputs, both); until(docks, both)
    until(lambda: run("dock.dockWindows.every(w => w.ready && w.shown)"))

def unplug():
    second(["remove", "SECOND"])
    until(outputs, first); until(docks, first)
    # Hyprland can warp the pointer when its output disappears.
    away()

connect(); sleep(.5)
picture("two")
# Each shows its own ten workspaces, as Omarchy gives them out.
put(".local/state/omarchy/monitors/workspaces", f"0\t{first[0]}\tone\n1\tSECOND\ttwo\n")
dispatch('hl.dsp.focus({ monitor = "SECOND" })'); other = window("btop", 11)
extra = window("btop", 11, "Other display")
apps = 'dock.dockWindows.map(w => [w.screen.name, [].concat(...w.sections.map(s => s.items.map(i => i.key)))]).sort()'
until(lambda: dict(run(apps)), {first[0]: ["foot"], "SECOND": ["btop"]})
# The keyboard menu belongs to the focused display, even with the pointer away.
ipc("menu")
until(lambda: run("dock.dockWindows.filter(w => w.menuOpen).map(w => w.screen.name)"), ["SECOND"])
key("Right"); text("Close all (2)")
ipc("menu"); until(menu, False)
# A kept app that is open on one is at the front of the other, and leads there.
run("dock.togglePin('btop')"); front = "dock.dockWindows.map(w => [w.screen.name, w.pins])"
until(lambda: dict(run(front)), {first[0]: ["btop"], "SECOND": []}); goto(1); until(focused, "One"); sleep(.4)
# Removing one remote window leaves the pin in place, but invalidates its menu.
run("""(() => {
    const w = dock.dockWindows.find(w => w.pins.includes("btop"))
    w.menus.openPin(w.bodyItem, "btop")
    return true
})()""")
until(menu); text("Other display")
extra.terminate(); until(menu, False)
assert dict(run(front))[first[0]] == ["btop"]
picture("kept on two"); run("dock.openPin('btop', 1)"); until(focused, "btop"); run("dock.togglePin('btop')")
# Pick an empty slot on a dock that doesn't have focus. The other monitor
# must keep showing its own workspace.
goto(1); until(focused, "One")
run("dock.setOption('defaultSpaces', true)")
second_dock = 'dock.dockWindows.find(w => w.screen.name === "SECOND")'
until(lambda: run(f"!!{second_dock}.sectionsById[13]"))
def current(): return {m["name"]: m["activeWorkspace"]["id"] for m in ask("monitors")}
run(f"{second_dock}.goTo(13)")
until(current, {first[0]: 1, "SECOND": 13})
# Return immediately, before Quickshell receives the first change. A
# check against the old active workspace would skip the second request.
until(lambda: run("dock.activeWs"), 13)
run(f"{second_dock}.goTo(14), {second_dock}.goTo(13)")
sleep(.2)
assert current() == {first[0]: 1, "SECOND": 13}
run(f"{second_dock}.goTo(11)"); until(focused, "btop")
# A drop on the unfocused dock creates the new workspace there too,
# without taking focus or switching either display.
goto(1); until(focused, "One")
def move(source, target, fresh):
    run(f"""(() => {{
        const w = {second_dock}
        dock.moveWindows(w.sectionsById[{source}].items[0].windows, {target}, w.screen.name, {json.dumps(fresh)})
        return true
    }})()""")
def btop_location():
    client = next(c for c in clients() if c["class"] == "btop")
    return client["workspace"]["id"], client["monitor"]
output = next(m["id"] for m in ask("monitors") if m["name"] == "SECOND")
move(11, 16, True); until(btop_location, (16, output))
until(lambda: run(f"!!{second_dock}.sectionsById[16]"))
assert workspace() == 1 and current() == {first[0]: 1, "SECOND": 11}
move(16, 11, False); until(btop_location, (11, output))
run("dock.setOption('defaultSpaces', false)")
# Restoring the only window from a workspace recreates it on the
# original display, even when the menu is on the focused display.
goto(11); until(focused, "btop")
editor = window("editor", 12)
until(lambda: run("dock.focusedWindow?.ws"), 12)
ipc("minimize"); until(lambda: run("dock.minimizedWindows[0]?.originWs"), 12)
goto(11); until(lambda: all(w.get("id") != 12 for w in ask("workspaces")))
goto(1); until(focused, "One")
home = f'dock.dockWindows.find(w => w.screen.name === "{first[0]}")'
run(f"{home}.menus.openMinimized({home}.bodyItem, dock.minimizedWindows[0])")
until(menu); text("Restore to workspace 2 on SECOND")
key("Home", "Down", "Return")
until(focused, "editor")
until(current, {first[0]: 1, "SECOND": 12})
editor.terminate(); goto(11); until(focused, "btop")
goto(1); until(focused, "One")
# The workspace of a missing screen is still reachable on the remaining one.
unplug()
until(lambda: run('dock.windows.find(w => w.key === "btop")?.output'), first[0])
until(lambda: dict(run(apps)), {first[0]: ["foot", "btop"]})
click(app("foot")); until(focused, "One")
click(app("btop", 11)); until(focused, "btop")
click(app("foot")); until(focused, "One")
other.terminate(); until(lambda: dict(run(apps)), {first[0]: ["foot"]})
# Reuse the connector with a different app. No stale rows or duplicate docks.
connect()
dispatch('hl.dsp.focus({ monitor = "SECOND" })'); window("nvim", 12)
until(lambda: dict(run(apps)), {first[0]: ["foot"], "SECOND": ["nvim"]})
unplug()
until(lambda: dict(run(apps)), {first[0]: ["foot", "nvim"]})
click(app("foot")); until(focused, "One")
click(app("nvim", 12)); until(focused, "nvim")

# A crowded row queues work until the layout settles. Disconnecting its
# screen retires that model while the remaining dock takes over the row.
goto(1); run('dock.setOption("collapse", false)')
connect()
dispatch('hl.dsp.focus({ monitor = "SECOND" })'); goto(11)
for i in range(45):
    program("foot", "-o", "workers=1", "-a", f"extra-{i}", "sleep", "3600")
    if i % 6 == 5: until(lambda: sum(c["workspace"]["id"] == 11 for c in clients()), i + 1)
until(lambda: run(f"{second_dock}.sectionsById[11]?.items.length"), 45)
until(lambda: run(f"{second_dock}.overflowing"))
goto(1); away(); unplug()
until(lambda: run("dock.dockWindows[0].sectionsById[11]?.items.length"), 45)
ipc("menu"); until(lambda: shows("OverflowMenu"))
key("Escape"); until(menu, False)
