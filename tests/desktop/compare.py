#!/usr/bin/env python3
"""Compare saved measure, active, per-frame or refresh reports from the same machine."""
import argparse
import json
import math
from pathlib import Path
from stat import S_ISREG
from statistics import median


def number(row, key):
    value = row.get(key) if isinstance(row, dict) else None
    if type(value) not in (int, float) or not math.isfinite(value) or value < 0:
        raise ValueError(f"expected a finite nonnegative number for {key}")
    return value


def active(data, threads, mode, helpers):
    parts = ("focus", "rapid", "settled")
    counted = mode == "per-frame"
    stock = data["dock"] == "omarchy-dock"
    extra = ("hover",) if stock else ("hover", "pulse")
    if counted and not stock: extra += ("bounce", "lift")
    edges = ("bottom", "right")
    if set(data[mode]) != set(edges):
        raise ValueError("expected bottom and right workloads")
    gpu = data[mode]["bottom"]["focus"]["gpu"] is not None
    metrics = ("cpu", "gpu") if gpu else ("cpu",)
    if threads: metrics += ("threads",)
    if counted or helpers: metrics += ("shell",)
    if counted: metrics += ("swaps",)
    if helpers: metrics += ("helpers",)
    values = {}
    for edge in edges:
        row = data[mode][edge]
        if not isinstance(row, dict) or row.keys() != set(parts + extra):
            raise ValueError(f"unexpected {edge} workloads")
        for action in parts + extra:
            sample = row[action]
            if (sample["gpu"] is not None) != gpu:
                raise ValueError("GPU counter unavailable for part of the run")
            if counted:
                swaps = number(sample, "swaps")
                if type(swaps) is not int or (swaps < 3 and not (stock and action in parts)):
                    raise ValueError(f"invalid swap count for {edge} {action}")
            if counted or helpers:
                if not math.isclose(number(sample, "cpu"), number(sample, "shell") + number(sample, "helpers")):
                    raise ValueError("CPU time does not match shell and helpers")
            for metric in metrics:
                if metric == "threads":
                    # Sum each run first. The sum of individual medians need
                    # not be the median cost of the selected workers.
                    value = math.fsum(number(sample.get("threads"), name) for name in threads)
                else:
                    value = number(sample, metric)
                values[f"{edge}.{metric}.{action}"] = value
        for metric in metrics:
            values[f"{edge}.{metric}.total"] = math.fsum(values[f"{edge}.{metric}.{k}"] for k in parts)
    combined = ("total", *parts, *extra) if counted else ("total", *extra)
    for metric in metrics:
        for key in combined:
            values[f"both.{metric}.{key}"] = math.fsum(values[f"{e}.{metric}.{key}"] for e in edges)
    if counted:
        # Combine the raw costs and frame counts within a run. A mean of
        # ratios would give a single stray repaint as much weight as a fold.
        for edge in (*edges, "both"):
            for key in combined:
                swaps = values[f"{edge}.swaps.{key}"]
                cpu = values[f"{edge}.shell.{key}"]
                values[f"{edge}.perFrame.{key}"] = 1000 * cpu / swaps if swaps else None
                if gpu:
                    busy = values[f"{edge}.gpu.{key}"]
                    values[f"{edge}.gpuPerFrame.{key}"] = 1000 * busy / swaps if swaps else None
    return values


def read(path, expected, threads, helpers):
    data = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(data, dict) or data.get("dock") not in ("dockside", "omarchy-dock"):
        raise ValueError("missing or unknown dock")
    modes = [key for key in ("active", "per-frame", "refresh") if key in data]
    if len(modes) > 1: raise ValueError("mixed report types")
    mode = modes[0] if modes else "measure"
    rendering = mode in ("active", "per-frame")
    if threads and not rendering: raise ValueError("--threads requires active or per-frame reports")
    if helpers and not rendering: raise ValueError("--helpers requires active or per-frame reports")
    if expected:
        if not rendering: raise ValueError("--stock requires active or per-frame reports")
        if data["dock"] != expected: raise ValueError(f"expected {expected}")
    if modes:
        hz = number(data, "hz")
        if hz not in (60, 120, 144): raise ValueError("unknown refresh rate")
        if rendering:
            scale = number(data, "scale")
            if scale <= 0: raise ValueError("invalid display scale")
            values = active(data, threads, mode, helpers)
            if expected:
                values = {k: v for k, v in values.items() if not k.endswith((".pulse", ".bounce", ".lift"))}
            return (mode, hz, scale), data["dock"], values
        if data["dock"] != "dockside": raise ValueError("expected Dockside")
        values = {}
        refresh = data["refresh"]
        if not isinstance(refresh, dict) or refresh.keys() != {"2x", "1.5x"}:
            raise ValueError("expected both 2x and 1.5x")
        # Older paired reports only recorded input latency and folds.
        actions = ("focus", "fold")
        if "hover" in refresh["2x"] or "pulse" in refresh["2x"]:
            actions += ("hover", "pulse")
            if "lift" in refresh["2x"] or "bounce" in refresh["2x"]:
                actions += ("lift", "bounce")
        for scale in ("2x", "1.5x"):
            if not isinstance(refresh[scale], dict) or refresh[scale].keys() != set(actions):
                raise ValueError(f"unexpected {scale} workloads")
            for action in actions:
                row = refresh[scale][action]
                values[f"{scale}.{action}.first"] = number(row, "first")
                interval = number(row, "interval")
                if interval == 0: raise ValueError("expected a positive frame interval")
                values[f"{scale}.{action}.interval"] = interval
        return ("refresh", hz), data["dock"], values
    values = {}
    for mode in ("visible", "hidden"):
        row = data.get(mode)
        parts = ("focus", "switch", "launch")
        for key in (*parts, "total"):
            values[f"{mode}.{key}"] = number(row, key)
        if not math.isclose(row["total"], sum(row[k] for k in parts)):
            raise ValueError(f"{mode} total does not match the three workloads")
    for key in ("idle", "hiddenIdle", "private"):
        values[key] = number(data, key)
    return ("measure",), data["dock"], values


