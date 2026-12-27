# A warning can arrive and settle while the icon already has a hover glow.
OPTIONS = dict(settings=dict(hover="glow", attention="pulse", motion="theme"))
config('{ animations = { enabled = true }, input = { follow_mouse = 0 } }')
terminal = window("foot", 1, "One")
window("htop", 1, "Two")
goto(1); away(); start()
until(lambda: run("dock.animates"))
until(focused, "Two")
point(app("foot"))


def glow(opacity):
    return shows("", resting=opacity, opacity=opacity)


def swaps():
    run("root.frames = []")
    sleep(.35)
    return run("root.frames.length")


until(lambda: glow(.28))
tracker = 'dock.children.find(i => named(i) === "Windows")'
address = 'dock.windows.find(w => w.key === "foot").address'
run(f'{tracker}.checkAttention("urgent", {address})')
until(lambda: shows("AppIcon", key="foot", urgency="pulse"))
assert swaps() > 2
# A bounce pauses for a second between hops. The ordinary hover glow
# must stay steady during the pause, even after switching mid-pulse.
run('dock.setOption("attention", "bounce")')
until(lambda: glow(.28) and shows("Bounce"))
sleep(1)
assert swaps() == 0
run('dock.setOption("attention", "pulse")')
until(lambda: shows("AppIcon", key="foot", urgency="pulse", pulses=True))
assert swaps() > 2
# Disabling motion mid-cycle keeps the steady warning. Restore motion
# while the request is still fresh and let it finish on its own.
run('dock.setOption("motion", "off")')
until(lambda: not run("dock.animates") and glow(.3))
sleep(.3)
assert swaps() == 0
run('dock.setOption("motion", "theme")')
until(lambda: run("dock.animates"))
assert swaps() > 2
until(lambda: shows("AppIcon", key="foot", urgency="steady") and glow(.3))
sleep(.3)
assert swaps() == 0
run(f'{tracker}.checkAttention("activewindowv2", {address})')
until(lambda: glow(.28))

# Once the pointer leaves, a single live warning can reuse the rest of
# the card. Re-entering its original hit target must keep the pulse alive.
away()
panel = "dock.dockWindows[0]"
until(lambda: run(f"!{panel}.engaged && {panel}.centering === 1"))
where = app("foot")
run(f'{tracker}.checkAttention("activewindowv2", {tracker}.focusedWindow.address)')
run(f'{tracker}.checkAttention("urgent", {address})')
until(lambda: run(f"{panel}.pulseIcon?.key"), "foot")
assert app("foot") == where and swaps() > 2
warning = rect("", resting=.3)
pointer.jump(*where)
until(lambda: shows("AppIcon", key="foot", hovered=True, urgency="pulse"))
assert run(f"!{panel}.pulseIcon") and rect("", resting=.3) == warning and swaps() > 2
# Acknowledging it mid-pulse restores the ordinary, still hover glow.
run(f'{tracker}.checkAttention("activewindowv2", {address})')
until(lambda: glow(.28))
sleep(.3)
assert swaps() == 0 and glow(.28)
run("root.frames = null")
away()
until(lambda: not glow(.28))

# At the largest size, the name, lift, bounce and an enlarged badge
# still have to fit in the smaller horizontal panel together.
run('dock.setOption("iconSize", 64)')
run('dock.setOption("hover", "lift")')
run('dock.setOption("attention", "bounce")')
until(lambda: run("dock.dockWindows[0].iconSize"), 64)
# Let the row finish recentering after leaving the previous hover.
until(lambda: run("!dock.dockWindows[0].engaged && dock.dockWindows[0].centering === 1"))
# A badge can arrive during the lift. Reverse twice and check the badge
# follows the artwork, while the area that takes the click stays put.
target = app("foot")
pointer.jump(*target); sleep(.04)
ipc("agent", "lift", "waiting", str(terminal.pid))
until(lambda: shows("AgentBadge", state="waiting"))
pointer.jump(40, 40); sleep(.25)
rest = rect("AgentBadge")[1]
pointer.jump(*target); sleep(.05)
pointer.jump(40, 40); sleep(.05)
pointer.jump(*target); sleep(.25)
_, top, _, depth = layers()["dockside"]
assert top <= rect("NameTip")[1]
_, y, _, size = rect("AgentBadge")
assert abs(rest - y - 12) < .1 and app("foot") == target
run(f'{tracker}.checkAttention("activewindowv2", {tracker}.focusedWindow.address)')
run(f'{tracker}.checkAttention("urgent", {address})')
peak = until(lambda: (at := rects("AgentBadge")[0][1]) < y - 20 and at)
assert peak - size * .125 >= top and layers()["dockside"][3] == depth
pointer.jump(40, 40)
run(f'{tracker}.checkAttention("activewindowv2", {address})')
until(lambda: abs(rects("AgentBadge")[0][1] - rest) < .1)
