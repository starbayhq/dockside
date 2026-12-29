# Only the resting dock needs the space. A floating window near a corner
# can clear the whole row, or reach it from the neighboring monitor.
OPTIONS = dict(size=(960, 540), settings=dict(autohide="smart", motion="reduced", folders=[]))
config('{ input = { follow_mouse = 0 }, cursor = { no_warps = true } }')
away(); start()
window("foot", 1)
until(lambda: run("dock.windows[0]?.pid"))
dispatch('hl.dsp.window.float({ action = "on" })')
dispatch('hl.dsp.window.resize({ x = 160, y = 128, exact = true })')


def move(x, y):
    dispatch(f'hl.dsp.window.move({{ x = {x}, y = {y} }})')
    until(lambda: run("dock.places[0]?.at"), [x, y])


def shown(): return run("dock.dockWindows[0].shown")


# Adding a pin makes the left end overlap. The row must still be able
# to shrink and uncover itself while that end is tucked away.
move(250, 405); until(shown)
run('dock.togglePin("btop")'); until(shown, False)
run('dock.togglePin("btop")'); until(shown)

for edge, corner, middle in (
    ("bottom", (12, 405), (400, 405)),
    ("top", (772, 4), (400, 4)),
    ("right", (794, 6), (794, 206)),
    ("left", (8, 405), (8, 206)),
):
    run(f'dock.setOption("position", "{edge}")')
    until(lambda: run("dock.position"), edge)
    move(*corner)
    until(lambda: run("!dock.dockWindows[0].revealed"))
    assert shown()
    move(*middle); until(shown, False)

# Reach the left edge of SECOND while the center of the window is on
# the first output. Switching away on the first must clear the second.
first = ask("monitors")[0]["name"]
put(".local/state/omarchy/monitors/workspaces", f"0\t{first}\tone\n1\tSECOND\ttwo\n")
subprocess.run(["hyprctl", "output", "create", "headless", "SECOND"], stdout=subprocess.DEVNULL, check=True)
until(lambda: run("dock.dockWindows.length === 2 && dock.dockWindows.every(w => w.ready)"))
dispatch('hl.dsp.focus({ monitor = "SECOND" })'); goto(11)
dispatch(f'hl.dsp.focus({{ monitor = "{first}" }})'); goto(1); until(focused, "foot")
dispatch('hl.dsp.window.resize({ x = 320, y = 180, exact = true })')
move(750, 180)
assert clients()[0]["workspace"]["id"] == 1


def visible(): return run("dock.dockWindows.filter(w => w.shown).map(w => w.screen.name).sort()")


until(visible, [first])
goto(2); until(visible, sorted([first, "SECOND"]))
goto(1); until(visible, [first])
move(410, 180); until(visible, sorted([first, "SECOND"]))

# Rotate that screen, scale it to 1.5x and put it left of the first.
# The compositor can do all three without reconnecting the output.
def screen_area():
    return run("""(() => {
        const a = dock.dockWindows.find(w => w.screen.name === "SECOND").area
        return [a.x, a.y, a.width, a.height]
    })()""")


dispatch('''(function()
    hl.monitor({ output = "SECOND", mode = "1920x1080@60", position = "-720x-320", scale = 1.5, transform = 1 })
    return hl.dsp.no_op()
end)()''')
until(screen_area, [-720, -320, 720, 1280])
dispatch('hl.dsp.window.move({ workspace = "11", follow = true })')
dispatch('hl.dsp.window.resize({ x = 240, y = 180, exact = true })')
move(-710, 230); until(visible, [first])
move(-706, -274); until(visible, sorted([first, "SECOND"]))
run('dock.setOption("position", "bottom")')
move(-488, 775); until(visible, [first])
