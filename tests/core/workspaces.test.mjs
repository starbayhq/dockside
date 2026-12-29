import { test } from "node:test"
import assert from "node:assert/strict"
import { core } from "../load.mjs"

const Workspaces = core("Workspaces")

const win = (key, ws, extra = {}) => ({ key, ws, address: key + ws, focused: false, ...extra })

test("a new workspace follows the last one on its display, filling gaps only at the end", () => {
  const next = (block, ...ids) => Workspaces.nextWorkspace(block, new Set(ids))
  assert.equal(next(0), 1)
  assert.equal(next(0, 1, 4, 11), 5)
  assert.equal(next(1, 1, 9, 11, 13, 15), 16)
  assert.equal(next(1, 1, 11, 13, 20), 12)
  assert.equal(next(0, 1, 2, 3, 4, 5, 6, 7, 8, 9), 10)
  assert.equal(next(0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10), 0)
  assert.equal(next(10, 101, 103), 104)
  assert.equal(next(-1), 0)
  assert.equal(next(214748364, 2147483647), 2147483641)
  assert.equal(next(214748365), 0)
})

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

test("the first displayed window can arrive after another window of a visiting workspace", () => {
  const windows = [win("a", 11, { output: "old" }), win("b", 11, { output: "here" }), win("c", 1)]
  const sections = Workspaces.buildSections(windows, 1, 0, { block: 0, monitor: "here" })
  assert.deepEqual(sections.map(s => [s.id, s.items.map(i => i.key)]), [[1, ["c"]], [11, ["a", "b"]]])
})

test("a visiting workspace shows its apps on the display where the windows are", () => {
  const windows = [win("editor", 2, { output: "there" }), win("logs", 12, { output: "there" })]
  const home = { block: 0, monitor: "here" }, host = { block: 1, monitor: "there" }
  assert.deepEqual(Workspaces.buildSections(windows, 1, 0, home), [])
  const slots = Workspaces.buildSections(windows, 1, 5, home)
  assert.deepEqual(slots[1].items, [])
  assert.deepEqual(Workspaces.atFront(["editor"], slots, []), ["editor"])
  const visiting = Workspaces.buildSections(windows, 2, 0, host)
  assert.deepEqual(visiting.map(s => [s.id, s.active, s.items[0].key]),
    [[12, false, "logs"], [2, true, "editor"]])
  assert.deepEqual(Workspaces.atFront(["editor"], visiting, []), [])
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

test("many pins share one pass over open and minimized apps", () => {
  let reads = 0
  const items = Array.from({ length: 128 }, (_, i) => ({ get key() { reads++; return "app" + i } }))
  const sections = [{ items: items.slice(0, 48) }, { items: items.slice(48, 96) }]
  const pins = ["mail", "app127", "app0", "chat", "app95", "app96", "music"]
  assert.deepEqual(Workspaces.atFront(pins, sections, items.slice(96)), ["mail", "chat", "music"])
  assert.equal(reads, items.length)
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

test("switching between existing rows only changes the active number", () => {
  const place = { block: 1, monitor: "DP-1" }
  const windows = [win("a", 11), win("b", 13), win("c", 3, { output: place.monitor })]
  const groups = Workspaces.buildSections(windows, -1, 0, place)
  const first = Workspaces.withActive(groups, 11)
  const next = Workspaces.withActive(groups, 13, first)
  assert.deepEqual(next, Workspaces.buildSections(windows, 13, 0, place))
  assert.equal(next[0].items, first[0].items)
  assert.equal(next[1].items, first[1].items)
  assert.equal(next[2], first[2])
  assert.equal(Workspaces.withActive(groups, 13, next), next)
  assert.equal(Workspaces.withActive(groups, 12, next), null)
  assert.deepEqual(Workspaces.withActive([], 11, first), [])
  assert.equal(groups.some(s => s.active), false)
})

test("an empty local workspace slots in before visiting numbers and vanishes on switch", () => {
  const place = { block: 1, monitor: "DP-1" }
  const windows = [win("a", 12), win("b", 14), win("visitor", 3, { output: place.monitor }), win("other", 25)]
  const groups = Workspaces.buildSections(windows, -1, 0, place)
  let previous
  for (const id of [11, 13, 20, 12, 3]) {
    const next = Workspaces.withActive(groups, id, previous, place.block)
    assert.deepEqual(next, Workspaces.buildSections(windows, id, 0, place))
    assert.equal(Workspaces.withActive(groups, id, next, place.block), next)
    previous = next
  }
  // The other monitor's window could be changing displays. Regroup it.
  assert.equal(Workspaces.withActive(groups, 25, previous, place.block), null)
  assert.deepEqual(Workspaces.withActive([], 11, previous, place.block), [])
})

test("reusing workspace rows keeps interleaved app windows in order and catches moves", () => {
  const a = win("a", 1), b = win("b", 1), c = win("a", 1, { address: "c" }), d = win("d", 2)
  const initial = Workspaces.buildSections([a, b, c, d], -1)
  const build = windows => Workspaces.buildSections(windows, -1, 0, undefined, initial)
  assert.equal(build([a, b, c, d]), initial)
  assert.equal(build([a, c, d, b]), initial)
  const changed = build([c, b, a, d])
  assert.deepEqual(changed[0].items[0].windows, [c, a])
  assert.equal(changed[0].items[1], initial[0].items[1])
  assert.equal(changed[1], initial[1])
  const moved = build([a, b, { ...c, ws: 2 }, d])
  assert.deepEqual(moved[0].items[0].windows, [a])
  assert.equal(moved[1].items[1], initial[1].items[0])
  assert.deepEqual(initial[0].items[0].windows, [a, c])
})

test("closing the first app in a crowded row keeps the others without repeatedly searching the old row", () => {
  const windows = Array.from({ length: 128 }, (_, i) => win("app" + i, 1))
  let reads = 0
  const old = windows.map(w => ({ get key() { reads++; return w.key }, windows: [w] }))
  const next = Workspaces.groupApps(windows.slice(1), old)
  assert.equal(next.length, old.length - 1)
  assert.ok(next.every((item, i) => item === old[i + 1]))
  assert.ok(reads <= 2 * old.length)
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
