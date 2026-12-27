# DOCKSIDE_HZ=144 tests/desktop/run.sh measure-refresh
OPTIONS = dict(size=(1440, 900), settings=dict(autohide="off", motion="theme", layoutIcons=True,
                                             hover="scale", attention="pulse"))
import math
import statistics

hz = int(os.environ["DOCKSIDE_HZ"])
results = dict(dock="dockside", hz=hz, refresh={})


def display(scale):
    set_display(scale)
    if not shell:
        start()
    until(lambda: run("dock.dockWindows[0].pixelScale"), scale)
    pointer.w, pointer.h = run("[Quickshell.screens[0].width, Quickshell.screens[0].height]")
    assert (pointer.w * scale, pointer.h * scale) == tuple(2 * n for n in size)
    away(); sleep(.6)
    assert run("dock.duration(160) === 160 && dock.duration(220) === 220 && dock.dockWindows[0].animateSections")


def swaps(action, seconds):
    # No IPC or polling while an animation runs. The dock timestamps swaps
    # with Date.now(), on the same clock as the input timestamp.
    run("root.frames = []")
    began = time.time_ns() // 1_000_000
    action()
    sleep(seconds)
    frames = [t - began for t in run("root.frames") if t >= began]
    run("root.frames = null")
    assert len(frames) >= 3, f"missing animation: {frames}"
    return frames


def timing(name, values):
    p95 = sorted(values)[math.ceil(.95 * len(values)) - 1]
    print(f"{name}    median {statistics.median(values):.1f} ms    p95 {p95:.1f} ms    n={len(values)}", flush=True)
    return p95


def report(name, samples, duration, single_request=False):
    spans = [frames[-1] - frames[0] for frames in samples]
    first = timing(name + " to first swap", [frames[0] for frames in (samples[:1] if single_request else samples)])
    interval = timing(name + " frame interval", [b - a for frames in samples for a, b in zip(frames, frames[1:])])
    timing(name + " first to last swap", spans)
    # Allow for frame boundaries and scheduler jitter, but catch shortened motion.
    assert statistics.median(spans) >= .75 * duration, (name, spans)
    counts = [len(frames) for frames in samples]
    assert statistics.median(counts) >= .7 * hz * duration / 1000, (name, counts)
    return dict(first=first, interval=interval)


def resting():
    run("root.frames = []")
    sleep(.5)
    assert run("root.frames") == [], "dock kept swapping at rest"
    run("root.frames = null")


def attention(kind):
    run(f'dock.setOption("attention", "{kind}")')
    until(lambda: run("dock.config.attention"), kind)
    sleep(.4)
    address = run("dock.windows.find(w => w.ws === 1 && !w.focused).address")
    tracker = 'dock.children.find(i => named(i) === "Windows")'
    frames = swaps(lambda: run(f'{tracker}.checkAttention("urgent", "{address}")'), 5.2)
    assert run(f'dock.urgent["{address}"]') == "steady"
    resting()
    dispatch(f'hl.dsp.focus({{ window = "address:{address}" }})')
    until(lambda: not run(f'dock.urgent["{address}"]'))
    return frames


config('{ animations = { enabled = true }, input = { follow_mouse = 0 } }')
for ws in (1, 2, 3):
    for name in ("foot", "btop", "nvim"):
        window(name, ws, f"{name} {ws}")
goto(1)
for scale in (2, 1.5):
    display(scale)
    row = results["refresh"][f"{scale}x"] = {}
    icons = {name: app(name) for name in ("foot", "btop")}
    click(icons["foot"]); until(focused, "foot 1")
    focus = []
    for name in ("btop", "foot") * 4:
        point(icons[name]); sleep(.35)
        pointer.button(1); sleep(.04)
        # Finish after the 160 ms focus animation, before the separate
        # recentering animation can start after 350 ms away from the dock.
        focus.append(swaps(lambda: pointer.button(0), .3))
        assert focused() == f"{name} 1"
    row["focus"] = report("Button release", focus, 160)
    for style, action, duration in (("scale", "hover", 120), ("lift", "lift", 140)):
        run(f'dock.setOption("hover", "{style}")')
        until(lambda: run("dock.config.hover"), style)
        sleep(.35)
        hovers = []
        for name in ("btop", "foot") * 4:
            hovers.append(swaps(lambda: pointer.jump(*icons[name]), .26))
            assert shows("AppIcon", key=name, hovered=True, hoverStyle=style)
        row[action] = report(action.capitalize(), hovers, duration)
    # With follow_mouse disabled, give the client under the pointer a click
    # so the compositor sends the dock a leave before measuring folds.
    click((40, 40))
    until(lambda: not run("dock.dockWindows[0].engaged"))
    sleep(.6)

    folds = []
    for ws in (2, 3, 1) * 3:
        folds.append(swaps(lambda: goto(ws), .4))
        assert shows("Section", ws=ws, active=True) and len(rects("Section", collapsed=True)) == 2
    row["fold"] = report("Workspace switch", folds, 220)
    resting()

    # Use the same urgency path as the CPU workload. Check all four cycles
    # and the transition back to a still warning, then clear it before resizing.
    frames = attention("pulse")
    assert 4500 <= frames[-1] - frames[0] <= 5100, (frames[0], frames[-1])
    row["pulse"] = report("Attention pulse", [frames], 4800)
    # Three pairs of hops with a second at rest between them. Keep those
    # pauses out of the frame intervals and check each burst individually.
    hops = [[]]
    for frame in attention("bounce"):
        if hops[-1] and frame - hops[-1][-1] > 500: hops.append([])
        hops[-1].append(frame)
    assert len(hops) == 3 and all(600 <= h[-1] - h[0] <= 950 for h in hops), [(h[0], h[-1]) for h in hops]
    assert all(1650 <= b[0] - a[0] <= 1950 for a, b in zip(hops, hops[1:]))
    row["bounce"] = report("Bounce", hops, 810, single_request=True)
    assert ask("monitors")[0]["refreshRate"] == hz

with open(OUT + "/refresh.json", "w") as report_file:
    json.dump(results, report_file, indent=2)
