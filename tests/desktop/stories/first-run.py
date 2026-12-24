# The first start: the welcome card, and Omarchy's own dock out of the way.
OPTIONS = dict(settings=dict(onboardingSeen=False))
for name, value in dict(enabled="true", visibility="first-app", background="glassy").items(): put("cli/" + name, value + "\n")
put("bin/omarchy", f"""#!/bin/bash
cd {HOME}/cli
case "$*" in
  "dock visibility"|"dock background") cat $2 ;;
  "dock visibility "*|"dock background "*) echo $3 > $2; echo "$*" >> asked ;;
  "plugin disable omarchy.dock") echo false > enabled; echo "$*" >> asked ;;
  "plugin enable omarchy.dock") echo true > enabled; echo "$*" >> asked ;;
  "plugin list --json") echo "[{{\\"id\\":\\"omarchy.dock\\",\\"enabled\\":$(<enabled)}}]" ;;
  *) exit 1 ;;
esac
""", 0o755)
put("bin/omarchy-shell", f'#!/bin/bash\n[[ $(<{HOME}/cli/enabled) == true && "$*" == "omarchy.dock refresh" ]]\n', 0o755)
def told(): return open(HOME + "/cli/asked").read().splitlines() if os.path.exists(HOME + "/cli/asked") else []
window("foot", 1); start()
until(lambda: shows("Welcome")); sleep(.5); picture("welcome")
# Nothing is changed before it is asked for.
assert told() == []
click(text("Hide it")); until(told, ["dock visibility off"]); until(lambda: saved().get("omarchyDockRestore"), "first-app")
assert not saved().get("onboardingSeen")
# The card then says how to go on.
sleep(.5); picture("hidden"); click(text("Keep hidden")); until(lambda: saved().get("onboardingSeen")); until(lambda: shows("Welcome"), False)
stop()

# Asked for beforehand: no question, and this dock waits for the other to go.
for name in ("asked",): open(HOME + "/cli/" + name, "w").close()
put("cli/visibility", "always\n"); save(onboardingHideDock=True)
start(wait=False); until(told, ["dock visibility off"], 8); until(lambda: "dockside" in layers(), seconds=8)
until(lambda: saved().get("onboardingHideDock"), False)
until(lambda: shows("Welcome")); text("Keep hidden"); picture("asked-beforehand")

# Omarchy has installed another version and goes on with this one: said once, with a way on.
records("omarchy-notification-send"); run("root.installed = '9.9.9'")
until(asked, ["omarchy-notification-send Dockside 9.9.9 is installed Click to restart Omarchy’s shell. Until then the old version keeps running, and parts of it may not open. --sticky --transient --exec omarchy restart shell"])
