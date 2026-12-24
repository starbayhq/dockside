# What the dock costs, with 24 windows on six workspaces and a folder of 300
# files. Close other programs first, and compare the middle of a few runs.
#   tests/desktop/run.sh measure
OPTIONS = dict(settings=dict(autohide="off", folders=[dict(path="~/Downloads", display="stack")]))
import glob

for i in range(300): put(f"Downloads/file-{i}.txt")
apps = [os.path.basename(p)[:-8] for p in sorted(glob.glob("/usr/share/applications/*.desktop")) if "NoDisplay=true" not in open(p, errors="ignore").read()][:14]
for i in range(24): window(apps[i % len(apps)], i % 6 + 1, f"Window {i}")
goto(1); sleep(1)


def cost():
    """Milliseconds of processor time so far: the shell's own, and its helpers'."""
    own = sum(int(open(t).read().split()[0]) for t in glob.glob(f"/proc/{shell.pid}/task/*/schedstat"))
    fields = open(f"/proc/{shell.pid}/stat").read().rsplit(")", 1)[1].split()
    return own / 1e6, (int(fields[13]) + int(fields[14])) * 10


def memory():
    rows = dict(l.split(":", 1) for l in open(f"/proc/{shell.pid}/smaps_rollup").read().splitlines()[1:])
    return sum(int(rows[k].split()[0]) for k in ("Private_Clean", "Private_Dirty")) / 1024


def say(what, value, unit): print(f"{what:<34}{value:8.1f} {unit}")


def measure(what, times, step, every):
    before = cost()
    for i in range(times):
        began = time.monotonic(); step(i); sleep(max(0, every - (time.monotonic() - began)))
    sleep(0.6)
    say(what, sum(b - a for a, b in zip(before, cost())) / times, "ms")


began = time.monotonic(); start(wait=False)
while "dockside" not in layers(): sleep(0.005)
say("Until it shows", (time.monotonic() - began) * 1000, "ms")
sleep(5); say("Processor time to start", sum(cost()), "ms")
before = cost(); sleep(5); say("Processor time a second, at rest", sum(b - a for a, b in zip(before, cost())) / 5, "ms")
say("Memory of its own", memory(), "MiB")
here = [c["address"] for c in clients() if c["workspace"]["id"] == 1]
measure("Another window in front", 60, lambda i: dispatch(f'hl.dsp.focus({{ window = "address:{here[i % len(here)]}" }})'), 0.04)
measure("Another workspace", 40, lambda i: goto(i % 5 + 1), 0.15)
goto(2); sleep(0.5)
def open_and_close(i):
    p = window(apps[i % len(apps)], 2, "Another"); sleep(0.2); p.kill(); until(lambda: len(clients()), 24)
measure("A window opened and closed", 12, open_and_close, 0.5)
say("Memory of its own, after that", memory(), "MiB")
# Hidden, with a terminal in front, where a coding agent could start.
window("foot", 7, "Shell"); point(480, 100); run("dock.setOption('autohide', 'always')"); sleep(2)
before = cost(); sleep(12); say("Processor time a second, hidden", sum(b - a for a, b in zip(before, cost())) / 12, "ms")
