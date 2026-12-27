#!/usr/bin/env python3
"""Read the dock's agent data as JSON."""

import _json
import posix
import sys
import time

PROC = "/proc"
PROCS_PER_WINDOW = 256
TASKS_PER_WINDOW = 512
IDLE_TASK_LIMIT = 1536
IDLE_LEAF_LIMIT = 16  # Direct children per terminal, also checked by agents-idle.pl.
MAX_WINDOWS = 128
MAX_DEPTH = 10
MAX_SESSIONS = 16
SNAPSHOT_CAP = 2 * 1024 * 1024
MENU_ROWS = 8

_SESSION_CHARS = frozenset("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._-")
_PANE_CHARS = _SESSION_CHARS | frozenset(":")
_SIMPLE_INTERPRETERS = frozenset(("node", "nodejs", "bun", "deno", "python", "python3"))
_SIMPLE_INTERPRETERS_B = frozenset(s.encode() for s in _SIMPLE_INTERPRETERS)
_IDLE_LEAVES = "bash dash fish ksh nu sh sleep tcsh zsh"
_IDLE_LEAVES_B = frozenset(_IDLE_LEAVES.encode().split())

AGENT_IDS = frozenset((
    "claude", "codex", "grok", "opencode", "agy", "copilot", "crush",
    "cursor-agent", "hermes", "muse", "omp", "ori", "pi", "kimi", "qwen",
    "dsh", "mcode", "freebuff", "kilo", "devin", "amp", "openclaw",
))
_AGENT_BYTES = {a.encode(): a for a in AGENT_IDS}
AGENT_PREFIXES = tuple(name + "-" for name in AGENT_IDS)
_AGENT_PREFIXES_B = tuple(p.encode() for p in AGENT_PREFIXES)
_HOSTS_B = frozenset(name[:15].encode() for name in (
    "ghostty", "kitty", "alacritty", "foot", "footclient", "wezterm", "wezterm-gui",
    "konsole", "gnome-terminal-server", "gnome-terminal", "kgx", "xfce4-terminal",
    "tilix", "xterm", "st", "uxterm", "urxvt", "rio", "cosmic-term", "ptyxis",
    "terminator", "terminology", "contour", "warp-terminal", "tabby", "qterminal",
    "code", "code-oss", "codium", "cursor", "zed", "zed-editor", "antigravity",
))
_enc_str = _json.encode_basestring_ascii


def _is_session_name(s):
    return 1 <= len(s) <= 64 and _SESSION_CHARS.issuperset(s)


def _is_pane_id(s):
    return 1 <= len(s) <= 64 and s[0].isascii() and s[0].isalnum() and _PANE_CHARS.issuperset(s)


def _is_interpreter(s):
    return s in _SIMPLE_INTERPRETERS or (s.startswith("python3.") and len(s) > 8 and s[8:].isascii() and s[8:].isdigit())


def _is_versioned_b(b):
    t = b[1:] if b.startswith(b"v") else b
    dot = t.find(b".")
    return dot > 0 and t[:dot].isdigit()


def _base(path, sep="/"):
    i = path.rfind(sep)
    return path[i + 1:] if i >= 0 else path


def _dumps(value):
    t = type(value)
    if t is dict:
        return "{" + ",".join(_enc_str(str(k)) + ":" + _dumps(v) for k, v in value.items()) + "}"
    if t is list:
        return "[" + ",".join(_dumps(v) for v in value) + "]"
    if t is str:
        return _enc_str(value)
    if t is int:
        return str(value)
    if value is None:
        return "null"
    if t is bool:
        return "true" if value else "false"
    import json
    return json.dumps(value, separators=(",", ":"))


def read(path, limit, missing=b""):
    try:
        fd = posix.open(path, posix.O_RDONLY)
        try:
            return posix.read(fd, limit)
        finally:
            posix.close(fd)
    except OSError:
        return missing


def is_host(window):
    return read(f"{PROC}/{window}/comm", 64).strip().lower() in _HOSTS_B


def scan_window(window, boundaries, want_logo, simple):
    logo = session = None
    seen = {window}
    stopped = set()
    queue = [(window, 0)]
    budget = TASKS_PER_WINDOW
    for pid, depth in queue:
        if pid != window:
            comm = process_name(pid)
            simple = simple and depth == 1 and comm in _IDLE_LEAVES_B
            boundary = identify(pid, comm)
            if boundary is not None:
                agent, client = boundary
                if want_logo and agent and not logo:
                    logo = agent
                session = session or client
                if session and (logo or not want_logo):
                    break
                continue
        if not budget or depth >= MAX_DEPTH:
            continue
        try:
            before = budget
            with posix.scandir(f"{PROC}/{pid}/task") as tasks:
                for task in tasks:
                    if not budget:
                        break
                    budget -= 1
                    children = read(f"{task.path}/children", 4096, None)
                    if children is None:
                        simple = False
                        continue
                    tokens = children.split()
                    if simple and children:
                        # procfs lists direct PIDs with one trailing space each.
                        # A malformed list still gets the usual best-effort scan.
                        simple = depth == 0 and len(children) < 4096 and children == b" ".join(tokens) + b" "
                    for token in tokens:
                        if not token.isdigit() or len(token) > 10:
                            simple = False
                            continue
                        child = int(token)
                        if child <= 1 or child in seen:
                            simple = False
                            continue
                        if child in boundaries:
                            stopped.add(child)
                            continue
                        if simple and token.startswith(b"0"):
                            simple = False
                        seen.add(child)
                        queue.append((child, depth + 1))
                        if len(queue) > PROCS_PER_WINDOW:
                            budget = 0
                            break
            if budget == before:
                simple = False
        except OSError:
            simple = False
    seen.discard(window)
    simple = simple and not stopped and len(seen) <= IDLE_LEAF_LIMIT and budget > 0
    return logo, session, {"children": sorted(seen), "boundaries": sorted(stopped)}, TASKS_PER_WINDOW - budget, simple


