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
apps = 'dock.dockWindows.map(w => [w.screen.name, [].concat(...w.sections.map(s => s.items.map(i => i.key)))]).sort()'
until(lambda: dict(run(apps)), {first[0]: ["foot"], "SECOND": ["btop"]})
# A kept app that is open on one is at the front of the other, and leads there.
run("dock.togglePin('btop')"); front = "dock.dockWindows.map(w => [w.screen.name, w.pins])"
until(lambda: dict(run(front)), {first[0]: ["btop"], "SECOND": []}); goto(1); until(focused, "One"); sleep(.4)
picture("kept on two"); run("dock.openPin('btop', 1)"); until(focused, "btop"); run("dock.togglePin('btop')")
# The workspace of a missing screen is still reachable on the remaining one.
unplug()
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
