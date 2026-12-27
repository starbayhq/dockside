"""Attribute shell CPU to Linux threads that survive a rendering workload."""
from pathlib import Path
import re


def snapshot(task_dir, pid):
    """Take independent runtime and voluntary context switch readings."""
    readings = {}
    for task in Path(task_dir).glob("[0-9]*"):
        try:
            # The name in field 2 can itself contain spaces and parentheses.
            # Pair the TID with starttime (field 22) to exclude reused IDs.
            head, tail = (task / "stat").read_text(errors="replace").rsplit(")", 1)
            name = "GUI" if task.name == str(pid) else head.split("(", 1)[1]
            key = (task.name, int(tail.split()[19]), name)
        except (OSError, IndexError, ValueError):
            continue  # The thread may already have exited.
        try:
            field = (task / "schedstat").read_bytes().split()[0]
            runtime = int(field) if field.isdigit() else None
        except (OSError, IndexError, ValueError):
            runtime = None
        try:
            status = (task / "status").read_bytes()
            count = re.search(rb"^voluntary_ctxt_switches:[ \t]*(\d+)$", status, re.M)
            switches = int(count[1]) if count else None
        except OSError:
            switches = None
        readings[key] = runtime, switches
    return readings


def profile(before, after, shell_ms):
    """Aggregate valid counter changes by thread name, preserving idle zeros."""
    times, waits = {}, {}
    for key, (end, count) in after.items():
        if key not in before: continue
        name = key[2]
        start, previous = before[key]
        if start is not None and end is not None and end >= start:
            times[name] = times.get(name, 0) + (end - start) / 1e6
        if previous is not None and count is not None and count >= previous:
            waits[name] = waits.get(name, 0) + count - previous
    # The process clock includes short-lived threads. Its interval is also
    # slightly narrower than the snapshots, so their sum can overshoot.
    return dict(threads=times, unattributed=max(0., shell_ms - sum(times.values())),
                threadSwitches=waits, switches=sum(waits.values()) if waits else None)
