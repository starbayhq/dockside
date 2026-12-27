# A crowded dock under load. Run separately from the short desktop stories.
#   DOCKSIDE_HZ=120 tests/desktop/run.sh measure-scale OUT
OPTIONS = dict(size=(1440, 900), settings=dict(autohide="off", motion="theme", layoutIcons=True, attention="pulse",
    folders=[dict(path="~/Downloads", display="stack", view="grid", sort="name")]))
import math
from statistics import median
from retention import graphics_memory


def sample(label):
    display = layers().get("dockside-overlay")
    row = dict(privateMiB=memory(), graphicsMiB=graphics_memory(f"/proc/{shell.pid}/fdinfo"),
               icons=inside("AppIcon"), overlay=display and display[2:])
    results[label] = row
    print(label, row, flush=True)


def populate(ws, count):
    goto(ws)
    for i in range(count):
        name = f"app-{ws}-{i}"
        put(f".local/state/omarchy/current/icons/{name}.svg",
            f'<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64"><rect x="2" y="2" width="60" height="60" fill="rgb({i * 3},80,192)"/></svg>')
        program("foot", "-o", "workers=1", "-a", name, "-T", name, "sleep", "3600")
        if (i + 1) % 6 == 0 or i == count - 1:
            until(lambda: sum(c["workspace"]["id"] == ws for c in clients()), i + 1)


def p95(values):
    return sorted(values)[math.ceil(.95 * len(values)) - 1]


def folds(label):
    first, gaps, span, cpu, samples = [], [], [], [], []
    for ws in (2, 1) * 6:
        run("root.frames = []")
        before = cost()
        began = time.time_ns() // 1_000_000
        goto(ws)
        sleep(.42)
        cpu.append(cost() - before)
        frames = [t - began for t in run("root.frames") if t >= began]
        run("root.frames = null")
        assert len(frames) > 3, frames
        assert workspace() == ws and run(f"dock.dockWindows[0].sectionsById[{ws}].active")
        samples.append(frames)
        first.append(frames[0])
        gaps.extend(b - a for a, b in zip(frames, frames[1:]))
        span.append(frames[-1] - frames[0])
    assert median(span) >= .75 * 220, span
    row = dict(firstMs=median(first), firstP95Ms=p95(first), gapP95Ms=p95(gaps), maxGapMs=max(gaps),
               overTwoFrames=sum(t > math.ceil(2000 / hz) for t in gaps), intervals=len(gaps), cpuMs=sum(cpu))
    results[label] = row
    print(label, row, flush=True)
    # A rounded fold can reach its final pixel before clipping is removed.
    # Keep all times so a gap at the end can be distinguished from a stall.
    row["frames"] = samples


hz = int(os.environ["DOCKSIDE_HZ"])
results = dict(hz=hz, scale=2, windows=108, files=10000)
config('{ animations = { enabled = true }, input = { follow_mouse = 0 } }')
set_display(results["scale"])
for i in range(results["files"]): put(f"Downloads/note-{i}.txt")
first = ask("monitors")[0]["name"]
put(".local/state/omarchy/monitors/workspaces", f"0\t{first}\tone\n1\tSECOND\ttwo\n")
for ws in (1, 2, 3, 4): populate(ws, 6)
goto(1); away()
subprocess.run(["hyprctl", "output", "create", "headless", "SECOND"], check=True, stdout=subprocess.DEVNULL)
until(lambda: len(ask("monitors")), 2)
dispatch('hl.dsp.focus({ monitor = "SECOND" })')
populate(11, 84)
goto(1); away(); start()
until(lambda: query("windowCount"), results["windows"])
until(lambda: run("dock.dockWindows.length === 2 && dock.dockWindows.every(w => w.ready && w.shown)"))
assert run("dock.dockWindows[0].screen.name") == first
until(lambda: run("dock.duration(220) === 220 && dock.dockWindows[0].animateSections"))
counts = "dock.dockWindows.map(w => w.sections.reduce((n, s) => n + s.items.length, 0))"
until(lambda: run(counts), [24, 84])
sleep(.8)
sample("crowded")
results["second"] = run("""(() => {
    const panel = dock.dockWindows[1], row = panel.workspaceDrag.sections.itemAt(0)
    const keys = row.data.find(i => named(i) === "KeyedModel")
    return {available: row.items.length, fitted: row.count, built: keys.count}
})()""")
print(results["second"], flush=True)
assert run("dock.dockWindows[1].fit.overflow")
folds("folds")
# Two busy processes compete with the dock and nested compositors.
workers = [program("timeout", "12", "yes") for _ in range(2)]
try:
    folds("loaded")
    assert all(worker.poll() is None for worker in workers)
