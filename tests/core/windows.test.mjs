import { test } from "node:test"
import assert from "node:assert/strict"
import { core } from "../load.mjs"

const Windows = core("Windows")
const Previews = core("Previews")

const win = (key, ws, extra = {}) => ({ key, ws, address: key + ws, focused: false, ...extra })
const display = name => ({ name, width: 1920, height: 1080, lastIpcObject: { solitaryBlockedBy: [], dpmsStatus: true } })
const empty = { requests: {}, urgent: {}, nextAt: 0 }
const a = { address: "0xa" }, b = { address: "0xb" }

test("attention follows the active handle when two windows still report focus", () => {
  const both = [a, b].map(w => ({ ...w, focused: true }))
  const pending = Windows.updateAttention(empty, both, 0, "urgent", "a", both[1])
  assert.deepEqual(Windows.updateAttention(pending, both, 150, undefined, undefined, both[1]).urgent, { "0xa": "pulse" })
})

test("nextWindow cycles from the focused window", () => {
  const list = [win("a", 1), win("a", 1, { focused: true, address: "f" }), win("a", 1, { address: "z" })]
  assert.equal(Windows.nextWindow(list).address, "z")
  assert.equal(Windows.nextWindow([list[0]]).address, "a1")
  assert.equal(Windows.nextWindow([]), null)
})

test("the focus bar follows window order and shares the last dot of many", () => {
  const marks = (count, focus) => Windows.windowMarks(Array.from({ length: count }, (_, i) => win("a", 1, { focused: i === focus })))
  const cases = [[0, -1, 0, -1], [2, -1, 2, -1], [3, 0, 3, 0], [3, 1, 3, 1], [3, 2, 3, 2], [5, 4, 3, 2]]
  for (const [windows, focus, count, bar] of cases) assert.deepEqual(marks(windows, focus), { count, bar })
  const hidden = { get focused() { assert.fail("a hidden icon watched focus") } }
  assert.deepEqual(Windows.windowMarks([hidden], true), { count: 1, bar: -1 })
  assert.equal(Windows.windowMarks([hidden], true), marks(1, -1))
  assert.equal(marks(3, 2), marks(5, 4))
})

test("minimized windows go back where they came from", () => {
  assert.equal(Windows.minimizedOrigin(["other", "omarchy-minimized-from-4"]), 4)
  assert.equal(Windows.minimizedOrigin(["omarchy-minimized-from-12*"]), 12)
  assert.equal(Windows.minimizedOrigin(["omarchy-minimized-from-0", "omarchy-minimized-from-99999999999"]), 0)
  assert.equal(Windows.minimizedOrigin(null), 0)
  assert.deepEqual(Windows.minimizedOriginTags(["other", "omarchy-minimized-from-2", "omarchy-minimized-from-2",
    "omarchy-minimized-from-3*", "omarchy-minimized-from-5"]), ["omarchy-minimized-from-2", "omarchy-minimized-from-5"])
  assert.deepEqual([24, 36, 64].map(n => Windows.minimizedCardSize(n).height), [15, 23, 40])
})

test("a name tip is short, plain and says each thing once", () => {
  assert.equal(Windows.minimizedTooltip("Zen", "Release notes"), "Zen — Release notes")
  assert.equal(Windows.minimizedTooltip("Foot", "foot"), "Foot")
  assert.equal(Windows.minimizedTooltip("", "<b>Untrusted</b>\u202e\nTitle"), "<b>Untrusted</b> Title")
  assert.ok(Windows.minimizedTooltip("A".repeat(80), "B".repeat(200)).length <= 48 + 3 + 96)
})

test("a menu acts on the same window, not on one that took its address", () => {
  const handle = { title: "A" }, live = { address: "0x1", toplevel: handle, key: "foot", ws: 1 }
  assert.equal(Windows.liveMinimized({ address: "0x1", toplevel: handle }, [live]), live)
  assert.equal(Windows.liveMinimized({ address: "0x1", toplevel: { title: "A" } }, [live]), null)
  const rows = Windows.windowChoices([live])
  assert.deepEqual(rows, [{ toplevel: handle, title: "A", focused: undefined }])
  assert.deepEqual(Windows.liveWindows(rows, [live], "foot", 1), [live])
  for (const other of [{ ...live, toplevel: { title: "A" } }, { ...live, key: "zen" }, { ...live, ws: 2 }])
    assert.deepEqual(Windows.liveWindows(rows, [other], "foot", 1), [])
})

test("focus and close cancel urgency during the 150 ms grace period, even before the model updates", () => {
  const pending = Windows.updateAttention(empty, [a], 0, "urgent", " 0xA ")
  assert.equal(pending.nextAt, 150)
  assert.deepEqual(Windows.updateAttention(pending, [a], 149).urgent, {})
  for (const event of ["activewindowv2", "closewindow"]) {
    const cleared = Windows.updateAttention(pending, [a], 149, event, "a")
    assert.deepEqual(Windows.updateAttention(cleared, [a], 150), empty)
  }
  for (const windows of [[], [{ ...a, focused: true }]]) {
    assert.deepEqual(Windows.updateAttention(pending, windows, 150), empty)
  }
  assert.deepEqual(Windows.updateAttention(empty, [{ ...a, focused: true }], 0, "urgent", "a"), empty)
  assert.deepEqual(Windows.updateAttention(empty, [a], 0, "urgent", "???"), empty)
})

