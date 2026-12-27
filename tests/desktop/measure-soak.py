# Exercise a single shell for the entire run, including the warm-up.
#   tests/desktop/run.sh measure-soak
#   tests/desktop/run.sh measure-replay
#   tests/desktop/run.sh measure-retention
#   tests/desktop/run.sh measure-extended
OPTIONS = dict(size=(1440, 900), settings=dict(autohide="off", motion="theme", layoutIcons=True,
    agentStatus=True, agentIcons=True, folders=[dict(path="~/Downloads", display="stack", view="grid", sort="name")]))
import statistics
from retention import graphics_memory, process_memory

retention = os.environ.get("MEASURE_RETENTION") == "1"
per_pass = 4 if retention else 10
passes = 2 if os.environ.get("MEASURE_REPLAY") == "1" else 1
if retention: passes = 6 if os.environ.get("MEASURE_EXTENDED") == "1" else 3
cycles = per_pass * passes
for i in range(300): put(f"Downloads/file-{i}.txt")
thumbnails = retention and shutil.which("vipsthumbnail") is not None
if retention:
    print("Thumbnails and Quick Look    " + ("enabled" if thumbnails else "skipped (vipsthumbnail unavailable)"), flush=True)
if thumbnails:
    # Exercise the three stack textures and their full-size grid delegates.
    for i in range(3):
        shutil.copy(TREE + "/preview.webp", HOME + f"/Downloads/00-{i}.webp")
# A window on its own keeps its size when parked. Hyprland can reject
# a screencopy request while animating a tiled window's resize.
window("htop", 1, "htop 1")
for ws in range(2, 7):
    if ws <= 4: window("bat", ws)
    for name in ("nvim", "btop", "htop", "foot"):
        terminal = window(name, ws, f"{name} {ws}")
# The last terminal is on workspace 6. Send the same IPC as an agent hook.
goto(1); away()
config('{ animations = { enabled = true }, input = { follow_mouse = 0 } }')
start()
until(lambda: run("dock.duration(220) === 220 && dock.dockWindows[0].animateSections && dock.windows.length === 24"))


def report(state):
    ipc("agent", "soak", state, str(terminal.pid))
    if state == "end": until(lambda: not shows("AgentBadge"))
    else: until(lambda: shows("IconStack", agentState=state) and shows("AgentBadge", state=state))


def cycle(n):
    report("working")
    # Interrupt folds. Revisit one app and use a fresh ID for the rest,
    # enough to exercise the cache rotation over the whole session.
    for i in range(24):
        name = f"extra-{n if i else 0}-{i}"
        p = window(name, (i + 1) % 6 + 1)
        until(lambda: query("windowCount") == 25)
        p.kill(); p.wait(2)
        until(lambda: len(clients()) == 24 and query("windowCount") == 24)
    sleep(.4)
    report("waiting")
    click(app("htop")); until(focused, "htop 1")
    away(); sleep(.4)
    ipc("minimize"); until(lambda: shows("MinimizedTile", app="htop", pictured=True))
    click(spot("MinimizedTile")); until(focused, "htop 1")
    until(lambda: query("minimizedCount"), 0)
    away(); sleep(.35)
    report("done")
    click(spot("FolderIcon")); text("file-0.txt")
    if thumbnails:
        until(lambda: len(rects("FileThumb", pictured=True, onDock=False)) == 3)
        point(text("00-0.webp")); sleep(.2); key("space")
        until(lambda: shows("QuickLook", imageOk=True))
        key("Escape"); until(lambda: not shows("QuickLook"))
    path = put(f"Downloads/check-{n}.txt", "new")
    text(os.path.basename(path)); key("Escape")
    until(lambda: query("popupClosed"))
    os.remove(path); away()
    if retention:
        # Visit two more popups before the same overlay is released. Look
        # for the items directly so polling doesn't compile a script per call.
        rclick(app("htop"))
        until(lambda: shows("ContextMenu"))
        key("Escape"); away()
        until(lambda: query("popupClosed"))
        point(spot("Section", ws=2))
        until(lambda: shows("Preview"))
        away()
        until(lambda: query("popupClosed"))
    report("end")
    # The last popup has closed. Its overlay stays ready to reopen for two
    # seconds. Check the actual layer lifetime on both sides of the sample.
    sleep(.7)
    assert "dockside-overlay" in layers()
    warm = memory()
    until(lambda: "dockside-overlay" not in layers())
    sleep(.3)
    until(lambda: query("settled"))
    return warm


