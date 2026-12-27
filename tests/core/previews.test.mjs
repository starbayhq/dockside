import { test } from "node:test"
import assert from "node:assert/strict"
import { core } from "../load.mjs"

const Previews = core("Previews")
const display = name => ({ name, width: 1920, height: 1080, lastIpcObject: { solitaryBlockedBy: [], dpmsStatus: true } })

test("monitorArea is logical and follows rotation", () => {
  assert.deepEqual(Previews.monitorArea({ x: 0, y: 0, width: 7680, height: 2160, scale: 1.5, transform: 0 }),
    { x: 0, y: 0, width: 5120, height: 1440 })
  assert.deepEqual(Previews.monitorArea({ x: 10, y: 0, width: 1920, height: 1080, scale: 1, transform: 1 }),
    { x: 10, y: 0, width: 1080, height: 1920 })
})

test("previewLayout scales windows into the box, latest focus on top", () => {
  const area = { x: 100, y: 0, width: 1000, height: 500 }
  const out = Previews.previewLayout([
    { address: "a", at: [100, 0], size: [500, 500], focusHistory: 1 },
    { address: "b", at: [600, 250], size: [500, 250], focusHistory: 0 },
    { address: "c", at: null, size: [1, 1] }
  ], area, 200, 100)
  assert.deepEqual(out, [
    { address: "a", x: 0, y: 0, width: 100, height: 100, z: -1 },
    { address: "b", x: 100, y: 50, width: 100, height: 50, z: -0 }
  ])
  const inset = Previews.previewLayout([{ address: "a", at: [100, 0], size: [500, 500], focusHistory: 0 }], area, 200, 100, 3)
  assert.deepEqual(inset[0], { address: "a", x: 3, y: 3, width: 94, height: 94, z: -0 })
})

test("only four recent visible tiles stream, without dropping or reordering the others", () => {
  const monitor = display("DP-1")
  const windows = Array.from({ length: 10 }, (_, i) => ({
    address: "w" + i, monitor, toplevel: {}, at: [100 * i, 0], size: [100, 500], focusHistory: 9 - i
  }))
  const area = { x: 0, y: 0, width: 900, height: 500 }
  const layout = Previews.previewLayout(windows, area, 450, 250, 3)
  const original = structuredClone(layout)
  const byAddress = Object.fromEntries(windows.map(w => [w.address, w]))
  const live = () => Object.keys(Previews.previewCaptures(layout, byAddress, monitor, 450, 250))
  // w9 is entirely outside the viewport.
  assert.deepEqual(live(), ["w8", "w7", "w6", "w5"])
  byAddress.w8.monitor = display("DP-2")
  byAddress.w7.toplevel = null
  assert.deepEqual(live(), ["w6", "w5", "w4", "w3"])
  assert.deepEqual(Previews.previewCaptures(layout, byAddress, null, 450, 250), {})
  assert.equal(layout.length, windows.length)
  assert.deepEqual(layout, original)
})

test("an antialiased edge can still paint without taking a live preview slot", () => {
  const monitor = display("DP-1")
  const byAddress = { a: { monitor, toplevel: {} } }
  const tile = { address: "a", width: 10, height: 10 }
  const live = t => Object.keys(Previews.previewCaptures([t], byAddress, monitor, 100, 60))
  for (const [x, y, dx, dy] of [[-10, 20, 1, 0], [100, 20, -1, 0], [30, -10, 0, 1], [30, 60, 0, -1]]) {
    const edge = { ...tile, x, y }
    assert.equal(Previews.tileInView(edge, 100, 60, 1), true)
    assert.deepEqual(live(edge), [])
    const outside = { ...tile, x: x - dx, y: y - dy }
    assert.equal(Previews.tileInView(outside, 100, 60, 1), false)
    const inside = { ...tile, x: x + dx, y: y + dy }
    assert.deepEqual(live(inside), ["a"])
  }
})