finally:
    for worker in workers:
        worker.terminate()
        worker.wait(2)
sleep(.6)
sample("settled")
run("root.frames = []")
sleep(.35)
assert run("root.frames") == []
run("root.frames = null")
# Restore the other monitor's workspaces to the remaining dock.
subprocess.run(["hyprctl", "output", "remove", "SECOND"], check=True, stdout=subprocess.DEVNULL)
until(lambda: run(counts), [results["windows"]])
before = cost()
goto(11); away(); sleep(.6)
results["overflowCpuMs"] = cost() - before
sample("overflow")
goto(3); away(); sleep(.6)
# Cross other stacks too quickly to request a preview. Then stay long
# enough to check that a real preview still opens with all its windows.
targets = [spot("Section", ws=ws) for ws in (1, 2, 4)]


def sweep():
    for target in targets * 8:
        pointer.jump(*target)
        sleep(.05)


before = cost()
sweep()
results["sweepCpuMs"] = cost() - before
assert not run("dock.dockWindows[0].previewOpen")
# Include the remaining dwell and capture startup, without polling the
# scene while the preview draws. Count only the popup's own swaps.
run("root.popupFrames = []")
results["previewOpen"] = measure_render("previewOpen", lambda: sleep(1))
results["previewOpen"]["swaps"] = run("root.popupFrames.length")
run("root.popupFrames = null")
assert results["previewOpen"]["swaps"] > 0 and shows("Preview", ws=4)
assert run("dock.dockWindows[0].previewSection?.items.length") == 6
sample("preview")
away(); until(lambda: "dockside-overlay" not in layers())
# Repeat the sweep with a continuous animation. Measure the frame
# intervals without any IPC or scene queries between pointer changes.
tracker = 'dock.children.find(i => named(i) === "Windows")'
address = run("dock.windows.find(w => w.ws === 3 && !w.focused).address")
run(f'{tracker}.checkAttention("urgent", "{address}")')
until(lambda: run(f'dock.urgent["{address}"]') == "pulse")
sleep(.2)
run("root.frames = []")
render = measure_render("pulseSweep", sweep)
frames = run("root.frames")
run("root.frames = null")
assert len(frames) >= .7 * hz * 1.2, frames
assert run(f'dock.urgent["{address}"]') == "pulse"
gaps = [b - a for a, b in zip(frames, frames[1:])]
results["pulseSweep"] = dict(cpuMs=render["cpu"], gapP95Ms=p95(gaps), maxGapMs=max(gaps), intervals=len(gaps))
print("pulseSweep", results["pulseSweep"], flush=True)
results["pulseSweep"].update(render, swaps=len(frames))
away()
dispatch(f'hl.dsp.focus({{ window = "address:{address}" }})')
until(lambda: not run(f'dock.urgent["{address}"]'))
sleep(.5)
open_menu(app("app-3-0", 3)); until(lambda: shows("ContextMenu"))
sample("menu")
key("Escape"); until(menu, False); away()
until(lambda: "dockside-overlay" not in layers())
icon = "dock.dockWindows[0].folderIcon(0)"
# Looking up text traverses the scene repeatedly while the grid moves.
# Keep that work outside the fixed window used to time the dock.
def open_grid():
    run(f"dock.dockWindows[0].toggleFolder({icon}), root.popupFrames = []")
    sleep(.7)


began = time.time_ns() // 1_000_000
results["gridOpen"] = measure_render("gridOpen", open_grid)
frames = [t - began for t in run("root.popupFrames")]
run("root.popupFrames = null")
assert len(frames) >= 3 and frames[-1] - frames[0] >= .75 * 220, frames
results["gridOpen"]["frames"] = frames
print("grid swaps", frames, flush=True)
assert run(f"{icon}.entries.length") == 120
assert run(f"{icon}.listing.count") == results["files"]
text("note-0.txt")
sample("folder")
key("Escape"); until(lambda: query("popupClosed"))
until(lambda: "dockside-overlay" not in layers())
sleep(.3)
sample("released")
current = ask("monitors")[0]
assert (current["refreshRate"], current["scale"]) == (hz, results["scale"]), current
with open(OUT + "/scale.json", "w") as report:
    json.dump(results, report, indent=2)
