# A short display can clip the sidebar as well as the current settings page.
OPTIONS = dict(size=(560, 300), settings=dict(folders=[
    dict(path="~/A/Projects", name="Projects"), dict(path="~/B/Projects", name="Projects")]))
put("A/Projects/a"); put("B/Projects/b")
away(); start()


def panel(expr):
    return run("""(() => {
        const w = windows().find(w => named(w) === "SettingsPanel")
        if (!w) return null
        const items = []
        function walk(i) { items.push(i); for (const c of i.children) walk(c) }
        walk(w.contentItem)
        const view = items.find(i => i.followedTo !== undefined)
        const focus = items.filter(i => i.activeFocus).pop()
        const all = title => items.filter(i => i.title === title && i.visible)
        return """ + expr + "})()")


def scroll(): return panel("view.contentY")
def focus_name(): return panel("focus?.Accessible.name")

def selected_tab_visible():
    return panel("""(() => {
        const tab = items.find(i => i.Accessible.role === Accessible.PageTab && i.Accessible.selected)
        const tabs = items.find(i => i.Accessible.role === Accessible.PageTabList)
        if (!tab || !tabs) return false
        const top = tab.mapToItem(tabs, 0, 0).y
        return top >= 0 && top + tab.height <= tabs.height
    })()""")


ipc("settingsPage", "about")
until(focus_name, "Dockside settings — About")
until(selected_tab_visible)
assert panel("view.contentHeight > view.height")
key("Page_Down"); until(lambda: panel("view.atYEnd"))
key("Page_Up"); until(scroll, 0)
key("Down"); until(focus_name, "Dockside settings — Appearance")
until(selected_tab_visible)
assert panel('all("Theme").map(i => [i.Accessible.description, i.Accessible.checkable, i.Accessible.checked])') == [
    ["Background", True, True], ["Corners", True, True]]
key("Tab", "Page_Down"); until(scroll)
until(focus_name, "Dockside settings — Appearance")
key("Down"); until(focus_name, "Dockside settings — Icons")
key("Tab", "End"); until(focus_name, "Icon size 64 px")
key("Home"); until(focus_name, "Icon size 24 px")

# An assistive client can keep references to controls on the previous page.
panel('items.find(i => i.title === "Black").Accessible.pressAction()')
assert run('dock.config.background') == "theme"
ipc("settingsPage", "folders"); until(focus_name, "Dockside settings — Folders")
assert panel('all("Remove").map(i => [i.Accessible.name, i.Accessible.description])') == [
    ["Remove Projects", "~/A/Projects"], ["Remove Projects", "~/B/Projects"]]
key("Tab", "Tab", "Tab"); until(focus_name, "Folders")
type_in("ab"); key("Home"); type_in("x"); key("End"); type_in("y")
assert panel("focus.text") == "xaby"
key("Escape"); until(lambda: not run("dock.settingsOpen"))
