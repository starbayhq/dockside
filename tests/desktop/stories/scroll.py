# Scroll through a workspace in icon order, including each window of an app.
OPTIONS = dict(settings=dict(defaultSpaces=True))
window("foot", 1, "Shell"); window("htop", 1); window("foot", 1, "Logs")
window("nvim", 2); away(); start()


def number(ws):
    return spot("Digit", text=str(ws))


def step(direction, title):
    pointer.wheel(direction)
    until(focused, title, 2)
    until(lambda: run("dock.focusedWindow?.toplevel.title"), title)
    assert ask("cursorpos") == here


# A half step doesn't follow the pointer to the next number or survive
# reversing direction. Two halves on the same number advance one window.
point(number(1)); pointer.finger(7.5)
stays(focused, "nvim", .15)
point(number(2)); point(number(1))
until(lambda: shows("Preview", ws=1))
here = ask("cursorpos")
for distance in (7.5, -7.5, 7.5):
    pointer.finger(distance)
    stays(focused, "nvim", .15)
pointer.finger(7.5)
until(focused, "Shell")
assert ask("cursorpos") == here
until(lambda: not shows("Preview"))
step(1, "Logs")
step(1, "htop")
step(1, "Shell")
step(-1, "htop")

# Deliver two steps without waiting for the first focus reply.
run("""(() => {
    const section = dock.dockWindows[0].sectionsById[1]
    dock.cycleWorkspace(section, 1, true)
    dock.cycleWorkspace(section, 1, true)
    return true
})()""")
until(focused, "Logs")
assert ask("cursorpos") == here

# A number with no windows cannot switch workspaces. Clicking still can.
point(number(3)); pointer.wheel(1)
stays(workspace, 1, .2)
click(number(3)); until(workspace, 3)

# On a side dock the same gesture can enter at the last window.
away()
run('dock.setOption("position", "right")')
until(lambda: run("dock.dockWindows[0].vertical"))
point(number(1))
until(lambda: shows("Preview", ws=1))
here = ask("cursorpos")
step(-1, "htop")
step(-1, "Logs")
