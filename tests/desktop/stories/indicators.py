# The centered focus bar gains two neighbors and a launch dot. Their order,
# gaps and center stay the same when the user moves the dock to another edge.
OPTIONS = dict(settings=dict(hover="scale", folders=[]))
config('{ animations = { enabled = true }, input = { follow_mouse = 0 } }')
one = window("foot", 1, "One")
start()
until(lambda: run("dock.animates"))


def check(count, vertical=False, launching=False):
    icon = rect("AppIcon", key="foot")
    marks = [rect("", position=i, bar=i == count - 1) for i in range(count)]
    if launching: marks.append(rect("LaunchDot", launching=True))
    along, across = (1, 0) if vertical else (0, 1)
    for i, mark in enumerate(marks):
        assert mark[along+2] == (10 if i == count - 1 else 4), marks
        assert mark[across+2] == 4 and mark[across] == marks[0][across], marks
        if i: assert mark[along] == marks[i-1][along] + marks[i-1][along+2] + 3, marks
    center = marks[0][along] + marks[-1][along] + marks[-1][along+2]
    assert abs(center - 2 * icon[along] - icon[along+2]) < .1, (icon, marks)


check(1)
# Interrupt the hover animation, then let each endpoint settle.
where = app("foot")
side = rect("SmoothIcon")[2]
pointer.jump(*where); sleep(.04); pointer.jump(40, 40); sleep(.18)
assert abs(rect("SmoothIcon")[2] - side) < .1
point(where); sleep(.18)
assert abs(rect("SmoothIcon")[2] - 1.15 * side) < .1
away(); sleep(.18)
assert abs(rect("SmoothIcon")[2] - side) < .1
two = window("foot", 1, "Two"); until(focused, "Two"); sleep(.3); check(2)
three = window("foot", 1, "Three"); until(focused, "Three"); sleep(.3); check(3)
run("dock.trackLaunch('foot')")
check(3, launching=True)
run("dock.setOption('position', 'left')")
until(lambda: run("dock.position === 'left'")); sleep(.4)
check(3, vertical=True, launching=True)
four = window("foot", 1, "Four")
until(lambda: not shows("LaunchDot")); sleep(.3); check(3, vertical=True)
for p in (four, three, two): p.kill()
until(lambda: len(clients()), 1); sleep(.3)
check(1, vertical=True)

# A lone mark reverses twice. The new launch dot can arrive while the bar
# is still growing, and takes its place at the usual distance.
other = window("htop", 1, "Other"); until(focused, "Other"); sleep(.3)
addresses = {c["title"]: c["address"] for c in clients()}


def focus(title):
    dispatch(f'hl.dsp.focus({{ window = "address:{addresses[title]}" }})')


run("root.frames = []")
focus("One"); sleep(.06); focus("Other"); sleep(.06); focus("One")
until(focused, "One"); sleep(.3)
assert run("root.frames.length") >= 5
run("root.frames = null")
check(1, vertical=True)
focus("Other"); until(focused, "Other"); sleep(.25)
focus("One"); sleep(.04); run("dock.trackLaunch('foot')")
until(focused, "One"); sleep(.3)
check(1, vertical=True, launching=True)
run('dock.setOption("position", "bottom")')
until(lambda: run("dock.position"), "bottom"); sleep(.4)
check(1, launching=True)
