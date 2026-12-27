# Hyprland's own blur, which the dock turns on if it has to and puts back after.
OPTIONS = dict(settings=dict(autohide="off"))
def blur():
    values = [ask("getoption decoration:blur:" + k) for k in ("enabled", "size", "passes")]
    return [v["bool"] if "bool" in v else v["int"] for v in values]
def everything():
    """All that Omarchy's glass changes."""
    keys = "enabled size passes new_optimizations xray contrast brightness noise vibrancy vibrancy_darkness popups".split()
    return [{k: v for k, v in ask("getoption decoration:blur:" + key).items() if k in ("bool", "int", "float")} for key in keys]
def own(lua): dispatch("(function() " + lua + " return hl.dsp.no_op() end)()")
own("""o = { software_rendering_defaults = function() return false end } package.path = "/usr/share/omarchy/?.lua;" .. package.path""")
mine, glass = [False, 9, 1], [True, 4, 2]
def set(enabled): config("{ decoration = { blur = { enabled = %s, size = 9, passes = 1 } } }" % enabled)

set("false"); until(blur, mine); window("foot", 1); before = everything()
start(); until(blur, glass); assert all(everything()) and everything() != before
# The surface stays available between popups. Only its content needs blur.
def overlay_blur():
    return run("""(() => {
        const w = windows().find(w => named(w) === "Overlay")
        if (!w) return null
        const region = w.BackgroundEffect.blurRegion
        return !!region && region.width === w.width && region.height === w.height
    })()""")
open_menu(app("foot")); until(overlay_blur)
key("Escape"); until(menu, False); until(overlay_blur, False)
away(); open_menu(app("foot")); until(overlay_blur)
key("Escape"); until(overlay_blur, False); away()
# Its own look changes: still the same. Without blur: as it was.
run("dock.setOption('opacity', 80)"); sleep(.4); assert blur() == glass
run("dock.setOption('blur', false)"); until(blur, mine); assert everything() == before
open_menu(app("foot")); assert overlay_blur() is False
key("Escape"); until(menu, False); away()
run("dock.setOption('blur', true)"); until(blur, glass)
# Changed by the user in between: that stays.
config("{ decoration = { blur = { size = 7 } } }"); run("dock.setOption('blur', false)"); sleep(.4); assert blur() == [True, 7, 2]
set("false"); until(blur, mine); run("dock.setOption('blur', true)"); until(blur, glass)
run("dock.setOption('background', 'none')"); until(blur, mine)
run("dock.setOption('background', 'theme')"); until(blur, glass)
# The dock goes, as when its plugin is turned off.
run("dock.destroy()"); until(blur, mine); assert hypr("dispatch assert(dockside_blur == nil) and hl.dsp.no_op()").startswith("ok")
stop()

# An old dock that leaves once a new one is there takes nothing with it.
start(); until(blur, glass); own("dockside_blur.leave(1)"); sleep(.2); assert blur() == glass
own("dockside_blur.leave(dockside_blur.owner)"); until(blur, mine); stop()

# Blur that is on already stays as it is, before and after.
set("true"); start(); sleep(.4); assert blur() == [True, 9, 1]
run("dock.setOption('blur', false)"); sleep(.4); assert blur() == [True, 9, 1]
stop()

# A shell that ends without a word: the next one still knows what to put back.
set("false"); save(autohide="off", onboardingSeen=True); start(); until(blur, glass)
shell.kill(); shell.wait(5); start(); sleep(.4); assert blur() == glass
run("dock.setOption('blur', false)"); until(blur, mine)
