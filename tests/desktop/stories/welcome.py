# The first-run choices have to stack in Polish. Even with a large dock
# and a bar on a short screen the explanation and buttons stay reachable.
OPTIONS = dict(size=(300, 300), settings=dict(onboardingSeen=False, position="top", iconSize=64, motion="reduced"), language="pl")
put("bin/omarchy", """#!/bin/bash
case "$*" in "dock visibility") echo always ;; "dock background") echo auto ;; "plugin list --json") echo '[{"id":"omarchy.dock","enabled":true}]' ;; *) exit 1 ;; esac
""", 0o755)
put("bin/omarchy-shell", '#!/bin/bash\n[[ "$*" == "omarchy.dock refresh" ]]\n', 0o755)

away(); start()
until(lambda: shows("Welcome"))
run('root.bar = { position: "bottom", barSize: 26 }')


def part(name): return rect("", objectName="welcome" + name)


def bottom(name):
    _, y, _, height = part(name)
    return y + height


for edge in ("top", "right"):
    if edge == "right":
        # Settings can change during the welcome without restarting it.
        run('dock.setOption("position", "right")')
        until(lambda: run("dock.position"), "right")
    x, y, w, h = rect("Welcome")
    assert x >= 0 and y >= 0 and x + w <= 300 and y + h <= 274
    sx, sy, sw, sh = part("Scroll")
    assert sh > 0
    point(sx + sw / 2, sy + sh / 2)
    pointer.wheel(-25); until(lambda: part("Body")[1] == sy)
    picture(edge + "-message")
    pointer.wheel(25)
    until(lambda: bottom("Keep") <= sy + sh)
    assert part("Primary")[1] >= sy
    picture(edge + "-choices")

click(spot("", objectName="welcomeKeep"))
until(lambda: saved().get("onboardingSeen"))
until(lambda: not shows("Welcome"))