def herdr_session(argv):
    if not argv or _base(argv[0]) != "herdr":
        return None
    if len(argv) == 4 and argv[1:3] == ["session", "attach"]:
        argv = [argv[0], "--session", argv[3]]
    session = None
    args = iter(argv[1:])
    for arg in args:
        if arg == "--handoff":
            continue
        if session is not None:
            return None
        if arg == "--session":
            session = next(args, "")
        elif arg.startswith("--session="):
            session = arg.split("=", 1)[1]
        else:
            return None
    if session is None:
        return "default"
    return session if _is_session_name(session) and not session.startswith("-") else None


def process_name(pid):
    return read(f"{PROC}/{pid}/comm", 64).removesuffix(b"\n")


def identify(pid, comm_b=None):
    if comm_b is None:
        comm_b = process_name(pid)
    hit = _AGENT_BYTES.get(comm_b)
    if hit is not None:
        return hit, None
    if comm_b != b"herdr" and not (
        comm_b in _SIMPLE_INTERPRETERS_B or comm_b == b"MainThread"
        or (comm_b.startswith(b"python3.") and len(comm_b) > 8 and comm_b[8:].isdigit())
        or comm_b.startswith(_AGENT_PREFIXES_B) or _is_versioned_b(comm_b)
    ):
        return None
    raw = read(f"{PROC}/{pid}/cmdline", 4097)
    if comm_b == b"herdr":
        if len(raw) > 4096 or not raw.endswith(b"\0"):
            return None, None
        return None, herdr_session(raw[:-1].decode(errors="replace").split("\0"))
    argv = raw.split(b"\0", 2)[:-1]
    names = [_base(a, b"/").decode(errors="replace") for a in argv]
    if names and names[0] in AGENT_IDS:
        return names[0], None
    comm = comm_b.decode(errors="replace")
    if len(names) == 2 and (_is_interpreter(comm) or _is_interpreter(names[0])) and names[1] in AGENT_IDS:
        return names[1], None
    return None


def read_snapshot(cmd, deadline):
    import select
    import subprocess
    data = bytearray()
    with subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL) as proc:
        try:
            while len(data) <= SNAPSHOT_CAP:
                left = deadline - time.monotonic()
                if left <= 0 or not select.select([proc.stdout], [], [], left)[0]:
                    return None
                chunk = posix.read(proc.stdout.fileno(), min(65536, SNAPSHOT_CAP + 1 - len(data)))
                if not chunk:
                    return data if proc.wait(timeout=max(0, deadline - time.monotonic())) == 0 else None
                data.extend(chunk)
        finally:
            if proc.poll() is None:
                proc.kill()
    return None


def snapshot(session, deadline, want_rows, pane_id=None):
    import json
    import subprocess
    cmd = ["herdr"] + ([] if session == "default" else ["--session", session]) + ["api", "snapshot"]
    try:
        agents = json.loads(read_snapshot(cmd, deadline))["result"]["snapshot"]["agents"]
    except (OSError, subprocess.SubprocessError, ValueError, KeyError, TypeError, RecursionError):
        return None
    if not isinstance(agents, list):
        return None
    ranks = {"blocked": 3, "working": 2, "done": 1}
    valid = [a for a in agents if isinstance(a, dict) and isinstance(a.get("agent"), str)
             and _is_session_name(a["agent"]) and (pane_id is None or a.get("pane_id") == pane_id)]
    if len(valid) > MENU_ROWS:
        valid.sort(key=lambda a: ranks.get(str(a.get("agent_status")), 0), reverse=True)
    result = []
    for a in valid[:MENU_ROWS]:
        status = a.get("agent_status")
        row = {"agent": a["agent"], "agent_status": status if status in ("working", "blocked", "done") else ""}
        if want_rows:
            title, cwd, pane = a.get("terminal_title_stripped"), a.get("cwd"), a.get("pane_id")
            if not isinstance(title, str) or not title:
                title = _base(cwd) if isinstance(cwd, str) else ""
            row["title"] = title[:128]
            row["pane_id"] = pane if isinstance(pane, str) and _is_pane_id(pane) else ""
        result.append(row)
    return result


