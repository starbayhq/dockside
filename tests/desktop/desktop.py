"""The desktop a story plays on, seen from inside: windows, the pointer and the
keys, the dock's own state and pictures of it. Started by run.sh."""
import ast, glob, json, os, re, shutil, socket, subprocess, sys, time

HOME, RUN, OUT, KIT, TREE = os.environ["HOME"], os.environ["XDG_RUNTIME_DIR"], "/home/out", "/home/kit", "/home/tree"
sys.path.insert(0, KIT)


def options(story):
    """A story starts with OPTIONS = dict(...)."""
    for part in ast.parse(open(f"{KIT}/{story}.py").read()).body:
        if isinstance(part, ast.Assign) and getattr(part.targets[0], "id", "") == "OPTIONS":
            return eval(ast.unparse(part.value))
    return {}


if sys.argv[1] == "size":
    print("x".join(str(2 * n) for n in options(sys.argv[2]).get("size", (960, 540))))
    sys.exit()

# ---- Hyprland ----------------------------------------------------------------


def hypr(command):
    s = socket.socket(socket.AF_UNIX)
    s.connect(f"{RUN}/hypr/{os.environ['HYPRLAND_INSTANCE_SIGNATURE']}/.socket.sock")
    s.send(command.encode())
    answer = b""
    while part := s.recv(65536):
        answer += part
    s.close()
    return answer.decode()


def ask(what): return json.loads(hypr("j/" + what))


def dispatch(lua):
    answer = hypr("dispatch " + lua)
    assert "ok" in answer[:8], f"{lua}: {answer[:300]}"


def config(lua): dispatch(f"(function() hl.config({lua}); return hl.dsp.no_op() end)()")


def clients(): return [c for c in ask("clients") if c["mapped"]]


def spaces():
    """{workspace: [apps]}, as Hyprland has them."""
    found = {}
    for c in clients(): found.setdefault(c["workspace"]["name"], []).append(c["class"])
    return {name: sorted(apps) for name, apps in sorted(found.items())}


def focused(): return next((c["title"] for c in clients() if c["focusHistoryID"] == 0), None)
def workspace(): return ask("activeworkspace")["id"]
def goto(ws): dispatch(f'hl.dsp.focus({{ workspace = "{ws}" }})')


def layers():
    found = {}
    for output in ask("layers").values():
        for level in output["levels"].values():
            for l in level: found.setdefault(l["namespace"], (l["x"], l["y"], l["w"], l["h"]))
    return found


# ---- waiting -------------------------------------------------------------------


def until(what, wanted=True, seconds=5):
    """Waits for what() to be `wanted`, or for anything true."""
    end = time.monotonic() + seconds
    while True:
        value = what()
        if value == wanted or (wanted is True and value): return value
        if time.monotonic() > end:
            raise AssertionError(f"line {story_line()}: wanted {wanted!r}, got {value!r}")
        time.sleep(0.03)


def stays(what, wanted, seconds=0.6):
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        assert (value := what()) == wanted, f"line {story_line()}: wanted {wanted!r} to stay, got {value!r}"
        time.sleep(0.05)


def story_line():
    frame = sys._getframe()
    while frame and frame.f_code.co_filename.startswith(KIT + "/desktop"): frame = frame.f_back
    return frame.f_lineno if frame else "?"


sleep = time.sleep

# ---- windows ---------------------------------------------------------------------

started = []


def program(*command, **kw):
    p = subprocess.Popen(command, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, **kw)
    started.append(p)
    return p


def window(app, ws, title=None, run=("sleep", "3600")):
    before = len(clients())
    goto(ws)
    p = program("foot", "-a", app, "-T", title or app, *run)
    until(lambda: len(clients()) > before)
    return p


# ---- the dock --------------------------------------------------------------------

shell = None
settings = HOME + "/.config/dockside/config.json"


def put(path, text="", mode=None):
    path = os.path.join(HOME, path)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f: f.write(text)
    if mode: os.chmod(path, mode)
    return path


