# A slow rescan on the way back shouldn't turn Enter into Open in Files,
# or leave a pending keyboard selection behind in an empty parent.
OPTIONS = dict(settings=dict(motion="reduced",
    folders=[dict(path="~/Downloads", view="list", sort="name")]))
records("xdg-open")
put("bin/timeout", '#!/bin/bash\nif [[ "$*" == *list-folder.py* ]]; then sleep .4; fi\nexec /usr/bin/timeout "$@"\n', 0o755)
put("Downloads/sub/nested.txt", "inside")
away(); start()


def popup(expr):
    return run("""(() => {
        const overlay = windows().find(o => named(o) === "Overlay")
        const p = overlay.contentItem.children.find(i => i.item && named(i.item) === "FolderPopup").item
        return """ + expr + "})()")


click(spot("FolderIcon")); text("sub")
key("Home", "Return"); until(lambda: popup("p.nested && p.loading"))
key("Home", "Return"); text("nested.txt")
key("BackSpace"); until(lambda: popup("!p.nested && p.loading"))
key("Return")
until(lambda: popup("!p.loading && p.selectedEntry?.name === 'sub'"))
assert not asked()
key("Return"); text("nested.txt")
os.rename(HOME + "/Downloads/sub", HOME + "/moved")
key("BackSpace"); until(lambda: popup("!p.loading && !p.nested && !p.rows.length"))
os.rename(HOME + "/moved", HOME + "/Downloads/sub")
text("sub")
assert popup("p.selectedEntry === null")
key("Return"); stays(lambda: shows("", text="sub"), True, .2)
assert not asked()

# A long path keeps the current folder and count in sight. The nearest
# parent and the root still lead to their original levels.
os.remove(HOME + "/bin/timeout")
names = [f"{n}-very-long-directory" for n in ("first", "second", "third", "fourth", "fifth")]
put("Downloads/sub/" + "/".join(names) + "/leaf.txt", "inside")
for name in names + ["leaf.txt"]:
    key("Home", "Return"); text(name)
left, top, width, height = rect("FolderPopup")
for name in ("Downloads", names[-2], names[-1], "1"):
    x, y, w, h = rect("", text=name)
    assert left <= x and x + w <= left + width and top <= y and y + h <= top + height
click(text(names[-2]))
until(lambda: popup("p.here.endsWith('/fourth-very-long-directory') && !p.loading"))
assert popup("p.selectedEntry?.name") == names[-1]
assert popup("""(() => {
    function back(i) {
        if (i.Accessible.name === "Back to third-very-long-directory") {
            i.Accessible.pressAction()
            return true
        }
        return i.children.some(back)
    }
    return back(p)
})()""")
until(lambda: popup("p.selectedEntry?.name"), names[-2])
click(text("Downloads")); until(lambda: popup("!p.nested && !p.loading"))
assert popup("p.selectedEntry?.name") == "sub"
assert not asked()
