# What the dock costs, with 24 windows on six workspaces and a folder of 300
# files. Close other programs first, and compare the middle of a few runs.
#   tests/desktop/run.sh measure
#   tests/desktop/run.sh measure-stock
OPTIONS = dict(settings=dict(autohide="off", folders=[dict(path="~/Downloads", display="stack")]))
import glob

stock = os.environ.get("MEASURE_STOCK") == "1"
frames = os.environ.get("MEASURE_FRAMES") == "1"
layer = "omarchy-dock" if stock else "dockside"
results = {"dock": layer}
print("Measuring", layer)
measurement_shell()

for i in range(300): put(f"Downloads/file-{i}.txt")
apps = [os.path.basename(p)[:-8] for p in sorted(glob.glob("/usr/share/applications/*.desktop")) if "NoDisplay=true" not in open(p, errors="ignore").read()][:14]
for i in range(24): window(apps[i % len(apps)], i % 6 + 1, f"Window {i}")
goto(1); sleep(1)


def say(what, value, unit): print(f"{what:<34}{value:9.2f} {unit}", flush=True)


def measure(what, times, step, every):
    before = run("root.swaps") if frames else cost()
    for i in range(times):
        began = time.monotonic(); step(i); sleep(max(0, every - (time.monotonic() - began)))
    sleep(0.6)
    if frames:
        swaps = run("root.swaps") - before
        print(f"{what:<34}{swaps:9d} swaps", flush=True)
        return swaps
    used = cost() - before
    say(what, used / times, "ms")
    return used


began = time.monotonic(); start(wait=False)
while layer not in layers():
    assert shell.poll() is None and time.monotonic() - began < 10, "the dock did not start"
    sleep(0.005)
if not frames: say("Until it shows", (time.monotonic() - began) * 1000, "ms")
sleep(5)
if not frames: say("Processor time to start", cost(), "ms")
count = run("dock.item.items.reduce((n, i) => n + i.windows.length, 0)" if stock else "dock.item.windows.length")
assert count == 24, f"the dock recognized {count} of 24 windows"
visible = "dock.item.dockOn(Quickshell.screens[0]).contentShown" if stock else "dock.item.dockShown"
assert run(visible), "the dock should be visible during the workload"
if frames:
    assert run("root.swaps") > 0, "the frame counter missed the dock appearing"
else:
    before = cost(); sleep(5)
    results["idle"] = (cost() - before) / 5
    say("Processor time a second, at rest", results["idle"], "ms")
    say("Memory of its own", memory(), "MiB")


def open_and_close(i):
    p = window(apps[i % len(apps)], 2, "Another"); sleep(0.2); p.kill(); until(lambda: len(clients()), 24)


def workload(shown):
    goto(1); sleep(1)
    assert run(visible) == shown, "unexpected visibility before workload"
    here = [c["address"] for c in clients() if c["workspace"]["id"] == 1]
    assert len(here) == 4
    focus = measure("Window focus request", 60, lambda i: dispatch(f'hl.dsp.focus({{ window = "address:{here[i % len(here)]}" }})'), 0.04)
    switch = measure("Workspace focus request", 40, lambda i: goto((i + 1) % 5 + 1), 0.15)
    goto(2); sleep(0.5)
    launch = measure("A window opened and closed", 12, open_and_close, 0.5)
    assert run(visible) == shown, "unexpected visibility after workload"
    total = focus + switch + launch
    if frames:
        print(f"Frame swaps for 112 actions       {total:9d}", flush=True)
        return
    say("Processor time for 112 actions", total, "ms")
    results["visible" if shown else "hidden"] = dict(focus=focus, switch=switch, launch=launch, total=total)


print("Visible")
workload(True)
if not frames:
    results["private"] = memory()
    say("Memory of its own, after that", results["private"], "MiB")
print("Hidden by tiled windows")
point(480, 100)
run("root.visibility = 'first-app'" if stock else "dock.item.setOption('autohide', 'smart')")
workload(False)
if not frames:
    # Hidden, with a terminal in front, where a coding agent could start.
    window("foot", 7, "Shell"); point(480, 100)
    run("root.visibility = 'hidden'" if stock else "dock.item.setOption('autohide', 'always')"); sleep(2)
    assert run(visible) is False, "the dock did not hide"
    before = cost(); sleep(12)
    results["hiddenIdle"] = (cost() - before) / 12
    say("Processor time a second, hidden", results["hiddenIdle"], "ms")
    with open(OUT + "/measure.json", "w") as report:
        json.dump(results, report, indent=2)
