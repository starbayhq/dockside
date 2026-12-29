# An unfocused screen can switch workspaces without a Hyprland event.
# Only the display showing the fullscreen window should lose its dock.
OPTIONS = dict(settings=dict(autohide="off", motion="reduced"))
config('{ input = { follow_mouse = 0 }, cursor = { no_warps = true } }')
first = ask("monitors")[0]["name"]
put(".local/state/omarchy/monitors/workspaces", f"0\t{first}\tone\n1\tSECOND\ttwo\n")
window("foot", 1)
subprocess.run(["hyprctl", "output", "create", "headless", "SECOND"], stdout=subprocess.DEVNULL, check=True)
until(lambda: len(ask("monitors")), 2)
dispatch('hl.dsp.focus({ monitor = "SECOND" })')
other = window("htop", 12); window("btop", 11)
away(); start()


def hidden(): return run("dock.dockWindows.filter(w => !w.shown).map(w => w.screen.name)")


until(lambda: run("dock.dockWindows.filter(w => w.ready).length"), 2)
dispatch('hl.dsp.focus({ monitor = "SECOND" })')
until(lambda: run("dock.activeWs"), 11)
dispatch('hl.dsp.window.fullscreen({ mode = "fullscreen" })'); until(hidden, ["SECOND"])
assert not run("dock.watchFullscreen")
dispatch(f'hl.dsp.workspace.move({{ workspace = "11", monitor = "{first}" }})')
goto(11); until(hidden, [first])
dispatch('hl.dsp.workspace.move({ workspace = "11", monitor = "SECOND" })')
until(hidden, ["SECOND"])
goto(1); until(focused, "foot"); until(lambda: run("dock.watchFullscreen"))
for ws, expected in ((12, []), (11, ["SECOND"])):
    dispatch(f'(function() hl.get_monitor("SECOND"):set_workspace("{ws}"); return hl.dsp.no_op() end)()')
    until(lambda: next(m["activeWorkspace"]["id"] for m in ask("monitors") if m["name"] == "SECOND"), ws)
    until(hidden, expected)
    assert focused() == "foot"
    assert next(m["name"] for m in ask("monitors") if m["focused"]) == first

# The extra monitor checks stop when that display has no second workspace.
other.terminate()
until(lambda: "12" not in spaces())
until(lambda: not run("dock.watchFullscreen"))
assert hidden() == ["SECOND"]
