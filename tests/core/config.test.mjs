import { test } from "node:test"
import assert from "node:assert/strict"
import { core } from "../load.mjs"

const Config = core("Config")

test("anything unexpected in the settings falls back to its default", () => {
  const d = Config.normalizeConfig({})
  for (const raw of [null, undefined, "x", [], { opacity: "36", blur: null, folders: {} }])
    assert.deepEqual(Config.normalizeConfig(raw), d)
  assert.deepEqual([d.background, d.opacity, d.blur, d.shadow, d.border], ["theme", 36, true, true, false])
  assert.deepEqual([d.corners, d.radius, d.density, d.iconSize, d.iconSet], ["theme", 12, "compact", 36, ""])
  assert.deepEqual([d.hover, d.attention, d.motion], ["scale", "bounce", "theme"])
  assert.deepEqual([d.position, d.autohide, d.menuButton], ["bottom", "smart", "grid"])
  assert.deepEqual([d.collapse, d.collapseSingle, d.defaultSpaces, d.layoutIcons], [true, false, false, false])
  assert.deepEqual([d.previews, d.minimizedPreviews, d.agentStatus, d.agentIcons], [true, true, true, true])
  assert.deepEqual(d.pins, [])
  assert.deepEqual(d.folders.map(f => f.path), ["~/Downloads"])
  const c = Config.normalizeConfig({ background: "pink", opacity: 140, radius: -3, iconSize: 40.4, hover: "glow",
    attention: "nope", autohide: "sometimes", iconSet: "../etc", motion: "fast", corners: "bogus", density: 3 })
  assert.deepEqual([c.background, c.opacity, c.radius, c.iconSize, c.hover], ["theme", 100, 0, 40, "glow"])
  assert.deepEqual([c.attention, c.autohide, c.iconSet, c.motion, c.corners, c.density], ["bounce", "smart", "", "theme", "theme", "compact"])
})

test("switches are only what they say", () => {
  for (const key of ["blur", "shadow", "collapse", "previews", "minimizedPreviews", "agentStatus", "agentIcons"])
    assert.equal(Config.normalizeConfig({ [key]: false })[key], false)
  for (const key of ["collapseSingle", "defaultSpaces", "layoutIcons", "border", "onboardingSeen", "onboardingAutoHid"]) {
    assert.equal(Config.normalizeConfig({ [key]: true })[key], true)
    assert.equal(Config.normalizeConfig({ [key]: "true" })[key], false)
  }
  assert.equal(Config.normalizeConfig({ background: "none", border: true }).border, false)
  assert.equal(Config.hasBackground(Config.normalizeConfig({ background: "none" })), false)
  assert.equal(Config.hasBackground(Config.normalizeConfig({ opacity: 0 })), false)
  assert.equal(Config.hasBackground(Config.normalizeConfig({})), true)
})

test("folders keep their order and options, and unsafe paths stay off the dock", () => {
  const custom = Config.normalizeConfig({
    folders: [{ path: "~/omazen/", sort: "name", view: "bad" }, { name: "no path" }, { path: "~/Videos", icon: "../x" }] })
  assert.deepEqual(custom.folders, [
    { path: "~/omazen/", name: "omazen", icon: "folder", sort: "name", view: "auto", display: "folder" },
    { path: "~/Videos", name: "Videos", icon: "folder-videos", sort: "added", view: "auto", display: "folder" }
  ])
  const paths = ["/", "~/Downloads", "~", "/A + B", "..", "-rf", "ftp://files", "~alex", "/foo\0", "/x\ny"]
  assert.deepEqual(Config.normalizeConfig({ folders: paths.map(path => ({ path })) }).folders.map(f => f.path), paths.slice(0, 4))
})

test("kept apps are desktop ids, each once, and never a long row", () => {
  assert.deepEqual(Config.pins(["zen", "zen", 3, "", null, "../x", "a\nb", "org.gnome.Files", "__proto__"]),
    ["zen", "org.gnome.Files", "__proto__"])
  // Pins used to be an object, one list for each workspace.
  assert.deepEqual(Config.pins({ shelf: ["zen"], 3: ["mail"] }), [])
  // All stay in the list; the dock shows the first of those that are installed.
  assert.equal(Config.pins(Array.from({ length: 60 }, (_, i) => "app" + i)).length, 60)
})

