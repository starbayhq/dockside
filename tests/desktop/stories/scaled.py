# At 1.6x, an in-between scale, the squares of the apps button stay even.
OPTIONS = dict(size=(1920, 1080))
dispatch('(function() hl.monitor({ output = "%s", mode = "preferred", position = "auto", scale = 1.6 }) return hl.dsp.no_op() end)()'
         % ask("monitors")[0]["name"])
until(lambda: ask("monitors")[0]["scale"], 1.6)
window("foot", 1, "One"); start()
# The virtual pointer takes coordinates relative to the logical screen.
pointer.w, pointer.h = run("[Quickshell.screens[0].width, Quickshell.screens[0].height]")
away()


def runs(line):
    """The lengths of the light and dark stretches of a row or column, without the ends."""
    found, was = [], None
    for light in (sum(p) > 380 for p in line):
        if light == was: found[-1] += 1
        else: found.append(1)
        was = light
    return found[1:-1]


def button():
    x, y = (round(v * 1.6) for v in spot("AppsButton"))
    head, data = subprocess.run(["grim", "-t", "ppm", "-"], capture_output=True, check=True).stdout.split(b"\n255\n", 1)
    wide = int(head.split()[1])
    def pixel(x, y): return data[(y * wide + x) * 3:][:3]
    return (runs([pixel(at, y) for at in range(x - 32, x + 33)]), runs([pixel(x, at) for at in range(y - 32, y + 33)]))


def dividers(axis):
    scale = run("dock.dockWindows[0].pixelScale")
    lines = rects("", ratio=scale)
    assert lines and abs(scale - 1.6) < .001
    for line in lines:
        start, width = line[axis] * scale, line[axis + 2] * scale
        assert abs(start - round(start)) < .001 and abs(width - 2) < .001, line


for size in range(32, 41):
    run(f"dock.setOption('iconSize', {size})"); spot("AppsButton"); sleep(.2)
    dividers(0)
    for squares in button():
        assert len(squares) == 5 and len(set(squares[::2])) == 1 and len(set(squares[1::2])) == 1, (size, squares)

# A stack uses the original images at fractional scale. It still opens at
# its displayed position, including on a vertical dock.
window("htop", 1, "Two"); goto(2); away()
until(lambda: shows("IconStack", shown=2))
run("dock.setOption('position', 'left')")
until(lambda: run("dock.position"), "left")
click(spot("IconStack")); until(workspace, 1)
click(app("foot")); until(focused, "One")
dividers(1)