test("urgency survives a switch to an empty workspace until Wayland clears the old focus", () => {
  const lagging = [{ ...a, focused: true }]
  const switched = Windows.updateAttention(empty, lagging, 0, "activewindowv2", "")
  const pending = Windows.updateAttention(switched, lagging, 1, "urgent", "a")
  assert.equal(pending.nextAt, 151)
  const settled = Windows.updateAttention(pending, [a], 3)
  assert.equal(settled.focus, undefined)
  assert.deepEqual(Windows.updateAttention(settled, [a], 151).urgent, { "0xa": "pulse" })
  assert.deepEqual(Windows.updateAttention(pending, lagging, 151).requests, {})
  assert.deepEqual(Windows.updateAttention(pending, lagging, 2, "activewindowv2", "a"), empty)
  for (const invalid of ["0x", "oops", undefined]) {
    assert.equal(Windows.updateAttention(empty, lagging, 0, "activewindowv2", invalid), empty)
  }
})

test("focus bookkeeping leaves the icon badges alone until there is an urgent window", () => {
  const switched = Windows.updateAttention(empty, [{ ...a, focused: true }, b], 0, "activewindowv2", "b")
  assert.equal(switched.focus, b.address)
  assert.equal(switched.urgent, empty.urgent)
  const caughtUp = Windows.updateAttention(switched, [a, { ...b, focused: true }], 1)
  assert.equal(caughtUp.focus, undefined)
  assert.equal(caughtUp.urgent, empty.urgent)
  const pending = Windows.updateAttention(caughtUp, [a, b], 2, "urgent", "a")
  assert.equal(pending.urgent, empty.urgent)
  assert.equal(Windows.updateAttention(pending, [a, b], 152).urgent[a.address], "pulse")
})

test("an unrelated focus change or pending request leaves existing badges alone", () => {
  const c = { address: "0xc" }
  const windows = [a, b, c]
  const pending = Windows.updateAttention(empty, windows, 0, "urgent", "a")
  const pulsing = Windows.updateAttention(pending, windows, 150)
  const focused = Windows.updateAttention(pulsing, windows, 200, undefined, undefined, b)
  assert.equal(focused.urgent, pulsing.urgent)
  const second = Windows.updateAttention(focused, windows, 300, "urgent", "c", b)
  assert.equal(second.urgent, pulsing.urgent)
  assert.equal(second.nextAt, 450)
  const both = Windows.updateAttention(second, windows, 450)
  assert.deepEqual(both.urgent, { "0xa": "pulse", "0xc": "pulse" })
  const seen = Windows.updateAttention(both, windows, 500, "activewindowv2", "c", c)
  assert.deepEqual(seen.urgent, { "0xa": "pulse" })
  const steady = Windows.updateAttention(seen, windows, 4950)
  assert.deepEqual(steady.urgent, { "0xa": "steady" })
  assert.equal(Windows.updateAttention(steady, windows, 5100, undefined, undefined, b).urgent, steady.urgent)
  assert.deepEqual(Windows.updateAttention(steady, windows, 5200, undefined, undefined, a), empty)
})

test("simultaneous requests check each window once, even with a duplicate and a missing address", () => {
  let reads = 0
  const windows = Array.from({ length: 128 }, (_, i) => ({
    get address() { reads++; return "0x" + i.toString(16) }
  }))
  const requests = { "0x1": 0, "0x2": 0, "0x7f": 0, "0xff": 0 }
  const state = { requests, urgent: {}, nextAt: 150 }
  windows.unshift(windows[1], windows[1])
  const next = Windows.updateAttention(state, windows, 150, undefined, undefined, { address: "0x2" })
  assert.deepEqual(next.urgent, { "0x1": "pulse", "0x7f": "pulse" })
  assert.equal(next.nextAt, 4950)
  assert.ok(reads <= windows.length)
})

test("a raw focus switch protects urgency while Wayland still marks the old window active", () => {
  const lagging = [{ ...a, focused: true }, b]
  const settled = [a, { ...b, focused: true }]
  const switched = Windows.updateAttention(empty, lagging, 0, "activewindowv2", "0xB")
  const pending = Windows.updateAttention(switched, lagging, 10, "urgent", "a")
  assert.equal(pending.nextAt, 160)
  const early = Windows.updateAttention(pending, lagging, 75)
  assert.equal(early.nextAt, 160)
  assert.deepEqual(early.urgent, {})
  const caughtUp = Windows.updateAttention(early, settled, 100)
  assert.equal(caughtUp.focus, undefined)
  assert.deepEqual(Windows.updateAttention(caughtUp, settled, 160).urgent, { "0xa": "pulse" })
  assert.deepEqual(Windows.updateAttention(early, lagging, 160).requests, {})
  for (const event of ["activewindowv2", "closewindow"]) {
    const cleared = Windows.updateAttention(early, lagging, 90, event, "a")
    assert.deepEqual(Windows.updateAttention(cleared, settled, 160), empty)
  }
  // An old focus event must not mask a later Wayland-first focus change.
  const aligned = Windows.updateAttention(switched, settled, 50)
  assert.deepEqual(Windows.updateAttention(aligned, lagging, 90, "urgent", "a"), empty)
})

