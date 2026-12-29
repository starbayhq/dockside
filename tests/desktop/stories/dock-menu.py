# Open the whole dock without moving the pointer or exposing an apps button.
OPTIONS = dict(settings=dict(collapse=True, collapseSingle=True, motion="reduced", menuButton="hidden",
    autohide="always", folders=[dict(path="~/Downloads", view="grid")]))
put("Downloads/first.txt", "test")
config('{ cursor = { no_warps = true }, input = { follow_mouse = 0 } }')
window("htop", 2, "Other")
window("foot", 1, "Shell"); window("foot", 1, "Logs")
away(); start()


def tucked(): return run("!dock.dockShown")
def selected():
    return run("""(() => {
        const overlay = windows().find(o => named(o) === "Overlay")
        const menu = overlay?.contentItem.children.find(i => i.item && named(i.item) === "OverflowMenu")?.item
        if (!menu?.visible) return null
        const list = menu.children.find(c => c.currentIndex !== undefined)
        return list.activeFocus && list.currentItem?.Accessible.name
    })()""")


until(lambda: run("dock.focusedWindow?.key"), "foot")
until(tucked)
assert not run("dock.dockWindows[0].overflowing")
ipc("menu"); until(selected, "1 · Foot")
key("Right"); text("Close all (2)")
key("Escape"); until(selected, "1 · Foot")
key("Return"); until(focused, "Shell"); until(tucked)

ipc("menu"); until(selected)
key("End", "Return"); text("first.txt")
key("Home", "space"); until(lambda: shows("QuickLook"))
key("Escape", "Escape"); until(tucked)

# The active workspace can change while the hidden dock defers layout.
run('dock.setOption("menuButton", "grid")')
until(lambda: run("dock.dockWindows[0].deferRows"))
goto(2); until(focused, "Other")
ipc("menu"); until(selected, "2 · htop")
key("Home", "Down"); until(selected, "Workspace 1")
key("Return"); until(focused, "Shell"); until(tucked)
ipc("menu"); until(selected, "1 · Foot")
key("Down", "Down"); until(selected, "2 · htop")
key("Return"); until(focused, "Other"); until(tucked)

# Repeating the command dismisses the whole menu, including its submenu.
ipc("settingsPage", "icons"); text("Icon size")
ipc("menu"); until(selected, "2 · htop")
assert not run("dock.settingsOpen")
key("Menu"); until(lambda: shows("ContextMenu"))
ipc("menu"); until(tucked); assert not menu()
assert focused() == "Other"
dispatch('hl.dsp.window.fullscreen({ mode = "fullscreen" })')
until(lambda: run("dock.dockWindows[0].obscured"))
ipc("menu"); stays(menu, False, .2)
dispatch('hl.dsp.window.fullscreen({ mode = "fullscreen" })')
until(lambda: run("!dock.dockWindows[0].obscured"))
ipc("menu"); until(selected)
run("root.sessionLocked = true"); until(menu, False)
ipc("menu"); stays(menu, False, .2)
