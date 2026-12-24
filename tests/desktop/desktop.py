"""The desktop a story plays on, seen from inside: windows, the pointer and the
keys, the dock's own state and pictures of it. Started by run.sh."""
import ast, json, os, re, shutil, socket, subprocess, sys, time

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
    shell = subprocess.Popen(["quickshell", "--no-color", "-p", HOME + "/shell"], stdout=open(OUT + "/dock.log", "a" if shell else "w"), stderr=subprocess.STDOUT)
    if wait:
        until(lambda: "dockside" in layers() or shell.poll() is not None, seconds=10)
        assert shell.poll() is None, "the shell ended"
        until(lambda: run("dock.dockWindows.length > 0 && dock.dockWindows[0].ready"))
        sleep(0.3)


def stop():
    shell.terminate()
    shell.wait(5)


def call(target, *args):
    p = subprocess.run(["quickshell", "--no-color", "ipc", "-p", HOME + "/shell", "call", target, *args], capture_output=True, text=True, timeout=5)
    return p.stdout


def ipc(*args): return call("dockside", *args)


def run(code):
    answer = call("test", "run", f"({code})").strip().splitlines()
    assert answer and re.match(r'[\[{"\d\-tfn]', answer[-1]), f"line {story_line()}: {code}: {answer}"
    return json.loads(answer[-1])


SPACE = {"DockWindow": "dockside", "Overlay": "dockside-overlay", "SettingsPanel": "dockside-settings"}


def rects(type, **props):
    """(x, y, width, height) on the screen of each part like this."""
    at = layers()
    return [(at[SPACE[w]][0] + x, at[SPACE[w]][1] + y, wide, high)
            for w, x, y, wide, high in run(f"spots({json.dumps(type)}, {json.dumps(props)})") if SPACE.get(w) in at]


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
    return run("(() => { let n = 0; const look = i => { if (named(i) === '%s') n++; Array.from(i.children).forEach(look) };"
               " look(dock.dockWindows[0].contentItem); return n })()" % type)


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
            print("\n".join(run("tree()")[:200]))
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
