# A pulsing icon must stay live above a cached vertical dock. Exercise
# a second independent request and closing the icon during its animation.
OPTIONS = dict(settings=dict(position="right", autohide="off", motion="theme", attention="pulse"))
config('{ animations = { enabled = true }, input = { follow_mouse = 0 } }')
first = window("foot", 1)
window("btop", 1)
window("htop", 1)
away(); start()
until(focused, "htop")
panel = "dock.dockWindows[0]"
tracker = 'dock.children.find(i => named(i) === "Windows")'


def request(key, event="urgent"):
    address = f'dock.windows.find(w => w.key === "{key}").address'
    run(f'{tracker}.checkAttention("{event}", {address})')


def cached():
    return run(f'{panel}.pulseIcon?.key ?? ""')


def picture_at(point):
    x, y = point
    crop = f"{round(x) - 21},{round(y) - 21} 42x42"
    return subprocess.run(["grim", "-g", crop, "-t", "ppm", "-"], check=True,
                          capture_output=True).stdout.split(b"\n255\n", 1)[1]


until(lambda: run(f"{panel}.animateSections"))
where = app("foot")
request("foot")
until(cached, "foot")
# Render-thread opacity isn't reflected in QML mid-cycle. Actual pixels
# around the icon must change even if the window is still swapping frames.
samples = []
for _ in range(4):
    samples.append(picture_at(where))
    sleep(.16)
assert sum(max(values) - min(values) > 5 for values in zip(*samples)) > 100
request("btop")
until(lambda: len(rects("AppIcon", urgency="pulse")) == 2)
assert not cached() and len(rects("", resting=.3)) == 2
request("btop", "activewindowv2")
until(cached, "foot")
assert app("foot") == where
first.kill()
until(lambda: not shows("AppIcon", key="foot"))
assert not cached() and not shows("", resting=.3)
assert run(f"{panel}.artLayer.children.length") == 0
