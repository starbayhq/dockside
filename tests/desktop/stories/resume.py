# Only the nested compositor powers down. The lock belongs to the test shell.
OPTIONS = dict(settings=dict(motion="reduced", collapse=False))
apps_and_folder()

def power(on):
    action = "enable" if on else "disable"
    dispatch(f'hl.dsp.dpms({{ action = "{action}" }})')
    until(lambda: ask("monitors")[0]["dpmsStatus"], on)
    until(lambda: run("dock.displayAwake"), on)

def quiet():
    return run("!dock.dockShown && !dock.animates && !dock.outputs.active && !dock.dockWindows[0].busy")

def resumed():
    return run("dock.dockShown && dock.animates && !dock.dockWindows[0].fitFrozen")

# Sleeping dismisses a menu and releases its keyboard grab even without a lock.
open_menu(app("foot")); away(); power(False); until(quiet)
power(True); until(resumed); assert not menu()
click(app("btop", 2)); until(focused, "btop")

# The display can wake before unlock. A folder must stay closed, and a
# workspace change during the interruption must be reflected on return.
click(spot("FolderIcon")); until(lambda: run("dock.dockWindows[0].folderOpen"))
away(); run("root.sessionLocked = true"); until(quiet)
power(False); goto(3); power(True); until(quiet)
run("root.sessionLocked = false"); until(resumed)
assert not run("dock.dockWindows[0].folderOpen")
until(lambda: shows("Section", ws=3, active=True))
click(app("htop")); until(focused, "htop")
open_menu(app("foot")); key("Escape"); until(menu, False)
