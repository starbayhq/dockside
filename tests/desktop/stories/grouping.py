# A generic launcher may open a separately pinned browser. The app grid
# can also start a particular terminal that shares the Terminal pin.
OPTIONS = dict(settings=dict(pins=["omarchy-terminal", "omarchy-browser", "web-test"]))
records("uwsm-app")


def entry(key, category):
    put(f".local/share/applications/{key}.desktop",
        f"[Desktop Entry]\nType=Application\nName={key}\nExec=true\nCategories={category};\n")


entry("omarchy-terminal", "System")
entry("omarchy-browser", "Network")
entry("web-test", "WebBrowser")
entry("term-test", "TerminalEmulator")
entry("term-other", "TerminalEmulator")
away(); start()


def pending(): return run('dock.launching')
def dot(key): return run(f'dock.isLaunching("{key}")')


run('dock.launch("omarchy-browser")')
until(asked, ["uwsm-app -- gtk-launch -- omarchy-browser.desktop"])
assert dot("omarchy-browser")
window("web-test", 1)
until(lambda: shows("AppIcon", key="web-test"))
until(pending, False)

# An existing browser can return from the minimized stack while the next
# launch is pending. Only a new window can clear the dot.
until(lambda: run("dock.focusedWindow?.key"), "web-test")
ipc("minimize"); until(lambda: query("minimizedCount"), 1)
run('dock.trackLaunch("omarchy-browser")')
run('dock.restoreMinimized(dock.minimizedWindows[0], 1)')
until(lambda: query("windowCount"), 1)
assert dot("omarchy-browser")

# A pin change reassigns the old window. It doesn't fulfill a new request.
run('dock.togglePin("web-test")')
until(lambda: shows("AppIcon", key="omarchy-browser"))
assert dot("omarchy-browser")
window("web-test", 1, "Second browser"); until(pending, False)

run('dock.trackLaunch("term-test")')
assert dot("omarchy-terminal") and not dot("term-test")
window("term-other", 1)
until(lambda: shows("AppIcon", key="omarchy-terminal"))
assert dot("omarchy-terminal")
run('dock.togglePin("term-test")')
until(lambda: dot("term-test"))
assert not dot("omarchy-terminal")
run('dock.togglePin("term-test")')
until(lambda: dot("omarchy-terminal"))
window("term-test", 1); until(pending, False)
assert run("dock.windows.filter(w => w.key === 'omarchy-terminal').length") == 2