test("an app moves to the place it is dropped on, and out", () => {
  const list = ["a", "b", "c", "d"]
  const moves = [["a", 2, "bcad"], ["d", 0, "dabc"], ["b", 1, "abcd"], ["c", 9, "abdc"], ["b", -1, "acd"], ["x", -1, "abcd"]]
  for (const [id, to, expected] of moves) assert.equal(Config.movePin(list, id, to).join(""), expected)
  assert.equal(list.join(""), "abcd")
})

test("a grid drop uses a visible neighbor while preserving missing and running pins", () => {
  const list = ["missing", "a", "running", "b", "c"]
  assert.deepEqual(Config.pinBefore(list, "a", "c"), ["missing", "running", "b", "a", "c"])
  assert.deepEqual(Config.pinBefore(list, "c", "a"), ["missing", "c", "a", "running", "b"])
  assert.deepEqual(Config.pinBefore(list, "b", "b"), list)
  assert.deepEqual(Config.pinBefore(list, "new", "a"), ["missing", "new", "a", "running", "b", "c"])
  assert.deepEqual(Config.pinBefore(list, "a"), ["missing", "running", "b", "c", "a"])
})

test("dropping beside an existing pin leaves hidden neighbors in place", () => {
  const list = ["a", "running", "b", "missing", "c", "minimized"]
  assert.equal(Config.pinBefore(list, "a", "b", "a"), list)
  assert.equal(Config.pinBefore(list, "b", "b", "a"), list)
  assert.equal(Config.pinBefore(list, "b", "c", "b"), list)
  assert.equal(Config.pinBefore(list, "c", undefined, "c"), list)
})

test("the last grid slot stays ahead of pins outside the installed limit", () => {
  const shown = Array.from({ length: Config.PINS_MAX }, (_, i) => "app" + i)
  const list = ["missing", ...shown, "returned"]
  const moved = Config.pinBefore(list, shown[0], undefined, shown.at(-1))
  assert.deepEqual(moved, ["missing", ...shown.slice(1), shown[0], "returned"])
})

test("animations follow Omarchy, or the dock's own setting", () => {
  const cases = [["theme", false, 180], ["theme", true, 0], ["reduced", false, 90], ["reduced", true, 90], ["off", false, 0]]
  for (const [mode, off, ms] of cases) assert.equal(Config.motionDuration(mode, 180, off), ms)
})

test("corners follow the desktop, a radius of their own, or are square", () => {
  const config = corners => Config.normalizeConfig({ corners, radius: 20 })
  assert.deepEqual([0, 10, -1].map(r => Config.dockRadius(config("theme"), r)), [0, 10, 0])
  assert.equal(Config.dockRadius(config("rounded"), 0), 20)
  assert.equal(Config.dockRadius(config("square"), 10), 0)
  assert.deepEqual([[12, 4], [4, 4], [0, 4]].map(([r, pad]) => Config.innerRadius(r, pad)), [8, 0, 0])
})

test("dock position follows the preference whenever the bar leaves it free", () => {
  for (const bad of [undefined, null, 2, "Left", "side", ["left"]])
    assert.equal(Config.normalizeConfig({ position: bad }).position, "bottom")
  const opposite = { top: "bottom", bottom: "top", left: "right", right: "left" }
  const edges = Object.keys(opposite)
  assert.deepEqual(Config.availablePositions(""), edges)
  for (const edge of edges) {
    assert.equal(Config.normalizeConfig({ position: edge }).position, edge)
    assert.deepEqual(Config.availablePositions(edge), edges.filter(e => e !== edge))
    for (const bar of ["", ...edges])
      assert.equal(Config.dockPosition(edge, bar), edge === bar ? opposite[edge] : edge)
  }
})

test("the apps button picks the closest available edge, even across the bar", () => {
  const at = (x, y, bar) => Config.nearestEdge(x, y, 1200, 700, Config.availablePositions(bar))
  assert.equal(at(340, 8), "top")
  assert.equal(at(340, 8, "top"), "left")
  assert.equal(at(1100, 692, "bottom"), "right")
  assert.equal(at(1180, 660, "right"), "bottom")
})
