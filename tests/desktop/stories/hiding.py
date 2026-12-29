# Smart hiding, fullscreen, and the pointer at the edge.
OPTIONS = dict(settings=dict(autohide="smart", motion="reduced"))
start(); goto(1)
def up(): return run("dock.dockWindows[0].shown")
until(up); sleep(.5)
window("foot", 1); until(up, False); sleep(.4); picture("hidden")
# The edge brings it back while the pointer is on it.
point(480, 538); until(up); point(spot("AppsButton")); stays(up, True, 1.2); picture("revealed")
away(); until(up, False)
# Its menu keeps it up.
point(480, 538); until(up); open_menu(spot("AppsButton")); point(480, 200); stays(up, True, 1.2)
key("Escape"); until(up, False)
# A workspace without windows shows it.
goto(2); until(up); goto(1); until(up, False)

# Visit a covered workspace and replace an app there while the dock is
# tucked away. Its first reveal must show the current apps and focus.
other = window("nvim", 3)
until(up, False)
until(lambda: run("dock.windows.length === 2 && dock.windows.every(w => w.pid > 1)"))
# Switching between covered, tiled workspaces should leave the panel idle.
sleep(.6); run("root.frames = []")
goto(1); until(lambda: run("dock.activeWs"), 1); until(up, False)
goto(3); until(lambda: run("dock.activeWs"), 3); until(up, False)
sleep(.2); assert run("root.frames") == []
run("root.frames = null")
latest = window("htop", 3)
# The narrow gap between two tiled windows can't fit even one button.
until(lambda: run("dock.places.filter(p => p.ws === 3 && p.size).length"), 2)
until(lambda: run("dock.dockWindows[0].deferRows"))
other.terminate()
until(lambda: run("dock.windows.map(w => w.key).sort()"), ["foot", "htop"])
until(lambda: run("!dock.placingWindows && dock.windows.every(w => w.pid > 1)"))
assert not up()
point(480, 538); until(up)
until(lambda: shows("Section", ws=3, active=True))
until(lambda: shows("AppIcon", key="htop", ws=3, marks=dict(count=1, bar=0)))
assert not shows("AppIcon", key="nvim")
away(); until(up, False)
goto(1); latest.terminate(); until(lambda: len(clients()), 1); until(up, False)

# Without hiding, only a fullscreen window covers it.
save(autohide="off", onboardingSeen=True); until(up)
gap = clients()[0]["size"][1]; until(lambda: clients()[0]["size"][1] < 520)
dispatch('hl.dsp.window.fullscreen({ mode = "fullscreen" })'); until(up, False)
dispatch('hl.dsp.window.fullscreen({ mode = "fullscreen" })'); until(up)

# A floating window that is moved about: Hyprland doesn't say so.
save(autohide="smart", onboardingSeen=True); until(up, False)
dispatch('hl.dsp.window.float({ action = "on" })')
dispatch('hl.dsp.window.resize({ x = 320, y = 180, exact = true })'); dispatch('hl.dsp.window.move({ x = 300, y = 50 })')
until(up); sleep(.5); dispatch('hl.dsp.window.move({ x = 300, y = 335 })'); until(up, False); picture("under a floating one")
dispatch('hl.dsp.window.move({ x = 300, y = 50 })'); until(up)
# Without one there is nothing to look for.
dispatch('hl.dsp.window.float({ action = "off" })'); until(up, False); until(lambda: run("dock.windows[0].source.lastIpcObject.floating"), False)

# Moved while nobody asked where it is: smart hiding starts with where it is now.
save(autohide="always", onboardingSeen=True); sleep(.5)
dispatch('hl.dsp.window.float({ action = "on" })'); dispatch('hl.dsp.window.move({ x = 300, y = 50 })'); sleep(.5)
save(autohide="smart", onboardingSeen=True); until(up)
dispatch('hl.dsp.window.move({ x = 300, y = 335 })'); until(up, False)

# The Quake console drops down over the normal workspace. Only the
# edge it covers should hide, and closing it must restore the dock.
dispatch('hl.dsp.window.move({ x = 300, y = 4 })'); until(up)
run('dock.setOption("position", "top")'); until(up, False)
dispatch('hl.dsp.window.move({ workspace = "special:qconsole", follow = false })')
until(lambda: "special:qconsole" in spaces()); until(up)
dispatch('hl.dsp.workspace.toggle_special("qconsole")'); until(up, False)
run('dock.setOption("position", "bottom")')
until(lambda: run("dock.position"), "bottom")
until(lambda: run("!dock.dockWindows[0].covered && !dock.dockWindows[0].revealed"))
assert up()
dispatch('hl.dsp.window.fullscreen({ mode = "fullscreen" })')
until(lambda: run("dock.dockWindows[0].fullscreen")); assert not up()
dispatch('hl.dsp.workspace.toggle_special("qconsole")'); until(up)
