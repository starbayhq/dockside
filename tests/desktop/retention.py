"""Memory counters and regression checks for a repeated Dockside session."""
import argparse
import json
import math
from pathlib import Path
import re
from statistics import median


def process_memory(path):
    """One smaps walk. These metrics overlap and must not be added together."""
    private = anonymous = 0
    heap = None
    qml = False
    with open(path, errors="replace") as mappings:
        for line in mappings:
            if line.startswith(("Private_Clean:", "Private_Dirty:")):
                size = int(line.split()[1])
                private += size
                if qml: heap = (heap or 0) + size
            elif line.startswith("Anonymous:"):
                anonymous += int(line.split()[1])
            elif re.match(r"^[0-9a-f]+-", line):
                # Named by some Qt builds. Includes empty slots held for reuse.
                qml = "/memfd:JSGCHeap:QtQml" in line
    return private / 1024, anonymous / 1024, None if heap is None else heap / 1024


def graphics_memory(directory):
    """DRM resident buffers, including shared buffers, once per device/client."""
    clients = {}
    units = {"": 1, "B": 1, "KiB": 1024, "MiB": 1024**2, "GiB": 1024**3}
    for path in Path(directory).iterdir():
        try: info = path.read_text(errors="replace")
        except OSError: continue  # A descriptor may have closed.
        client = re.search(r"^drm-client-id:\s*(\d+)", info, re.M)
        if not client: continue
        device = re.search(r"^drm-pdev:\s*(\S+)", info, re.M)
        rows = re.findall(r"^drm-resident-\S+:\s*(\d+)[ \t]*(\w*)[ \t]*$", info, re.M)
        if rows and all(unit in units for _, unit in rows):
            key = (device[1] if device else None, client[1])
            clients[key] = sum(int(n) * units[unit] for n, unit in rows)
    return sum(clients.values()) / 1024**2 if clients else None


# Apply the budgets to growth after cleanup. A warm popup is still in use.
BUDGETS = dict(warmMiB=None, privateMiB=4, anonymousMiB=4, qmlMiB=1,
               graphicsMiB=16, liveBytes=2048, descriptors=2, threads=2)


def read(path):
    data = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(data, dict) or data.get("dock") != "dockside":
        raise ValueError("expected a Dockside report")
    passes, size, rows = data.get("passes"), data.get("perPass"), data.get("samples")
    if type(passes) is not int or passes not in (3, 6) or type(size) is not int or size != 4:
        raise ValueError("expected three or six passes of four cycles")
    if not isinstance(rows, list) or len(rows) != passes * size:
        raise ValueError("incomplete retention report")
    metrics = {}
    for key in BUDGETS:
        if not all(isinstance(row, dict) and key in row for row in rows):
            raise ValueError(f"missing {key}")
        values = [row[key] for row in rows]
        if key in ("qmlMiB", "graphicsMiB") and all(v is None for v in values):
            continue
        types = (int, float) if key.endswith("MiB") else (int,)
        if any(type(v) not in types or not math.isfinite(v) or v < 0 for v in values):
            raise ValueError(f"invalid or incomplete {key} readings")
        # Ignore the first visit to each app ID and file name.
        metrics[key] = [values[i:i + size] for i in range(size, len(rows), size)]
    return metrics


def growing(passes, budget):
    # Compare the same positions within each pass. One unusual cycle, such as
    # a delayed worker shutdown, shouldn't by itself mark a regression.
    # An extended session can distinguish an early increase that levels
    # off from growth that continues through the second half.
    count = 0
    for visits in zip(*passes):
        if visits[-1] - visits[0] <= budget: continue
        if len(visits) > 2 and visits[-1] - visits[2] <= budget / 2: continue
        count += 1
    return count >= 3


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("report", type=Path, metavar="retention.json")
    args = parser.parse_args()
    try:
        metrics = read(args.report)
    except (OSError, ValueError, OverflowError, RecursionError) as error:
        parser.error(f"{args.report} — {error}")

    print("Pass medians after cache fill. Growth must exceed budget in at least three matched cycles.")
    failed = False
    for key, limit in BUDGETS.items():
        if key not in metrics:
            print(f"{key:<16} unavailable")
            continue
        passes = metrics[key]
        line = f"{key:<16}" + " ".join(f"{median(row):9.2f}" for row in passes)
        if limit is not None:
            line += f"    budget +{limit}"
            if growing(passes, limit):
                failed = True
                line += "  REGRESSION"
        print(line)
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(main())
