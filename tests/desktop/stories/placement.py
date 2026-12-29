# Drag a long row to a shorter edge with a bar across one end.
OPTIONS = dict(size=(960, 540), settings=dict(position="bottom", motion="reduced",
    iconSize=52, collapse=False, folders=[]))
config('{ input = { follow_mouse = 0 }, cursor = { no_warps = true } }')
for i in range(11): window(f"app-{i}", 1)
away(); start()
until(lambda: run("dock.windows.length"), 11)
run("""(() => {
    root.bar = Qt.createQmlObject(`import QtQuick
        import Quickshell
        import Quickshell.Wayland
        PanelWindow {
            property string position: "top"
            property int barSize: 32
            readonly property bool vertical: position === "left"
            WlrLayershell.namespace: "test-bar"
            anchors { left: true; top: true; right: !vertical; bottom: vertical }
            implicitHeight: vertical ? 0 : barSize
            implicitWidth: vertical ? barSize : 0
            exclusionMode: ExclusionMode.Normal
            exclusiveZone: barSize
        }`, root)
    return true
})()""")
until(lambda: "test-bar" in layers())


def bounds():
    return run("""dock.dockWindows.map(w => [w.screenX + w.bodyItem.x, w.screenY + w.bodyItem.y,
        w.bodyItem.width, w.bodyItem.height])[0]""")


def move(edge, target):
    old = run("dock.position")
    drag(spot("AppsButton"), target, drop=False)
    until(lambda: "dockside-move" in layers())
    assert run("dock.position") == old
    x, y, _, _ = layers()["dockside-move"]
    dx, dy, width, height = run("""(() => {
        const loader = dock.dockWindows[0].appsButton.children.find(i => i.item)
        const box = loader.item.contentItem.children[0]
        return [box.x, box.y, box.width, box.height]
    })()""")
    pointer.button(0)
    until(lambda: run("dock.position"), edge)
    until(lambda: "dockside-move" not in layers())
    until(bounds, [x + dx, y + dy, width, height])


move("left", (2, 270))
left = bounds()
assert left[1] >= 32 and left[2] < 52
# With smart hiding the compositor gives the bar first claim on the
# corner. Don't lose another bar's worth of space or move the row.
run('dock.setOption("autohide", "smart")')
until(lambda: layers()["dockside"][1], 32)
pointer.jump(1, 270); until(bounds, left)
move("right", (958, 270))
move("bottom", (480, 538))
assert bounds()[3] > left[2]

# The bar can take the target during a drag. Don't send the dock to
# a third edge on release.
run('dock.settings.change({ autohide: "off", iconSize: 32, collapse: true, previews: false })')
until(lambda: run("dock.dockWindows[0].exclusiveZone > 0"))
drag(spot("AppsButton"), (1, 270), drop=False)
until(lambda: "dockside-move" in layers())
run('root.bar.position = "left"')
until(lambda: "dockside-move" not in layers())
pointer.button(0); assert run("dock.position") == "bottom"

# A long caption also stays clear of that corner.
run('dock.setOption("folders", [{ path: "~/Downloads", name: "W".repeat(120) }])')
until(lambda: shows("FolderIcon"))
pointer.jump(*spot("FolderIcon")); until(lambda: shows("NameTip"))
x, _, width, _ = rect("NameTip")
assert x >= 32 and x + width <= 960

# A stack that is open under the grab folds again on the new edge.
away()
for i in range(4): window(f"other-{i}", 2)
goto(1)
until(lambda: shows("Section", ws=2, collapsed=True))
pointer.jump(*spot("Section", ws=2))
until(lambda: shows("Section", ws=2, collapsed=False))
pointer.jump(*spot("AppsButton"))
move("top", (480, 1))
assert shows("Section", ws=2, collapsed=True)
