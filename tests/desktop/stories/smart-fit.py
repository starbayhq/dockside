# A window that reaches under a thick dock can clear the thinner row
# once enough icons arrive. No pointer reveal should be necessary.
OPTIONS = dict(size=(740, 320), settings=dict(position="left", autohide="smart",
    iconSize=64, collapse=False, folders=[], motion="reduced"))
config('{ input = { follow_mouse = 0 }, cursor = { no_warps = true } }')
away(); start()


def floating(name, x):
    client = window(name, 1)
    dispatch('hl.dsp.window.float({ action = "on" })')
    dispatch('hl.dsp.window.resize({ x = 160, y = 140, exact = true })')
    dispatch(f'hl.dsp.window.move({{ x = {x}, y = 90 }})')
    return client


floating("foot", 70)
until(lambda: run("dock.places[0]?.at"), [70, 90])
until(lambda: not run("dock.dockShown"))
others = [floating(f"app-{i}", 320 + i * 10) for i in range(6)]
until(lambda: run("dock.windows.length"), 7)
until(lambda: run("dock.dockShown"))
assert run("dock.dockWindows[0].dockExtent < 70")
for client in others: client.terminate()
until(lambda: run("dock.windows.length"), 1)
until(lambda: not run("dock.dockShown"))