def saved(): return json.load(open(settings)) if os.path.exists(settings) else {}
def save(**kw): put(settings, json.dumps(kw))


def records(name, body=""):
    """A stand-in for a program, which writes down what it was asked."""
    put(f"bin/{name}", f'#!/bin/bash\nprintf "%s\\n" "$(basename "$0") $*" >> {HOME}/asked\n{body}\n', 0o755)


def asked(): return open(HOME + "/asked").read().splitlines() if os.path.exists(HOME + "/asked") else []


def start(wait=True):
    global shell
    command = ["quickshell", "--no-color"]
    if os.environ.get("MEASURE_RETENTION") == "1":
        command += ["--log-rules", "qt.qml.gc.allocatorStats=true"]
    shell = subprocess.Popen(command + ["-p", HOME + "/shell"], stdout=open(OUT + "/dock.log", "a" if shell else "w"), stderr=subprocess.STDOUT)
    if wait:
        until(lambda: "dockside" in layers() or shell.poll() is not None, seconds=10)
        assert shell.poll() is None, "the shell ended"
        until(lambda: run("dock.dockWindows.length > 0 && dock.dockWindows[0].ready"))
        sleep(0.3)


def set_display(scale):
    """Set and verify the actual nested mode. Hyprland may default to 60 Hz."""
    hz = int(os.environ["DOCKSIDE_HZ"])
    width, height = (2 * n for n in size)
    sway = glob.glob(f"{RUN}/sway-ipc*")[0]
    name = ask("monitors")[0]["name"]
    dispatch('(function() hl.monitor({output="%s", mode="%dx%d@%d", position="auto", scale=%s}) return hl.dsp.no_op() end)()'
             % (name, width, height, hz, scale))
    until(lambda: (m := ask("monitors")[0])["scale"] == scale and m["refreshRate"] == hz)
    mode = json.loads(subprocess.check_output(["swaymsg", "-s", sway, "-t", "get_outputs", "-r"]))[0]["current_mode"]
    monitor = ask("monitors")[0]
    assert (mode["width"], mode["height"], mode["refresh"]) == (width, height, hz * 1000), mode
    assert (monitor["width"], monitor["height"], monitor["refreshRate"]) == (width, height, hz), monitor
    print(f'Sway {mode["refresh"] / 1000:g} Hz    Hyprland {monitor["refreshRate"]:g} Hz    scale {scale}x', flush=True)


def measurement_shell():
    """Give both docks the same Omarchy services and instantiate only one."""
    os.symlink("/usr/share/omarchy/shell/services", HOME + "/shell/Services")
    os.symlink("/usr/share/omarchy/shell/plugins/dock", HOME + "/shell/Stock")
    shutil.copy(KIT + "/measure.qml", HOME + "/shell/shell.qml")


def cpu_times():
    """Milliseconds of processor time for the shell and its completed helpers."""
    # Linux's per-process CPU clock counts all threads, even ones that
    # have exited, without rounding short measurements to whole ticks.
    process_clock = (~shell.pid << 3) | 2  # MAKE_PROCESS_CPUCLOCK(pid, CPUCLOCK_SCHED)
    own = time.clock_gettime_ns(process_clock) / 1e6
    fields = open(f"/proc/{shell.pid}/stat").read().rsplit(")", 1)[1].split()
    return own, sum(map(int, fields[13:15])) * 1000 / os.sysconf("SC_CLK_TCK")


def cost():
    return sum(cpu_times())


def memory():
    rows = dict(l.split(":", 1) for l in open(f"/proc/{shell.pid}/smaps_rollup").read().splitlines()[1:])
    return sum(int(rows[k].split()[0]) for k in ("Private_Clean", "Private_Dirty")) / 1024


