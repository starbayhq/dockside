# A window list taller than the screen, with titles and dividers along the way.
OPTIONS = dict(size=(640, 400))
for i in range(13): window("foot", 1, f"Shell {i}")
away(); start(); open_menu(app("foot"))


def selection():
    return run("""(() => {
        const menu = windows().find(o => named(o) === "Overlay").contentItem.children
            .find(i => i.item && named(i.item) === "ContextMenu").item
        const view = menu.children.find(i => i.contentY !== undefined)
        const row = view.contentItem.children[0].children.find(i => i.selected)
        if (!row?.Accessible.focused) return ""
        const y = row.y - view.contentY
        if (menu.children.some(i => named(i) === "Fade" && i.visible
            && i.height > (i.atTop ? y : view.height - y - row.height))) return ""
        return y >= 0 && y + row.height <= view.height ? row.Accessible.name : ""
    })()""")


first, last = "Shell 0", "Close all (13)"
until(selection, first)
key("Page_Down"); until(lambda: selection() in [f"Shell {i}" for i in range(2, 13)])
key("Page_Up"); until(selection, first)
key("End"); until(selection, last)
key("Page_Down"); stays(selection, last, .2)
# The last row closes every window. After a manual scroll, Enter
# must wait for a fresh selection rather than invoke it off screen.
point(spot("ContextMenu")); key("End"); until(selection, last)
pointer.wheel(-25); until(selection, "")
key("Return"); stays(menu, True, .2)
assert len(clients()) == 13
# Up resumes at the bottom of this page, well before Close all.
key("Up"); until(lambda: selection() in [f"Shell {i}" for i in range(2, 12)])
pointer.wheel(3); until(selection, ""); sleep(.35)
key("Down"); until(lambda: selection() in [f"Shell {i}" for i in range(1, 12)])
key("Home"); until(selection, first)
key("Page_Up"); stays(selection, first, .2)
# The nested list has a Back row and a separator before the windows.
key("End", "Up", "Right"); until(selection, "Minimize")
key("End"); until(selection, "Minimize all (13)")
key("Home"); until(selection, "Minimize")
key("Return"); until(lambda: shows("", selected=True, glyph="minimize"))
key("Home"); until(selection, first)
# With room for just one line, a scroll can leave two partial rows.
# Up should reveal one of those windows, never the last command.
run("""(() => {
    const m = windows().find(o => named(o) === "Overlay").contentItem.children
        .find(i => i.item && named(i.item) === "ContextMenu").item
    m.maxHeight = m.rowHeight + 2 * (m.margin + m.borderTop)
    return true
})()""")
point(spot("ContextMenu")); pointer.wheel(3)
until(selection, ""); sleep(.35)
key("Up"); until(lambda: selection() in [f"Shell {i}" for i in range(4, 10)])
key("Escape"); until(menu, False)
