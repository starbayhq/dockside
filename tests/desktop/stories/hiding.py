# Smart hiding, fullscreen, and the pointer at the edge.
OPTIONS = dict(settings=dict(autohide="smart"))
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

# Without hiding, only a fullscreen window covers it.
save(autohide="off", onboardingSeen=True); until(up)
gap = clients()[0]["size"][1]; until(lambda: clients()[0]["size"][1] < 520)
dispatch('hl.dsp.window.fullscreen({ mode = "fullscreen" })'); until(up, False)
dispatch('hl.dsp.window.fullscreen({ mode = "fullscreen" })'); until(up)
