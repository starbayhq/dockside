# Revisit a stack while it is still opening or folding. Empty workspaces
# in between grow a number and then have to give the room back.
OPTIONS = dict(settings=dict(layoutIcons=True))
config('{ animations = { enabled = true } }')
for ws in (1, 2, 3):
    for name in ("foot", "htop"): window(name, ws, f"{name} {ws}")
goto(1); start(); away()
until(lambda: run("dock.duration(100) === 100 && dock.dockWindows[0].animateSections"))


def labels():
    """One visible number per row, bold only on the current workspace."""
    return run("""(() => {
        const rows = dock.dockWindows[0].workspaceDrag.sections, labels = []
        function visit(item) {
            if (!item.visible) return
            if (item.text && item.font) labels.push([item.text, item.font.bold])
            for (const child of item.children) visit(child)
        }
        for (let i = 0; i < rows.count; i++) visit(rows.itemAt(i))
        return labels
    })()""")


# A complete fold still has intermediate frames. The layout files stay
# watched as focus moves and the two rows trade places.
assert run("dock.spaces.layoutIds") == ["1", "2", "3"]
assert labels() == [["1", True], ["2", False], ["3", False]]
run("""(() => {
    const w = dock.dockWindows[0], rows = w.workspaceDrag.sections
    w.layoutRowsChanged.connect(() => root.rowChanges.push(["layout", "rows"]))
    for (let i = 0; i < rows.count; i++) {
        const row = rows.itemAt(i)
        for (const name of ["section", "items", "plan"])
            row[name + "Changed"].connect(() => root.rowChanges.push([row.ws, name]))
    }
    return true
})()""")
run("root.frames = []")
goto(2); sleep(.4)
assert run("root.frames.length") > 2
run("root.frames = null")
until(lambda: shows("Section", ws=2, active=True) and len(rects("IconStack")) == 2)
assert labels() == [["1", False], ["2", True], ["3", False]]
assert sorted(run("root.rowChanges")) == [[1, "plan"], [1, "section"], [2, "plan"], [2, "section"]]
run("root.frames = []")
sleep(.3)
assert run("root.frames") == [], "the settled rows kept repainting"
run("root.frames = null")
assert run("dock.spaces.layoutIds") == ["1", "2", "3"]
# Reverse the crossfade while both pictures are still visible. Inspect
# the two opacities in the same frame, including after the reversal.
def blend():
    return run("""(() => {
        const first = dock.dockWindows[0].workspaceDrag.sections.itemAt(0)
        const content = first.children.find(i => i.unfold !== undefined)
        const row = content.children.find(i => i.naturalLength !== undefined)
        const stack = content.children.find(i => i.item && named(i.item) === "IconStack")
        if (!row.visible || !stack.visible) return null
        return [first.active, row.opacity, stack.opacity]
    })()""")

goto(1)
opening = until(lambda: (p := blend()) and p[0] and p[1] >= .3 and p)
goto(2)
closing = until(lambda: (p := blend()) and not p[0] and p)
for _, a, b in (opening, closing):
    assert 0 < a < 1 and 0 < b < 1 and abs(a + b - 1) < .0001, (a, b)
until(lambda: shows("Section", ws=2, active=True) and not blend())
goto(4); until(lambda: shows("Section", ws=4))
until(lambda: run("dock.spaces.layoutIds"), ["1", "2", "3", "4"])
for ws in (2, 1, 2, 5, 3, 1, 4, 2, 3, 5, 2, 1, 3, 1, 2):
    goto(ws)
    sleep(.04)  # Shorter than a fold, long enough to deliver changes to the dock.

def settled():
    return (inside("Section") == 3 and len(rects("Section", collapsed=True)) == 2
            and len(rects("AppIcon")) == 2 and shows("Section", ws=2, active=True)
            and run("dock.dockWindows[0].bodyItem.width === dock.dockWindows[0].fit.width"))