samples = []
heaps = []
rows = []
if retention:
    # The existing overlay cleanup requests collection. Observe it without
    # forcing extra collections that would change the workload.
    stats = open(OUT + "/dock.log", errors="replace")
for n in range(cycles + 1):
    began, before = time.monotonic(), cost()
    # Replay the same app IDs and filenames after filling the caches.
    batch = n % per_pass if retention else n
    warm = cycle(batch if batch <= per_pass else batch - per_pass)
    used = cost() - before
    private, anonymous, heap = process_memory(f"/proc/{shell.pid}/smaps")
    if n:
        samples.append(private)
        if heap is not None: heaps.append(heap)
    descriptors = len(os.listdir(f"/proc/{shell.pid}/fd"))
    workers = len(os.listdir(f"/proc/{shell.pid}/task"))
    detail = "" if heap is None else f"    QML heap {heap:.2f} MiB"
    if retention:
        readings = re.findall(r"Regular item memory after GC: (\d+)", stats.read())
        assert readings, "Qt did not report a collection this cycle. Check qt.qml.gc.allocatorStats in dock.log."
        current = int(readings[-1])
        graphics_mib = graphics_memory(f"/proc/{shell.pid}/fdinfo")
        detail += f"    anonymous {anonymous:.2f} MiB"
        if graphics_mib is not None: detail += f"    DRM resident {graphics_mib:.2f} MiB"
        detail += f"    QML regular items after GC {current} bytes"
        if n:
            rows.append(dict(warmMiB=warm, privateMiB=private, anonymousMiB=anonymous, qmlMiB=heap,
                             graphicsMiB=graphics_mib, liveBytes=current, descriptors=descriptors, threads=workers))
    print(f"{'Cycle ' + str(n) if n else 'Warm-up'}    elapsed {time.monotonic() - began:.1f} s"
          f"    CPU {used:.2f} ms    private {warm:.2f} MiB    after cleanup {private:.2f} MiB"
          f"{detail}    {descriptors} descriptors    {workers} threads", flush=True)
    # Inspect delegates after sampling. The walk itself creates JS wrappers.
    assert inside("AppIcon") == 24 and inside("MinimizedTile") == 0
    assert inside("FolderListing") == 1
    if thumbnails:
        assert len(rects("FileThumb", pictured=True, onDock=True)) == 3


def change(values):
    return statistics.median(values[-3:]) - statistics.median(values[:3])


print(f"After warm-up    {cycles * 24} workspace switches and open/close pairs"
      f"    {cycles} minimize/restore pairs and folder updates    {cycles * 4} agent reports")
print(f"Settled private memory    {min(samples):.2f}–{max(samples):.2f} MiB"
      f"    last three vs first three medians {change(samples):+.2f} MiB")
if retention:
    stats.close()
    with open(OUT + "/retention.json", "w") as out:
        json.dump(dict(dock="dockside", perPass=per_pass, passes=passes, thumbnails=thumbnails, samples=rows), out, indent=2)
    live = [row["liveBytes"] for row in rows]
    print(f"QML regular items after warm-up    last pass vs previous pass"
          f"    {statistics.median(live[-per_pass:]) - statistics.median(live[-2*per_pass:-per_pass]):+.0f} bytes")
elif cycles > per_pass:
    print(f"First pass {change(samples[:per_pass]):+.2f} MiB    replay {change(samples[per_pass:]):+.2f} MiB")
if len(heaps) == cycles:
    print(f"Private QML heap pages    {min(heaps):.2f}–{max(heaps):.2f} MiB"
          f"    last three vs first three medians {change(heaps):+.2f} MiB")
