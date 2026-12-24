# At 1.6x, an in-between scale, the squares of the apps button stay even.
OPTIONS = dict(size=(1920, 1080))
dispatch('(function() hl.monitor({ output = "%s", mode = "preferred", position = "auto", scale = 1.6 }) return hl.dsp.no_op() end)()'
         % ask("monitors")[0]["name"])
until(lambda: ask("monitors")[0]["scale"], 1.6)
window("foot", 1, "One"); start(); away()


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


for size in range(32, 41):
    run(f"dock.setOption('iconSize', {size})"); spot("AppsButton"); sleep(.2)
    for squares in button():
        assert len(squares) == 5 and len(set(squares[::2])) == 1 and len(set(squares[1::2])) == 1, (size, squares)