def display(rows, key):
    series = [row[key] for row in rows]
    return "n/a" if None in series else f"{median(series):.2f}"


def main():
    parser = argparse.ArgumentParser(description=__doc__, epilog="Use at least three distinct files per group.")
    parser.add_argument("--before", type=Path, nargs="+", required=True, metavar="REPORT")
    parser.add_argument("--after", type=Path, nargs="+", required=True, metavar="REPORT")
    parser.add_argument("--stock", action="store_true",
                        help="report shared active workloads for stock before and Dockside after, without thresholds")
    parser.add_argument("--threads", nargs="+", metavar="NAME",
                        help="also compare the combined CPU time of these exact thread names in active reports")
    parser.add_argument("--helpers", action="store_true",
                        help="separate shell CPU and report peaks from completed helpers")
    parser.add_argument("--tolerance", type=float, default=20,
                        help="allowed median increase in percent (default 20), subject to a minimum margin")
    args = parser.parse_args()
    if args.threads and (len(set(args.threads)) != len(args.threads) or "" in args.threads):
        parser.error("supply distinct, nonempty thread names")
    if not math.isfinite(args.tolerance) or args.tolerance < 0:
        parser.error("--tolerance must be a finite nonnegative percentage")
    if min(len(args.before), len(args.after)) < 3:
        parser.error("supply at least three runs per group")

    seen, samples = set(), []
    dock = group = None
    count = len(args.before)
    for path in args.before + args.after:
        try:
            stat = path.stat()
            if not S_ISREG(stat.st_mode):
                parser.error(f"expected a regular file at {path}")
            identity = stat.st_dev, stat.st_ino
            if identity in seen:
                parser.error(f"repeated run {path}")
            seen.add(identity)
            expected = "omarchy-dock" if len(samples) < count else "dockside"
            mode, name, values = read(path, expected if args.stock else None, args.threads, args.helpers)
        except (OSError, ValueError, OverflowError, RecursionError, TypeError, KeyError) as error:
            parser.error(f"{path} — {error}")
        if dock and name != dock and not args.stock:
            parser.error(f"{path} measures {name}, expected {dock}")
        if group and (mode != group or values.keys() != samples[0].keys()):
            parser.error(f"{path} differs in workload, display or available counters")
        group = mode
        dock = name
        samples.append(values)

    before, after = samples[:count], samples[count:]
    title = "Stock vs Dockside" if args.stock else dock
    print(f"{title} medians over {count} runs before and {len(after)} after")
    if group[0] in ("active", "per-frame"):
        print(f"{group[1]:g} Hz at {group[2]:g}x. Totals include focus, rapid and settled switches.")
        if args.threads: print("Selected CPU threads    " + ", ".join(args.threads))
        if args.helpers: print("Helper peaks include completed processes in whole clock ticks. CPU totals include helpers.")
        if "both.gpu.total" not in before[0]: print("GPU counters unavailable")
        if group[0] == "per-frame":
            print("Per-frame readings include the swap counter. No ratio if any run drew zero frames.")
    if group[0] == "refresh": print(f"{group[1]:g} Hz, p95 time to first swap and frame interval")
    print(f"{'Measure':<20} {'Before':>10} {'After':>10} {'Change':>10}")
    failed = False
    diagnostic = {"swaps": "swaps", "perFrame": "µs shell CPU/swap", "gpuPerFrame": "µs GPU/swap"}
    for key in before[0]:
        metric = key.split(".", 2)[1] if "." in key else ""
        if metric == "helpers":
            # A median can hide an occasional probe. Keep the combined CPU
            # check below, even when all its extra time came from helpers.
            peaks = [max(row[key] for row in group) for group in (before, after)]
            if any(peaks):
                print(f"{key:<20} {peaks[0]:10.2f} {peaks[1]:10.2f} {'':>10} ms peak")
            continue
        if metric in diagnostic:
            # Swaps and ratios describe the work. Keep the time thresholds
            # independent of the number of frames the dock produced.
            unit = diagnostic[metric]
            print(f"{key:<20} {display(before, key):>10} {display(after, key):>10} {'':>10} {unit}")
            continue
        base = median(row[key] for row in before)
        current = median(row[key] for row in after)
        unit = {"idle": "ms/s", "hiddenIdle": "ms/s", "private": "MiB"}.get(key, "ms")
        line = f"{key:<20} {base:10.2f} {current:10.2f} {current - base:+10.2f} {unit}"
        # A cheaper focus change must not hide a slower interrupted fold.
        if not args.stock and (group[0] != "measure" or key.endswith(".total")):
            # Helpers are counted in clock ticks. First swaps can straddle
            # one vsync, and frame timestamps are rounded to milliseconds.
            floor = 1000 / group[1] if key.endswith(".first") else 2 if key.endswith(".interval") else 10
            limit = base + max(floor, base * args.tolerance / 100)
            line += f"  limit {limit:.2f} ms"
            if current > limit:
                failed = True
                line += "  REGRESSION"
        print(line)
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(main())
