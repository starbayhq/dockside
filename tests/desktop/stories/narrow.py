# A narrow screen in Polish, whose words are longer: nothing is cut off.
OPTIONS = dict(size=(540, 960), settings=dict(onboardingSeen=False), language="pl")
put("bin/omarchy", """#!/bin/bash
case "$*" in "dock visibility") echo always ;; "dock background") echo auto ;; "plugin list --json") echo '[{"id":"omarchy.dock","enabled":true}]' ;; *) exit 1 ;; esac
""", 0o755)
put("bin/omarchy-shell", '#!/bin/bash\n[[ "$*" == "omarchy.dock refresh" ]]\n', 0o755)
apps_and_folder()

def inside(kind):
    x, y, w, h = rect(kind)
    assert x >= 0 and y >= 0 and x + w <= 540 and y + h <= 960, (kind, x, y, w, h)
def whole(where):
    cut = [t for t in run('spots("Label", { truncated: true })')]
    assert not cut, (where, cut)

assert run('dock.t("settings.close")') == "Zamknij"
inside("Welcome"); picture("welcome"); whole("welcome")
click(text(run('dock.t("onboarding.details")'))); sleep(.4); picture("welcome-more"); inside("Welcome"); whole("more")
for page in ("appearance", "icons", "behavior", "workspaces", "folders", "about"):
    ipc("settingsPage", page); sleep(.5); picture(page); whole(page)
