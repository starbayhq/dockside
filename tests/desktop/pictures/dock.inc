colors = dict(re.findall(r'^(\w+) = "#(\w{6})"', open(f"{KIT}/themes/{OPTIONS['theme']}.toml").read(), re.M))
# Windows that nobody sees.
config('{ decoration = { rounding = 12, active_opacity = 0, inactive_opacity = 0, shadow = { enabled = false }, blur = { enabled = false } }, general = { border_size = 0 }, misc = { background_color = "rgb(%s)" } }' % colors["background"])
for ws, apps in enumerate([["firefox", "folio"], ["obsidian", "signal-desktop"], ["nvim", "foot", "t3code"], ["omarchy-discord", "slack"], ["omarchy-spotify"]], 1):
    for name in apps: window(name, ws)
goto(3); start(); sleep(1.5); picture("dock")