test("urgency can precede a mapped window, but never outlives a close or a missing client", () => {
  const pending = Windows.updateAttention(empty, [], 0, "urgent", "b")
  assert.equal(pending.nextAt, 150)
  const mapped = Windows.updateAttention(pending, [b], 50)
  assert.deepEqual(mapped.urgent, {})
  assert.equal(Windows.updateAttention(mapped, [b], 150).urgent[b.address], "pulse")
  assert.deepEqual(Windows.updateAttention(pending, [], 150), empty)
  for (const event of ["closewindow", "activewindowv2"]) {
    const cleared = Windows.updateAttention(pending, [], 100, event, "b")
    assert.deepEqual(Windows.updateAttention(cleared, [b], 150), empty)
  }
})

test("each window pulses for four cycles then stays marked until seen or gone", () => {
  const windows = [a, b]
  let state = Windows.updateAttention(empty, windows, 0, "urgent", "a")
  state = Windows.updateAttention(state, windows, 100, "urgent", "b")
  assert.equal(state.nextAt, 150)
  state = Windows.updateAttention(state, windows, 150)
  assert.deepEqual(state.urgent, { "0xa": "pulse" })
  assert.equal(state.nextAt, 250)
  state = Windows.updateAttention(state, windows, 250)
  assert.equal(state.nextAt, 4950)
  state = Windows.updateAttention(state, windows, 4500, "urgent", "a")
  state = Windows.updateAttention(state, windows, 4950)
  assert.deepEqual(state.urgent, { "0xa": "steady", "0xb": "pulse" })
  assert.equal(Windows.windowUrgency(windows, state.urgent), "pulse")
  state = Windows.updateAttention(state, windows, 5050)
  assert.equal(state.nextAt, 0)
  assert.equal(Windows.windowUrgency(windows, state.urgent), "steady")
  assert.equal(Windows.itemsUrgent([{ windows }], state.urgent), true)
  assert.deepEqual(Windows.updateAttention(state, [{ ...a, focused: true }], 5100), empty)
})

test("edge coverage skips other workspaces and displays, including during monitor changes", () => {
  const area = { x: 0, y: 0, width: 1000, height: 800 }
  const monitor = {}
  const here = { ws: 2, monitor, at: [0, 0], size: [500, 800] }
  const covered = windows => Windows.coversEdge(windows, area, "bottom", 80, 2, monitor)
  const elsewhere = [{ ...here, ws: 1 }, { ...here, monitor: {} }]
  assert.equal(covered(elsewhere), false)
  assert.equal(covered([...elsewhere, { ...here, monitor: null }]), true)
  assert.equal(covered([here, { get ws() { assert.fail("already covered") } }]), true)
})

test("coversEdge sees only windows that reach the strip", () => {
  const area = { x: 100, y: 0, width: 1000, height: 800 }
  assert.equal(Windows.coversEdge([{ at: [100, 0], size: [500, 700] }], area, "bottom", 80), false)
  assert.equal(Windows.coversEdge([{ at: [100, 0], size: [500, 760] }], area, "bottom", 80), true)
  assert.equal(Windows.coversEdge([{ at: [1200, 0], size: [500, 800] }], area, "bottom", 80), false)
  assert.equal(Windows.coversEdge([{ at: null, size: null }], area, "bottom", 80), false)
})

test("smart hiding checks only the chosen strip on a rotated and scaled output", () => {
  const area = Previews.monitorArea({ x: -720, y: 120, width: 1920, height: 1080, scale: 1.5, transform: 1 })
  const at = { left: [-720, 600], right: [-20, 600], top: [-400, 120], bottom: [-400, 1380] }
  for (const [edge, point] of Object.entries(at)) {
    for (const other of Object.keys(at))
      assert.equal(Windows.coversEdge([{ at: point, size: [20, 20] }], area, other, 64), edge === other)
    assert.ok(!Windows.coversEdge([{ at: [-656, 184], size: [592, 1152] }], area, edge, 64))
  }
})

test("only the monitor showing the scratchpad hides its dock", () => {
  const a = display("DP-1"), b = display("DP-2")
  for (const name of ["special:scratchpad", "scratchpad"]) {
    a.lastIpcObject.specialWorkspace = { name }
    assert.deepEqual([a, b].map(Windows.scratchpadOpen), [true, false])
  }
  for (const name of ["", "special:console", "special:scratchpad2", undefined, 1]) {
    a.lastIpcObject.specialWorkspace = { name }
    assert.equal(Windows.scratchpadOpen(a), false)
  }
  assert.equal(Windows.scratchpadOpen(null), false)
})