until(settled)
assert labels() == [["1", False], ["2", True], ["3", False]]
assert run("dock.spaces.layoutIds") == ["1", "2", "3"]
click(app("foot", 2)); until(focused, "foot 2")
away()
# IPC can announce an empty workspace while Wayland still has the old
# client active. Preserve a request in that gap and cancel it on refocus.
assert run("""(() => {
    const tracker = dock.children.find(i => named(i) === "Windows")
    const address = tracker.focusedWindow.address
    const badges = tracker.urgent
    tracker.checkAttention("activewindowv2", "")
    tracker.checkAttention("urgent", address)
    const pending = tracker.attention.requests[address] !== undefined
    tracker.checkAttention("activewindowv2", address)
    return pending && !tracker.hasRequests && tracker.urgent === badges
})()""")
# The icons of a folded workspace hop together. Their hit target stays put.
stack = rect("IconStack")
def heights():
    return sorted(y for key in ("foot", "htop") for x, y, w, h in rects("SmoothIcon", key=key) if stack[0] <= x < stack[0] + stack[2])
rest = heights()
assert len(rest) == 2
# The cached image spans the complete fan, without the slot padding. A
# tighter hit target would break clicking the stack while its icons hop.
assert run("""(() => {
    const section = dock.dockWindows[0].workspaceDrag.sections.itemAt(0)
    const content = section.children.find(i => i.unfold !== undefined)
    const stack = content.children.find(i => i.item && named(i.item) === "IconStack").item
    const fan = stack.children.find(i => i.layer.enabled)
    const icons = Array.from(fan.children).filter(i => named(i) === "SmoothIcon")
    return icons.length === 2 && fan.height < stack.height && fan.width + 2 * fan.x === stack.width
        && Math.min(...icons.map(i => i.x)) === 0
        && Math.max(...icons.map(i => i.x + i.width)) === fan.width
        && Math.min(...icons.map(i => i.y)) === 0
        && Math.max(...icons.map(i => i.y + i.height)) === fan.height
})()""")
run('dock.children.find(i => named(i) === "Windows").checkAttention("urgent", dock.windows.find(w => w.ws === 1).address)')
until(lambda: shows("IconStack", urgent=True))
until(lambda: len(now := heights()) == 2 and all(y < before for y, before in zip(now, rest)))
assert rect("IconStack") == stack
# Holding the button past the hover delay shouldn't open the stack
# under the press and lose the click.
pointer.jump(*spot("IconStack")); pointer.button(1)
stays(lambda: shows("Section", ws=1, collapsed=True), True, .7)
pointer.button(0); until(workspace, 1)
until(lambda: shows("Section", ws=1, active=True))
click(app("htop", 1)); until(focused, "htop 1")
away()

# A large folded row releases its delegates and their model. Closing one
# application while it is folded must not bring that key back on reopening.
extras = [window(f"large-{i}", 1) for i in range(8)]
def row_keys():
    return run("""(() => {
        const first = dock.dockWindows[0].workspaceDrag.sections.itemAt(0)
        const keys = first.data.find(i => named(i) === "KeyedModel")
        return Array.from({length: keys.count}, (_, i) => keys.get(i).key)
    })()""")
until(lambda: len(row_keys()) == 10)
goto(2)
until(lambda: row_keys() == [])
extras[-1].kill()
until(lambda: query("windowCount") == 13)
goto(1)
expected = {"foot", "htop", *(f"large-{i}" for i in range(7))}
until(lambda: set(row_keys()) == expected and len(rects("AppIcon", ws=1)) == 9)

# Closing several apps together must retire every cell, even if their
# animations finish on the same frame and all queue a removal.
until(lambda: run("dock.dockWindows[0].workspaceDrag.sections.itemAt(0).animateCells"))
for extra in extras[:3]: extra.kill()
expected -= {"large-0", "large-1", "large-2"}
until(lambda: set(row_keys()) == expected and len(rects("AppIcon", ws=1)) == 6)
until(lambda: run("dock.dockWindows[0].workspaceDrag.sections.itemAt(0).leaving.size") == 0)

# A layout mark and its digit can travel together, provided neither font
# weight needs space outside the label. Even the hidden weight must fit.
number = """dock.dockWindows[0].workspaceDrag.sections.itemAt(0).children
    .find(i => i.length !== undefined && i.unfold === undefined).children[0]"""
until(lambda: run(f"{number}.layer.enabled"))
run('dock.setOption("layoutIcons", false)')
until(lambda: run(f"!{number}.layer.enabled"))
run('dock.setOption("layoutIcons", true)')
until(lambda: run(f"{number}.layer.enabled"))
run(f"{number}.children.find(i => i.font && !i.font.bold).font.pixelSize = 128")
until(lambda: run(f"!{number}.layer.enabled"))
