# The same animated workload on horizontal and vertical docks.
#   tests/desktop/run.sh measure-active OUT
#   tests/desktop/run.sh measure-stock-active OUT
# Use measure-per-frame or measure-stock-per-frame for shorter, counted passes.
OPTIONS = dict(size=(1440, 1440), settings=dict(autohide="off", motion="theme", hover="scale", attention="pulse",
    layoutIcons=True, folders=[dict(path="~/Downloads", display="stack")]))

stock = os.environ.get("MEASURE_STOCK") == "1"
counted = os.environ.get("MEASURE_PER_FRAME") == "1"
layer = "omarchy-dock" if stock else "dockside"
measurement_shell()
# The stock dock needs a desktop entry to count a window.
apps = ("nvim", "btop", "htop", "foot")
for name in apps:
    if not os.path.exists(f"/usr/share/applications/{name}.desktop"):
        put(f".local/share/applications/{name}.desktop",
            f"[Desktop Entry]\nType=Application\nName={name}\nExec=true\nIcon=utilities-terminal\n")
for i in range(300): put(f"Downloads/file-{i}.txt")
for ws in range(1, 7):
    for key in apps:
        window(key, ws, f"{key} {ws}", run=("bash", "--noprofile", "--norc", "-i"))
goto(1); away()
scale = float(os.environ["DOCKSIDE_SCALE"])
set_display(scale)
start(wait=False)
until(lambda: layer in layers(), seconds=10)
count = "dock.item.items.reduce((n, i) => n + i.windows.length, 0)" if stock else "dock.item.windows.length"
visible = "dock.item.dockOn(Quickshell.screens[0]).contentShown" if stock else "dock.item.dockShown"
until(lambda: run(count), 24)
until(lambda: run("root.animates"))
if not stock: until(lambda: run("dock.item.duration(160) === 160 && dock.item.duration(220) === 220"))
here = {c["class"]: c["address"] for c in clients() if c["workspace"]["id"] == 1}
assert set(here) == set(apps)
monitor = ask("monitors")[0]
assert monitor["refreshRate"] == int(os.environ["DOCKSIDE_HZ"]) and monitor["scale"] == scale, monitor
pointer.w, pointer.h = run("[Quickshell.screens[0].width, Quickshell.screens[0].height]")
assert (pointer.w * scale, pointer.h * scale) == tuple(2 * n for n in size)
workload = "per-frame" if counted else "active"
results = dict(dock=layer, hz=monitor["refreshRate"], scale=monitor["scale"])
results[workload] = {}
if counted: run("root.recording = true")


def focus(i):
    dispatch(f'hl.dsp.focus({{ window = "address:{here[apps[i % 4]]}" }})')


def switch(i):
    goto((i + 1) % 6 + 1)


def repeat(action, count, interval):
    for i in range(count):
        began = time.monotonic()
        action(i)
        sleep(max(0, interval - (time.monotonic() - began)))
    sleep(.4)


def measure(name, work, *, may_idle=False):
    if not counted: return measure_render(name, work)
    # Read the counter outside the CPU window. No IPC while animating.
    before = run("root.swaps")
    sample = measure_render(name, work)
    swaps = run("root.swaps") - before
    # Stock can finish a keyboard action without redrawing the dock.
    assert swaps >= (0 if may_idle else 3), (name, swaps)
    sample["swaps"] = swaps
    cost = f"{1000 * sample['shell'] / swaps:.1f} µs shell CPU per swap" if swaps else "no frames"
    print(f"    {swaps} swaps    {cost}", flush=True)
    return sample


def hover(kind="hover"):
    # Warm the two matching icons and verify both actually animate.
    # Keep IPC and scene traversal out of the timed pass.
    x, y, _, _ = layers()[layer]
    targets = []
    run("root.recording = true")
    for key in ("nvim", "btop"):
        item = f'root.slot("{key}")'
        point = run(item)
        targets.append((x + point["x"], y + point["y"]))
        before = run("root.swaps")
        pointer.jump(*targets[-1]); sleep(.3)
        assert run(item)["hovered"] and run("root.swaps") - before >= 3, key
    if not counted: run("root.recording = false")
    n = 8 if counted else 20
    result = measure(f"{n} {kind} changes", lambda: repeat(lambda i: pointer.jump(*targets[i % 2]), n, .16))
    assert run(item)["hovered"]
    pointer.jump(40, 40); sleep(.5)
    return result


def attention(kind):
    if counted:
        run(f'dock.item.setOption("attention", "{kind}")')
        until(lambda: run("dock.item.config.attention"), kind)
        sleep(.35)
    address = run("dock.item.windows.find(w => w.ws === 1 && !w.focused).address")
    run(f'dock.item.children.find(i => i.checkAttention).checkAttention("urgent", "{address}")')
    urgent = f'dock.item.urgent["{address}"]'
    until(lambda: run(urgent), "pulse")
    # Count a full sine cycle or a pair of hops, ending in the quiet pause.
    seconds = (1.2 if kind == "pulse" else .95) if counted else 4.35
    sample = measure(f"Attention {kind} {seconds} s", lambda: sleep(seconds))
    if not counted: until(lambda: run(urgent), "steady")
    dispatch(f'hl.dsp.focus({{ window = "address:{address}" }})')
    until(lambda: not run(urgent))
    return sample


for edge in ("bottom", "right"):
    run(f'root.edge = "{edge}"' if stock else f'dock.item.setOption("position", "{edge}")')
    until(lambda: run("dock.item.position"), edge)
    away(); sleep(.6)
    repeat(switch, 6, .14)  # Warm each row before sampling.
    focus(-1); sleep(.4)
    assert run(visible)
    if not stock: assert run("dock.item.dockWindows[0].animateSections && !dock.item.dockWindows[0].engaged")
    print(edge, layer, "surface", layers()[layer][2:], flush=True)
    row = results[workload][edge] = {}
    nf, nr, ns = (12, 12, 6) if counted else (30, 24, 12)
    row["focus"] = measure(f"{nf} focus requests", lambda: repeat(focus, nf, .11), may_idle=stock)
    row["rapid"] = measure(f"{nr} rapid switches", lambda: repeat(switch, nr, .12), may_idle=stock)
    row["settled"] = measure(f"{ns} settled switches", lambda: repeat(switch, ns, .34), may_idle=stock)
    assert workspace() == 1 and run(visible) and run(count) == 24 and run("root.animates")
    if not stock:
        row["pulse"] = attention("pulse")
        if counted: row["bounce"] = attention("bounce")
    focus(-1); sleep(.4)
    row["hover"] = hover()
    if counted and not stock:
        run('dock.item.setOption("hover", "lift")')
        until(lambda: run("dock.item.config.hover"), "lift")
        row["lift"] = hover("lift")
        run('dock.item.setOption("hover", "scale")')
    current = ask("monitors")[0]
    assert current["refreshRate"] == results["hz"] and current["scale"] == results["scale"], current

with open(f"{OUT}/{workload}.json", "w") as report:
    json.dump(results, report, indent=2)