def graphics():
    """GPU render time where the driver exports per-client DRM counters."""
    engines = {}
    for path in glob.glob(f"/proc/{shell.pid}/fdinfo/*"):
        try: info = open(path).read()
        except OSError: continue
        client = re.search(r"^drm-client-id:\s*(\d+)", info, re.M)
        busy = re.search(r"^drm-engine-(?:gfx|render):\s*(\d+) ns", info, re.M)
        if client and busy:
            # Several descriptors can refer to the same render context.
            engines[client[1]] = int(busy[1])
    return sum(engines.values()) / 1e6 if engines else None


def measure_render(name, work):
    from thread_profile import profile, snapshot
    tasks = f"/proc/{shell.pid}/task"
    threads, gpu = snapshot(tasks, shell.pid), graphics()
    process, children = cpu_times()
    work()
    end_process, end_children = cpu_times()
    after = graphics()
    own, helpers = end_process - process, end_children - children
    used = own + helpers
    counters = profile(threads, snapshot(tasks, shell.pid), own)
    waits = counters["switches"] if counters["switches"] is not None else "unavailable"
    render = None if gpu is None or after is None or after < gpu else after - gpu
    busy = "unavailable" if render is None else f"{render:.2f} ms"
    parts = counters["threads"]
    # Keep the full breakdown in active.json, including workers that slept.
    detail = "".join(f"    {thread} {ms:.2f} ms" for thread, ms in parts.items()
                     if ms >= .01 or thread in ("GUI", "QSGRenderThread"))
    print(f"{name}    CPU {used:.2f} ms    shell {own:.2f} ms    helpers {helpers:.2f} ms"
          f"{detail}    unattributed {counters['unattributed']:.2f} ms    GPU {busy}"
          f"    voluntary switches {waits}    private {memory():.2f} MiB", flush=True)
    return dict(cpu=used, shell=own, helpers=helpers, gpu=render, **counters)


def stop():
    shell.terminate()
    shell.wait(5)


def call(target, *args):
    p = subprocess.run(["quickshell", "--no-color", "ipc", "-p", HOME + "/shell", "call", target, *args], capture_output=True, text=True, timeout=5)
    return p.stdout


def ipc(*args): return call("dockside", *args)


def query(*args):
    answer = call("test", *args).strip().splitlines()
    assert answer and re.match(r'[\[{"\d\-tfn]', answer[-1]), f"line {story_line()}: {args}: {answer}"
    return json.loads(answer[-1])


def run(code): return query("run", f"({code})")


def action(name, signal="pressAction"):
    return run(f"""(() => {{
        function find(item) {{
            if (!item.visible || !item.enabled) return false
            if (["AppsButton", "IconMouse", "DockMouse", "MouseArea", "MinimizedTile"].includes(named(item))
                    && !item.Accessible.ignored && item.Accessible.name === {json.dumps(name)}) {{
                item.Accessible.{signal}()
                return true
            }}
            for (const child of item.children) if (find(child)) return true
            return false
        }}
        return find(dock.dockWindows[0].contentItem)
    }})()""")


SPACE = {"DockWindow": "dockside", "Overlay": "dockside-overlay", "SettingsPanel": "dockside-settings",
         "OverlayWindow": "omarchy-dock-apps"}


def rects(type, **props):
    """(x, y, width, height) on the screen of each part like this."""
    at = layers()
    return [(at[SPACE[w]][0] + x, at[SPACE[w]][1] + y, wide, high)
            for w, x, y, wide, high in query("locations", type, json.dumps(props)) if SPACE.get(w) in at]


def rect(type, nth=0, **props):
    """The first one, or another, once it has stopped moving."""
    def there():
        found = rects(type, **props)
        return len(found) > nth and found[nth]
    last = until(there)
    while True:
        sleep(0.05)
        now = until(there)
        if now == last: return now
        last = now


def spot(type, nth=0, **props):
    x, y, w, h = rect(type, nth, **props)
    return x + w / 2, y + h / 2


