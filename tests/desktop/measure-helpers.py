# Profile the commands the agent service uses on a desktop full of idle
# terminals. Run separately from the CPU and animation measurements.
#   tests/desktop/run.sh measure-helpers OUT
OPTIONS = dict(size=(1440, 900), settings=dict(autohide="off", agentStatus=True, agentIcons=True))
import resource
import statistics

if not shutil.which("perl"):
    raise RuntimeError("the idle probe requires Perl")

# Record the real argument lists once. Only the first scan and the next
# idle check need these wrappers. Timed runs use the executables directly.
for name, script in (("timeout", "agents.py"), ("perl", "agents-idle.pl")):
    put(f"bin/{name}", f"""#!/bin/bash
if [[ " $* " == *"/scripts/{script} "* ]]; then
    printf '%s\\0' "/usr/bin/{name}" "$@" > "$HOME/{name}.args.$$"
    mv "$HOME/{name}.args.$$" "$HOME/{name}.args"
fi
exec /usr/bin/{name} "$@"
""", 0o755)

terminals = [window("foot", ws, f"Shell {ws}-{i}", run=("bash", "--noprofile", "--norc", "-i"))
             for ws in range(1, 7) for i in range(4)]
goto(1); away(); start()
agents = "dock.children.find(c => c.item?.procScanArgs)?.item"
until(lambda: run(f"!!{agents}?._lastProcJson"), seconds=10)
run(f"{agents}.runProcScan()")
until(lambda: os.path.exists(HOME + "/perl.args"), seconds=10)


def recorded(name):
    with open(f"{HOME}/{name}.args", "rb") as stream:
        args = stream.read().decode().removesuffix("\0").split("\0")
    assert {str(t.pid) for t in terminals}.issubset(args), f"missing terminals in {name}"
    os.unlink(f"{HOME}/bin/{name}")
    return args


commands = {"full": recorded("timeout"), "idle": recorded("perl")}
threads = sum(len(os.listdir(f"/proc/{t.pid}/task")) for t in terminals)
print(f"{len(terminals)} terminals, {threads} terminal threads")


def cpu():
    # Only this test's direct children are reaped here. Quickshell's own
    # helpers are reaped by Quickshell. Avoid /proc/PID/stat's whole ticks.
    usage = resource.getrusage(resource.RUSAGE_CHILDREN)
    return (usage.ru_utime + usage.ru_stime) * 1000


samples = {name: [] for name in commands}
rounds = 20
for i in range(rounds + 1):
    for name in (("full", "idle") if i % 2 == 0 else ("idle", "full")):
        before = cpu()
        result = subprocess.run(commands[name], capture_output=True, check=True, timeout=7)
        elapsed = cpu() - before
        if name == "idle":
            assert result.stdout.strip() == b"idle", "the idle check fell back to a full scan"
        else:
            assert json.loads(result.stdout).get("idleCheck"), "the full scan did not find idle terminals"
        if i: samples[name].append(elapsed)

for name, values in samples.items():
    p95 = sorted(values)[(95 * rounds + 99) // 100 - 1]
    print(f"{name} CPU    median {statistics.median(values):.3f} ms    p95 {p95:.3f} ms")
with open(OUT + "/helpers.json", "w") as report:
    json.dump(dict(terminals=len(terminals), threads=threads, cpuMs=samples), report, indent=2)