test("a preview badge can cross the clip independently of its tile", () => {
  const badge = t => Previews.badgeInView(t, 100, 60, 16, 4)
  // The resting badge just misses the edge, but its pulse reaches it.
  const tiny = { x: 120, y: 0, width: 1, height: 1 }
  assert.equal(Previews.tileInView(tiny, 100, 60, 1), false)
  assert.equal(badge(tiny), true)
  assert.equal(badge({ ...tiny, x: 122 }), false)
  assert.equal(badge({ ...tiny, x: 40, y: -21 }), true)
  assert.equal(badge({ ...tiny, x: 40, y: -23 }), false)
  const wide = { x: 0, y: 5, width: 150, height: 20 }
  assert.equal(Previews.tileInView(wide, 100, 60, 1), true)
  assert.equal(badge(wide), false)
  assert.equal(badge({ ...wide, width: 100 }), true)
})

test("the workspace and each captured frame keep their aspect ratio under either constraint", () => {
  assert.deepEqual(Previews.fitSize(5120, 1440, 320, 200), { width: 320, height: 90 })
  assert.deepEqual(Previews.fitSize(900, 1600, 320, 160), { width: 90, height: 160 })
  assert.deepEqual(Previews.fitSize(800, 800, 106, 52), { width: 52, height: 52 })
  assert.deepEqual(Previews.fitSize(0, 0, 106, 52), { width: 0, height: 0 })
  assert.deepEqual(Previews.previewLayout([], { width: 0, height: 0 }, 100, 100), [])
})

test("unknown history stays behind every known window even beyond the first hundred", () => {
  const monitor = display("DP-1")
  const windows = [-1, 96, 97, 98, 105, undefined, null].map((focusHistory, i) => ({
    address: "w" + i, monitor, toplevel: {}, at: [0, 0], size: [400, 300], focusHistory
  }))
  const layout = Previews.previewLayout(windows, { x: 0, y: 0, width: 400, height: 300 }, 200, 150)
  const byAddress = Object.fromEntries(windows.map(w => [w.address, w]))
  for (const i of [0, 5, 6]) assert.ok(layout[i].z < layout[4].z)
  assert.deepEqual(Object.keys(Previews.previewCaptures(layout, byAddress, monitor, 200, 150)), ["w1", "w2", "w3", "w4"])
})

test("a popup needs its display, a capture needs all of them awake and unlocked", () => {
  const dock = display("DP-1"), screens = [display("DP-1"), display("DP-2")]
  assert.ok(Previews.outputPresent(dock, screens, [dock]))
  assert.equal(Previews.outputPresent(dock, screens, [display("DP-1")]), false)
  assert.equal(Previews.outputPresent(dock, [screens[1]], [dock]), false)
  assert.equal(Previews.outputPresent(null, screens, [dock]), false)
  for (const bad of [display("FALLBACK"), display(""), { ...dock, width: 0 }]) assert.equal(Previews.outputPresent(bad, [bad], [bad]), false)

  const report = (name, id, extra) => ({ name, id, dpmsStatus: true, disabled: false, solitaryBlockedBy: ["WINDOWED"], ...extra })
  const awake = (...list) => Previews.awakeOutputs(JSON.stringify(list))
  assert.deepEqual(awake(report("DP-1", 0), report("DP-2", 3)), { "DP-1": 0, "DP-2": 3 })
  assert.deepEqual(awake(report("DP-1", 0), report("DP-2", 1, { dpmsStatus: false })), { "DP-1": 0 })
  assert.deepEqual(awake(report("DP-1", 0, { disabled: true })), {})
  // One locked or silent display rules out all of them.
  for (const reasons of [["LOCK"], ["WORKSPACE"], null, [3], "LOCK"])
    assert.deepEqual(awake(report("DP-1", 0), report("DP-2", 1, { solitaryBlockedBy: reasons })), {})
  for (const text of ["", "[", "{}", "null"]) assert.deepEqual(Previews.awakeOutputs(text), {})
})

test("an unknown lock is not reported as a lock", () => {
  for (const ipc of [undefined, null, {}, { solitaryBlockedBy: "LOCK" }, { solitaryBlockedBy: ["WINDOWED"] }])
    assert.equal(Previews.monitorLocked({ lastIpcObject: ipc }), false)
  assert.equal(Previews.monitorLocked({ lastIpcObject: { solitaryBlockedBy: ["WINDOWED", "LOCK"] } }), true)
})