def app(key, ws=1): return spot("AppIcon", key=key, ws=ws)
def text(words): return spot("", text=words)
def shows(type, **props): return len(rects(type, **props)) > 0


def menu(): return run("dock.dockWindows.some(w => w.menuOpen)")


def inside(type):
    """How many of a type the dock has, also those that don't show."""
    return query("inside", type)


def apps_and_folder():
    """What most stories start from: three workspaces with apps, and a folder."""
    for n in ("a.txt", "b.txt", "report.pdf", "song.mp3", "Sub/inner.txt"): put("Downloads/" + n, n + "\n")
    window("foot", 1, "Shell"); window("foot", 1, "Logs"); window("htop", 1)
    window("btop", 2); window("nvim", 3); goto(1)
    start()


def shell_command():
    """omarchy-shell, for programs that talk to the dock."""
    put("bin/omarchy-shell", f'#!/bin/bash\n[[ $1 == -q ]] && shift\nexec quickshell ipc -p {HOME}/shell call "$@" 2>/dev/null\n', 0o755)


# ---- hands -------------------------------------------------------------------------

from pointer import Pointer
size = options(sys.argv[2]).get("size", (960, 540))
pointer = Pointer(*size)


def point(where, *rest): pointer.move(*(where if isinstance(where, tuple) else (where, *rest)))
def click(where): pointer.click(*where)
def rclick(where): pointer.rclick(*where)


def open_menu(where):
    rclick(where)
    until(menu)
    sleep(0.2)


def drag(a, b, **kw): pointer.drag(a, b, **kw)
def away(): pointer.move(40, 40)
def key(*names):
    for n in names: subprocess.run(["wtype", "-k", n])
def type_in(words): subprocess.run(["wtype", words])


def picture(name, *area):
    """Of the whole screen, or of x, y, width, height."""
    part = ["-g", "%d,%d %dx%d" % area] if area else []
    subprocess.run(["grim", *part, f"{OUT}/{name}.png"], stderr=subprocess.DEVNULL)


# ---- the story ------------------------------------------------------------------------


def play(story):
    import traceback
    chosen = options(story)
    theme = HOME + "/.local/state/omarchy/current/theme"
    os.makedirs(theme)
    shutil.copy(f"{KIT}/themes/{chosen.get('theme', 'dark')}.toml", theme + "/colors.toml")
    os.makedirs(HOME + "/shell")
    for name, target in dict(Commons="/usr/share/omarchy/shell/Commons", Ui="/usr/share/omarchy/shell/Ui", Dock=TREE).items():
        os.symlink(target, f"{HOME}/shell/{name}")
    shutil.copy(KIT + "/shell.qml", HOME + "/shell/shell.qml")
    put(".config/omarchy/language", chosen.get("language", "en") + "\n")
    save(**{**dict(autohide="off", onboardingSeen=True), **chosen.get("settings", {})})
    failed = False
    # Without a keyboard on the seat, nothing can take the focus.
    program("wtype", "-s", "1000000", "-k", "F12")
    try:
        path = f"{KIT}/{story}.py"
        exec(compile(open(path).read(), path, "exec"), globals())
    except BaseException:
        failed = True
        traceback.print_exc()
        try:
            picture("failed")
            print("\n".join(run("typeof tree === 'function' ? tree() : []")[:200]))
        except BaseException: pass
    finally:
        if shell and shell.poll() is None: stop()
        for p in started: p.kill()
    if os.path.exists(OUT + "/dock.log"):
        wrong = [l for l in open(OUT + "/dock.log") if re.search(r"\b(WARN|ERROR|FATAL)\b|Error:", l) and not any(re.search(e, l) for e in EXPECTED + chosen.get("expected", []))]
        if wrong:
            failed = True
            print("the dock said:\n" + "".join(dict.fromkeys(wrong)))
    sys.exit(failed)


# Without a session bus or Omarchy's own files.
EXPECTED = [r"dbus", r"no-bus"]

if __name__ == "__main__": play(sys.argv[2])
