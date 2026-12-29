# Letting go after the target changed must not reorder the wrong row.
OPTIONS = dict(size=(642, 360), settings=dict(collapse=False, motion="reduced", previews=False, folders=[]))
config('{ cursor = { no_warps = true }, input = { follow_mouse = 0 } }')
for n in (1, 3, 4, 2): window(f"home{n}", n)
goto(2); away(); start()
before = spaces()


def move(drop):
    drag(spot("Digit", text="1"), spot("Section", ws=2), drop=drop)


# First the neighbor shrinks. Then a window closes without removing
# any icons. Either can interrupt the pointer grab.
for separate in (True, False):
    extras = [window(f"extra{n}" if separate else "home2", 2) for n in range(3)]
    until(lambda: query("windowCount"), 7)
    move(False)
    until(lambda: run("dock.dockWindows[0].workspaceDrag.held && dock.dockWindows[0].workspaceDrag.to === 1"))
    for extra in extras: extra.kill()
    until(lambda: query("windowCount"), 4)
    until(lambda: run("!dock.dockWindows[0].dragging"))
    pointer.button(0); away()
    stays(spaces, before, .35)

# A bar resizing the dock can change the destination on release even
# when the pointer hasn't moved at all.
move(False)
until(lambda: run("dock.dockWindows[0].workspaceDrag.to"), 1)
run('root.bar = { position: "right", barSize: 64 }')
until(lambda: run("!dock.dockWindows[0].dragging"))
pointer.button(0); away()
stays(spaces, before, .35)
run("root.bar = null")
until(lambda: run("dock.dockWindows[0].availableLength"), 642)

# The next drag still works.
move(True)
until(spaces, {"1": ["home2"], "2": ["home1"], "3": ["home3"], "4": ["home4"]})
