import { test } from "node:test"
import assert from "node:assert/strict"
import { core } from "../load.mjs"

const Workspaces = core("Workspaces")

const win = (key, ws, extra = {}) => ({ key, ws, address: key + ws, focused: false, ...extra })

test("sections: the default workspaces, those with windows and the one in front, in order", () => {
  const windows = [win("zen", 1), win("foot", 1), win("chat", 3), win("foot", 9), win("foot", 1, { address: "second" })]
  const s = Workspaces.buildSections(windows, 2)
  assert.deepEqual(s.map(x => [x.id, x.active]), [[1, false], [2, true], [3, false], [9, false]])
  assert.deepEqual(s[0].items.map(i => [i.key, i.windows.length]), [["zen", 1], ["foot", 2]])
  assert.deepEqual(s[1].items, [])
  assert.deepEqual(Workspaces.buildSections(windows, 2, 5).map(x => x.id), [1, 2, 3, 4, 5, 9])
})

test("sections: with nothing open there are none, not even the one in front", () => {
  assert.deepEqual(Workspaces.buildSections([], 1), [])
  assert.deepEqual(Workspaces.buildSections([], 2, 3).map(x => [x.id, x.active]), [[1, false], [2, true], [3, false]])
  // What is open on another display doesn't count.
  const windows = [win("zen", 12, { output: "eDP-1" })]
  assert.deepEqual(Workspaces.buildSections(windows, 21, 0, { block: 2, monitor: "DP-3" }), [])
})

test("what leaves a row keeps its place until it is gone", () => {
  assert.deepEqual(Workspaces.withLeaving(["1", "2", "3"], ["1", "3"]), ["1", "2", "3"])
  assert.deepEqual(Workspaces.withLeaving(["1", "2", "3"], ["3", "5"]), ["1", "2", "3", "5"])
  assert.deepEqual(Workspaces.withLeaving(["1"], []), ["1"])
  assert.deepEqual(Workspaces.withLeaving([], ["1", "2"]), ["1", "2"])
})

test("a kept app is at the front only while nothing else in the dock shows it", () => {
  const sections = Workspaces.buildSections([win("zen", 1), win("foot", 2), win("foot", 3)], 1)
  const pins = ["zen", "mail", "foot", "music", "chat"]
  assert.deepEqual(Workspaces.atFront(pins, sections, [{ key: "music", ws: 0 }]), ["mail", "chat"])
  assert.deepEqual(Workspaces.atFront(pins, [], []), pins)
  // One that is open on another display is in none of these sections.
  const here = Workspaces.buildSections([win("zen", 12, { output: "DP-3" })], 1, 0, { block: 0, monitor: "eDP-1" })
  assert.deepEqual(Workspaces.atFront(["zen"], here, []), ["zen"])
})

test("sections: each monitor shows its own Omarchy block of ten", () => {
  const blocks = Workspaces.parseMonitorBlocks("0\t\teDP-1\n1\teDP-1\tApple Panel 45c\n2\tDP-3\tDell U2720Q\nbroken\n")
  assert.deepEqual(blocks, { "eDP-1": 1, "DP-3": 2 })
  assert.equal(Workspaces.monitorBlock(blocks, "eDP-1", 3), 1)
  // Before Omarchy writes the file, the shown workspace names the block.
  assert.equal(Workspaces.monitorBlock({}, "HDMI-A-1", 13), 1)
  assert.equal(Workspaces.monitorBlock({}, "HDMI-A-1", -1), 0)
  assert.deepEqual([1, 10, 11, 13, 20, 21].map(Workspaces.spaceSlot), [1, 10, 1, 3, 10, 1])
  assert.deepEqual([1, 10, 11, 20, 21].map(Workspaces.spaceBlock), [0, 0, 1, 1, 2])

  // The last one is on a workspace of an unplugged monitor, visiting this one.
  const windows = [win("zen", 12, { output: "eDP-1" }), win("foot", 13, { output: "eDP-1" }),
    win("mail", 21, { output: "DP-3" }), win("chat", 35, { output: "eDP-1" })]
  const laptop = Workspaces.buildSections(windows, 13, 5, { block: 1, monitor: "eDP-1" })
  assert.deepEqual(laptop.map(x => x.id), [11, 12, 13, 14, 15, 35])
  assert.equal(laptop[2].active, true)
  assert.deepEqual(Workspaces.buildSections(windows, 21, 5, { block: 2, monitor: "DP-3" }).map(x => x.id), [21, 22, 23, 24, 25])
})

test("what did not change keeps its objects, so only the icons that did are updated", () => {
  const a = win("zen", 1), b = win("foot", 1), c = win("mail", 2)
  const before = Workspaces.buildSections([a, b, c], 1, 3, undefined, [])
  assert.equal(Workspaces.buildSections([a, b, c], 1, 3, undefined, before), before)
  // Another window takes the focus on workspace 1.
  const moved = Workspaces.buildSections([a, { ...b, focused: true }, c], 1, 3, undefined, before)
  assert.notEqual(moved, before)
  assert.equal(moved[0].items[0], before[0].items[0])
  assert.notEqual(moved[0].items[1], before[0].items[1])
  assert.deepEqual([moved[1] === before[1], moved[2] === before[2]], [true, true])
  // Going to another workspace changes two sections, not their items.
  const away = Workspaces.buildSections([a, b, c], 2, 3, undefined, before)
  assert.deepEqual([0, 1, 2].map(i => away[i] === before[i]), [false, false, true])
  assert.deepEqual([0, 1].map(i => away[i].items === before[i].items), [true, true])
  const closed = Workspaces.buildSections([b, c], 1, 3, undefined, before)
  assert.equal(closed[0].items[0], before[0].items[1])
})

test("app ids are data even when they match JavaScript property names", () => {
  const keys = ["constructor", "toString", "__proto__"]
  assert.deepEqual(Workspaces.buildSections(keys.map(k => win(k, 1)), 1)[0].items.map(i => i.key), keys)
})

test("a workspace's layout comes from Omarchy's file for it", () => {
  assert.equal(Workspaces.savedLayout('return { mode = "scrolling", columns = 3 }'), "scrolling")
  assert.equal(Workspaces.savedLayout('default = "floating"'), "floating")
  for (const text of ["", null, 'mode = "monocle"', "mode = dwindle"]) assert.equal(Workspaces.savedLayout(text), "")
})

test("insertion follows the handle across narrow and wide neighbors in either direction", () => {
  const gap = dx => Workspaces.workspaceGap([96, 26, 160, 46, 26], 4, 2, dx)
  assert.equal(gap(-14).to, 2)
  assert.deepEqual(gap(-16), { to: 1, offset: -30 })
  assert.deepEqual(gap(-81), { to: 0, offset: -130 })
  assert.deepEqual(gap(24), { to: 2, offset: 0 })
  assert.deepEqual(gap(26), { to: 3, offset: 50 })
  assert.deepEqual(gap(1000), { to: 4, offset: 80 })
})

test("workspace drops stay on numbered slots of the same monitor", () => {
  for (const ids of [[10, 11], [1, 1], [1, -1], [2, 1], [1, "2;"], [99, 100]])
    assert.deepEqual(Workspaces.workspacePath(ids, 0, 1), [])
  assert.deepEqual(Workspaces.workspacePath([1, 2], 1, 1), [])
  assert.deepEqual(Workspaces.workspacePath([1, 2], 1, -1), [])
  assert.deepEqual(Workspaces.workspacePath([1, 10, 11, 20], 2, 3), [11, 20])
})
