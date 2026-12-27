# The apps grid and window pictures animate independently of their hit targets.
OPTIONS = dict(settings=dict(motion="theme", folders=[], minimizedPreviews=True))
config('{ animations = { enabled = true }, input = { follow_mouse = 0 } }')
window("foot", 1); window("htop", 2)
goto(1); away(); start()
until(lambda: run("dock.animates"))

button = rect("AppsButton")
target = spot("AppsButton")
rest = rect("Grid", columns=3)[2]
run("root.frames = []")
pointer.jump(*target)
sleep(.3)
assert run("root.frames.length") > 2
run("root.frames = null")
assert abs(rect("Grid", columns=3)[2] - rest * 1.15) < .1
assert rect("AppsButton") == button
# Reverse the shrink while it is in flight, then let both ends settle.
pointer.jump(40, 40); sleep(.04); pointer.jump(*target); sleep(.3)
assert abs(rect("Grid", columns=3)[2] - rest * 1.15) < .1
away(); sleep(.25)
assert rect("Grid", columns=3)[2] == rest

# A live view fades in over its icon. The same thing happens with stills
# on the dock, including when the user changes the setting during a fade.
point(spot("Section", ws=2))
until(lambda: shows("", hasContent=True, blended=True, opacity=1))
away(); until(lambda: not shows("Preview"))
ipc("minimize")
until(lambda: shows("MinimizedTile", pictured=True))
for motion in ("theme", "reduced", "off"):
    run(f"dock.setOption('motion', '{motion}')")
    run("dock.setOption('minimizedPreviews', false)")
    until(lambda: shows("MinimizedTile", pictured=False))
    run("dock.setOption('minimizedPreviews', true)")
    until(lambda: shows("MinimizedTile", pictured=True) and shows("Image", cache=False, opacity=1))
    sleep(.2)
run("dock.setOption('minimizedPreviews', false)")
until(lambda: shows("MinimizedTile", pictured=False) and not shows("Image", cache=False))
