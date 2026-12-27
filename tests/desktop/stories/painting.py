# Draw only the visible part of a fold. The real grid, marks and animations
# must still be there when the same workspace opens again.
OPTIONS = dict(size=(1200, 800), settings=dict(motion="theme", menuButton="hidden", iconSize=36))
config('{ animations = { enabled = true }, input = { follow_mouse = 0 } }')
for name in ("padded", "shadowed"):
    shadow = '<rect width="40" height="40" opacity="0.04"/>' if name == "shadowed" else ""
    put(f".local/state/omarchy/current/icons/{name}.svg",
        '<svg xmlns="http://www.w3.org/2000/svg" width="40" height="40" viewBox="0 0 40 40">'
        + shadow + '<rect x="8" y="8" width="24" height="24" fill="red"/></svg>')
for name in ("padded", "shadowed", "foot", "btop", "htop", "nvim"):
    window(name, 1)
window("foot", 2)
goto(1); away(); start()
until(lambda: run("dock.dockWindows[0].animateSections && dock.windows.length === 7"))
until(lambda: len(rects("AppIcon", ws=1)) == 6)

# Both drawings need an optical enlargement. Only the one with a fully
# transparent margin can skip clipping, and only at the measured size.
def clipped(name, expected):
    source = run(f'dock.iconFor("{name}")')
    return f"/{name}.svg" in source and shows("SmoothIcon", source=source, clip=expected)

until(lambda: clipped("padded", False) and clipped("shadowed", True))
run('dock.setOption("iconSize", 39)')
until(lambda: clipped("padded", True))
run('dock.setOption("iconSize", 36)')
until(lambda: clipped("padded", False))

run("""(() => {
    const w = dock.dockWindows[0], section = w.workspaceDrag.sections.itemAt(0)
    const content = section.children.find(i => i.unfold !== undefined)
    const row = content.children.find(i => i.naturalLength !== undefined)
    w.contentItem.Window.window.frameSwapped.connect(() => {
        if (!row.visible || !content.clipped) return
        const cells = Array.from(row.children).filter(i => i.grow !== undefined)
        const hidden = cells.filter(i => i.opacity === 0)
        root.rowChanges.push([cells.length, hidden.length,
            hidden.every(i => i.visible && (w.vertical ? i.y : i.x) >= content.length)])
    })
    return true
})()""")
for edge in ("bottom", "left"):
    run(f'dock.setOption("position", "{edge}")')
    until(lambda: run("dock.position"), edge)
    sleep(.4); run("root.rowChanges = []")
    goto(2); sleep(.35); goto(1); sleep(.35)
    samples = run("root.rowChanges")
    assert any(hidden for count, hidden, outside in samples), samples
    assert all(count == 6 and outside for count, hidden, outside in samples), samples
    assert len(rects("AppIcon", ws=1)) == 6

# With no apps button, workspace changes still update the hidden grid.
# They must already be settled when the edge reveals the dock.
run('dock.setOption("autohide", "always")')
until(lambda: not run("dock.dockWindows[0].bodyItem.visible"))
goto(2)
until(lambda: run("dock.dockWindows[0].workspaceDrag.sections.itemAt(0).collapsed"))
assert run("""(() => {
    const section = dock.dockWindows[0].workspaceDrag.sections.itemAt(0)
    const content = section.children.find(i => i.unfold !== undefined)
    return content.progress === 0 && content.children.find(i => i.naturalLength !== undefined).opacity === 0
})()""")
point(1, 400)
until(lambda: shows("IconStack"))
until(lambda: shows("AppIcon", ws=2, key="foot"))
