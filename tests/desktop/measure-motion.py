# Full-speed animations, with real clicks, on an isolated display.
#   tests/desktop/run.sh measure-motion
OPTIONS = dict(size=(1440, 900), settings=dict(autohide="off", motion="theme", layoutIcons=True,
                                             folders=[dict(path="~/Downloads", display="stack")]))
import math
import statistics


def timing(name, samples):
    p95 = sorted(samples)[math.ceil(len(samples) * .95) - 1]
    print(f"{name}    median {statistics.median(samples):.1f} ms    p95 {p95:.1f} ms    n={len(samples)}", flush=True)


for i in range(300): put(f"Downloads/file-{i}.txt")
for ws in range(1, 7):
    for key in ("nvim", "btop", "htop", "foot"):
        window(key, ws, f"{key} {ws}", run=("bash", "--noprofile", "--norc", "-i"))
goto(1); away()
config('{ animations = { enabled = true }, input = { follow_mouse = 0 } }')
start()
until(lambda: run("dock.duration(160) === 160 && dock.dockWindows[0].animateSections && dock.windows.length === 24"))
sleep(1)
click(app("foot")); until(focused, "foot 1")

# Let hover settle before releasing the button. Pair the release with the
# first swap and take frame intervals only within this focus animation.
latency, intervals = [], []
icons = {key: app(key) for key in ("btop", "foot")}
for key in ("btop", "foot") * 8:
    point(icons[key]); sleep(.35)
    pointer.button(1); sleep(.04)
    run("root.frames = []")
    released = time.time_ns() // 1_000_000
    pointer.button(0)
    sleep(.3)
    assert focused() == f"{key} 1"
    frames = [n for n in run("root.frames") if n >= released]
    run("root.frames = null")
    assert len(frames) > 1, f"missing focus animation: {frames}"
    latency.append(frames[0] - released)
    intervals.extend(b - a for a, b in zip(frames, frames[1:]))
timing("Button release to first swap", latency)
timing("Focus frame interval", intervals)
away(); sleep(.7)


def churn():
    for i in range(24):
        goto(i % 6 + 1); sleep(.12)
    goto(1); sleep(.5)
    for i in range(6):
        p = window("extra-" + str(i), 1, "Another")
        sleep(.25); p.kill(); until(lambda: len(clients()), 24); sleep(.25)
    until(lambda: run("dock.windows.length === 24 && dock.dockWindows[0].bodyItem.width === dock.dockWindows[0].fit.width"))


for cycle in range(5): measure_render(f"Cycle {cycle + 1}", churn)


# The rows are warm now. Measure interrupted and complete folds separately
# from launches. Keep frame sampling out of the CPU measurements.
def switch_rows(count, interval):
    for i in range(count):
        began = time.monotonic()
        goto((i + 1) % 6 + 1)
        sleep(max(0, interval - (time.monotonic() - began)))
    sleep(.4)


assert run("dock.duration(220) === 220 && dock.dockWindows[0].animateSections")
measure_render("24 rapid switches", lambda: switch_rows(24, .12))
measure_render("12 settled switches", lambda: switch_rows(12, .34))
intervals = []
for ws in (2, 3, 4, 5, 6, 1):
    run("root.frames = []")
    goto(ws); sleep(.4)
    frames = run("root.frames")
    run("root.frames = null")
    assert len(frames) > 1 and shows("Section", ws=ws, active=True), (ws, frames)
    intervals.extend(b - a for a, b in zip(frames, frames[1:]))
timing("Workspace frame interval", intervals)
assert run("dock.duration(160) === 160 && dock.dockShown")
click(icons["foot"]); until(focused, "foot 1"); away(); sleep(5)
measure_render("Terminal idle 60 s", lambda: sleep(60))
assert focused() == "foot 1" and run("dock.dockShown")
run("dock.setOption('autohide', 'always')")
until(lambda: run("!dock.dockShown")); sleep(2)
measure_render("Hidden idle 12 s", lambda: sleep(12))
assert not run("dock.dockShown")