def t3_threads(thread_id=None):
    # Isolated Python (-I) leaves the script directory off the import path.
    sys.path.insert(0, __file__.rsplit("/", 1)[0])
    try:
        import dockside_t3
    finally:
        sys.path.pop(0)
    return dockside_t3.t3_threads(thread_id)


def session_snapshots(clients, want_rows, pane_id=None, rotating=False):
    if not clients:
        return {}, [], []
    deadline = time.monotonic() + 2
    sessions = {}
    if rotating:
        clients = clients[1:] + clients[:1]
    for attempt in range(2):
        slow = []
        for i, session in enumerate(clients):
            now = time.monotonic()
            if now >= deadline:
                return sessions, slow + clients[i:], clients[i:] if not attempt else []
            share = (deadline - now) / (len(clients) - i)
            if not attempt and rotating and i < len(clients) - 1:
                share = min(share, 1 / (len(clients) - 1))
            elif not attempt and not i:
                share = max(share, 0.5)
            until = min(deadline, now + share)
            rows = snapshot(session, until, want_rows, pane_id)
            if rows is not None:
                sessions[session] = rows
            elif time.monotonic() >= until:
                slow.append(session)
        clients = slow
    return sessions, slow, []


def scan(args):
    roots, skip = set(), set()
    target = roots
    after = 0
    pane_id = None
    for arg in args:
        if arg == "--skip":
            target = skip
        elif arg.startswith("--after=") and arg[8:].isdecimal() and len(arg[8:]) <= 10:
            after = int(arg[8:])
        elif arg.startswith("--pane="):
            pane_id = arg[7:]
        elif arg.isdecimal() and len(arg) <= 10 and int(arg) > 1:
            target.add(int(arg))
    procs, herdr, trees = {}, {}, {}
    boundaries = roots | skip
    want_logo = "--status-only" not in args
    want_rows = "--icons-only" not in args
    cand = sorted(roots - skip, key=lambda p: (p <= after, p)) if after else sorted(roots - skip)
    hosts = [pid for pid in cand if is_host(pid)]
    windows = hosts[:MAX_WINDOWS]
    resume = windows[-1] if len(hosts) > len(windows) else after
    simple = "--idle-hint" in args and len(roots) <= MAX_WINDOWS and posix.access("/usr/bin/perl", posix.X_OK)
    # Leave room below the idle reader's hard cap for threads created
    # between scans. A large tree should only be walked once per check.
    remaining = IDLE_TASK_LIMIT
    clients = {}
    for i, window in enumerate(windows):
        agent, session, tree, tasks, simple = scan_window(window, boundaries, want_logo, simple)
        remaining -= tasks
        simple = simple and remaining >= 0
        if agent or session:
            trees[window] = tree
        if agent:
            procs[window] = agent
        if session:
            herdr[window] = session
            clients.setdefault(session, windows[i - 1])
    names = list(clients)
    priority = names[0] if after and names else None
    sessions, slow, untried = session_snapshots(names[:MAX_SESSIONS], want_rows, pane_id, bool(priority))
    deferred = [name for name in slow if name != priority] + names[MAX_SESSIONS:]
    if deferred:
        resume = clients[deferred[0]]
    if priority in untried:
        deferred.append(priority)
    # Once all windows fit again and there are no sessions to rotate, the
    # next scan can start at the beginning and qualify for idle checks.
    if not clients and len(hosts) == len(windows):
        resume = 0
    result = {"procs": procs, "herdr": herdr, "sessions": sessions, "trees": trees,
              "deferredSessions": deferred, "deferred": hosts[MAX_WINDOWS:], "after": resume,
              "t3": t3_threads() if "--t3" in args else None}
    # The idle check needs the same host names, including Linux's truncation.
    # Never shortcut a rotating scan or retain a previous nonempty answer.
    if simple and not (procs or herdr or after or resume):
        result["idleCheck"] = {"hosts": b" ".join(sorted(_HOSTS_B)).decode(), "leaves": _IDLE_LEAVES,
                               "maxRoots": MAX_WINDOWS}
    return result


def main(args):
    thread_id = next((arg[9:] for arg in args if arg.startswith("--thread=")), None)
    output = _dumps(t3_threads(thread_id) if "--t3-only" in args else scan(args))
    if len(output) > 2 * 1024 * 1024:
        sys.exit(1)
    sys.stdout.write(output)


if __name__ == "__main__":
    import _signal
    _signal.signal(_signal.SIGTERM, lambda signum, frame: sys.exit(128 + signum))
    args = sys.argv[1:]
    if args == ["--t3-only", "--burst"]:
        # A newline requests one fresh snapshot. Each read closes SQLite
        # before waiting, so a quiet dock cannot hold up a WAL checkpoint.
        while True:
            main(args)
            sys.stdout.write("\n")
            sys.stdout.flush()
            if sys.stdin.buffer.read(1) != b"\n":
                break
    else:
        main(args)
