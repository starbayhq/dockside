# Through Omarchy's own shell and commands, as the guide says: added, updated,
# turned off and on, and removed.
OPTIONS = dict(size=(1280, 720))
log = OUT + "/omarchy.log"


def sh(command):
    p = subprocess.run(["bash", "-c", command], capture_output=True, text=True, timeout=60)
    assert p.returncode == 0, f"line {story_line()}: {command}: {p.stdout}{p.stderr}"
    return p.stdout


def reminders(): return int(sh("omarchy-shell notifications count"))
def there(): return "dockside" in layers()


def release(version):
    """The next version in the checkout, and the update to it."""
    for name in "manifest.json", "Dockside.qml":
        old = open(f"{HOME}/checkout/{name}").read()
        put(f"checkout/{name}", re.sub(r'(version"?: )"[\d.]+"', rf'\1"{version}"', old, count=1))
    sh(f"cd ~/checkout && {commit} && omarchy plugin update starbay.dockside --yes")


# Omarchy starts its shell from Hyprland and logs to the journal. Here it gets a
# session bus, for the notifications, and a file.
bus = f"unix:path={RUN}/bus"
program("dbus-daemon", "--session", "--address=" + bus, "--nofork", "--nopidfile"); until(lambda: os.path.exists(RUN + "/bus"))
put("bin/systemd-cat", f'#!/bin/bash\nshift 3\nDBUS_SESSION_BUS_ADDRESS={bus} exec "$@" >> {log} 2>&1\n', 0o755)
os.environ["DBUS_SESSION_BUS_ADDRESS"] = bus
shutil.copytree(TREE, HOME + "/checkout", ignore=shutil.ignore_patterns(".git"))
commit = "git add -A && git -c user.name=Test -c user.email=test@localhost commit -qm Version"
sh(f"cd ~/checkout && git init -q && {commit}")
window("foot", 1, "One")
dispatch('hl.dsp.exec_cmd("omarchy-launch-shell")')
until(lambda: subprocess.run(["omarchy-shell", "shell", "ping"], capture_output=True).returncode, 0, seconds=15)

sh('cd ~/checkout && omarchy plugin add "$PWD" --enable --yes'); until(there)
sleep(1); picture("added"); assert reminders() == 0

# An update asks for a restart, and doesn't ask again after it.
release("9.9.8"); until(reminders, 1); picture("updated")
sh("omarchy restart shell"); until(there); sleep(2)
picture("restarted"); assert reminders() == 0
# A click on the reminder does it too.
release("9.9.9"); until(reminders, 1); sleep(.5)
before = open(log).read().count("Configuration Loaded")
click((1100, 75)); until(lambda: open(log).read().count("Configuration Loaded") > before, seconds=15); until(there); sleep(2)
picture("clicked"); assert reminders() == 0

sh("omarchy plugin disable starbay.dockside"); until(there, False)
sh("omarchy plugin enable starbay.dockside"); until(there); sleep(.5)
sh("omarchy plugin remove starbay.dockside --yes"); until(there, False); sleep(.5)
assert os.listdir(HOME + "/.config/omarchy/plugins") == [] and os.path.exists(settings)
wrong = [l for l in open(log) if re.search("dockside|VMEMetaObject", l) and re.search("WARN|ERROR", l) and "outside of the config folder" not in l]
assert not wrong, "".join(wrong)
