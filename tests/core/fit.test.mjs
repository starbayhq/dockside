import { test } from "node:test"
import assert from "node:assert/strict"
import { core } from "../load.mjs"

const Windows = core("Windows")
const Fit = core("Fit")

function group(key, count, options = {}) {
  return { key, count, digits: key.length * 0.7, folded: false, visit: -1, ...options }
}

function input(available, options = {}) {
  return {
    available, size: 36, scale: 1, md: 6, side: 5, sm: 4, xs: 3, hot: "",
    button: false, pins: 0, folders: 0, minimized: Windows.minimizedGroup(0, -1),
    sections: [group("1", 4, { active: true }), group("2", 3)],
    ...options
  }
}

test("the keyboard menu includes folded stacks and empty numbers in dock order", () => {
  const i = input(4000, {
    button: true, pins: 2, folders: 1, minimized: Windows.minimizedGroup(3, -1),
    sections: [group("1", 0, { active: true }), group("2", 2, { folded: true })]
  })
  assert.deepEqual(Fit.hidden(i), [
    { kind: "button" }, { kind: "pin", key: "", index: 0 }, { kind: "pin", key: "", index: 1 },
    { kind: "workspace", key: "1" }, { kind: "workspace", key: "2" },
    { kind: "app", key: "2", index: 0 }, { kind: "app", key: "2", index: 1 },
    { kind: "folder", key: "", index: 0 },
    ...[0, 1, 2].map(index => ({ kind: "minimized", key: "minimized", index }))
  ])
})

test("unconstrained geometry includes every gap, separator, label and stack", () => {
  const p = Fit.plan(input(4000, {
    button: true, pins: 3, folders: 2, minimized: Windows.minimizedGroup(2, -1)
  }))
  const row = n => n * 46
  const sections = (18 + 4) * 2 + row(4) + row(3) + 3
  const strip = [46, row(3), 1, sections, 1, row(2), 1, row(2) + 4]
  assert.equal(p.width, 10 + strip.reduce((a, b) => a + b) + (strip.length - 1) * 4)
  assert.equal(p.level, 0)
  assert.deepEqual(p.ids, ["1", "2"])
  assert.equal(Fit.stackWidth(p, 3), 66)
  assert.equal(Fit.stackWidth(p, 12), Fit.stackWidth(p, 3))
})

test("a line only stands between two things that are there", () => {
  const width = options => Fit.plan(input(4000, { sections: [], ...options })).width
  assert.equal(width({}), 10)
  assert.equal(width({ folders: 1 }), 10 + 46)
  assert.equal(width({ button: true }), 10 + 46)
  assert.equal(width({ button: true, folders: 1 }), 10 + 46 + 4 + 1 + 4 + 46)
  assert.equal(width({ folders: 1, sections: [group("1", 1)] }), 10 + 18 + 4 + 46 + 4 + 1 + 4 + 46)
})

test("opening a different workspace keeps the unchanged rows and number list", () => {
  function layout(active) {
    return input(2000, { sections: ["1", "2", "3"].map(key =>
      group(key, 4, { active: active === key, folded: active !== key })) })
  }
  const first = Fit.plan(layout("1"))
  const second = Fit.plan(layout("2"), first)
  assert.equal(second.ids, first.ids)
  assert.equal(second.rows["3"], first.rows["3"])
  assert.equal(second.rows.minimized, first.rows.minimized)
  assert.equal(first.rows["1"].folded, false)
  assert.equal(second.rows["1"].folded, true)
  assert.equal(second.rows["2"].folded, false)
  const narrow = Fit.plan({ ...layout("2"), available: 40 }, second)
  assert.notEqual(narrow.ids, second.ids)
  assert.deepEqual(first.ids, ["1", "2", "3"])
})

test("refitting skips metadata changes and matches a full solve across workspace switches", () => {
  function layout(available, active, collapse) {
    return input(available, { sections: [1, 6, 3].map((count, i) =>
      group(String(i + 1), count, { active: i === active, folded: collapse && i !== active })) })
  }
  for (const available of [90, 210, 290, 430, 2000]) {
    for (const collapse of [true, false]) {
      let before = layout(available, 0, collapse)
      let prev = Fit.plan(before)
      assert.equal(Fit.refit(layout(available, 0, collapse), before, prev), prev)
      for (const active of [1, 2, 0]) {
        const next = layout(available, active, collapse)
        const expected = Fit.plan(next, prev)
        const folded = prev.rows["1"].folded
        const plan = Fit.refit(next, before, prev)
        assert.deepEqual(plan, expected)
        if (available === 2000 && !collapse) assert.equal(plan, prev)
        if (available === 2000) assert.equal(plan.ids, prev.ids)
        assert.equal(prev.rows["1"].folded, folded)
        before = next
        prev = plan
      }
    }
  }
})

test("refitting accounts for theme, orientation, window and hover changes", () => {
  const before = input(2000)
  const prev = Fit.plan(before)
  for (const changes of [
    { available: 160 }, { vertical: true }, { size: 48 }, { scale: 1.5 }, { md: 8 }, { side: 4 },
    { sm: 3 }, { xs: 1 }, { button: true }, { pins: 2 }, { folders: 1 },
    { minimized: Windows.minimizedGroup(3, -1) }, { sections: [group("1", 3)] },
    { sections: before.sections.slice().reverse() }, { sections: [group("1", 8), group("2", 3)] },
    { sections: [group("1", 4, { digits: 1.6 }), group("2", 3)] }
  ]) {
    const i = input(2000, changes)
    assert.deepEqual(Fit.refit(i, before, prev), Fit.plan(i, prev))
  }
  const crowded = input(120)
  const narrow = Fit.plan(crowded)
  const hover = { ...crowded, hot: "2" }
  assert.deepEqual(Fit.refit(hover, crowded, narrow), Fit.plan(hover, narrow))
})

test("adding or removing icons measures only changed rows until space runs out", () => {
  for (const available of [130, 315, 2000]) {
    let before = input(available), prev = Fit.plan(before)
    for (const count of [0, 1, 2, 4, 5, 1, 0]) {
      const next = input(available, { sections: [group("1", 4, { active: true }), group("2", count, { folded: count > 1 })] })
      const expected = Fit.plan(next, prev)
      const plan = Fit.refit(next, before, prev)
      assert.deepEqual(plan, expected)
      if (available === 2000) {
        assert.equal(plan.rows["1"], prev.rows["1"])
        assert.equal(plan.ids, prev.ids)
        assert.equal(prev.rows["2"].count, before.sections[1].count)
      }
      before = next
      prev = plan
    }
  }
})

function densityInput(density, options = {}) {
  const i = input(2000, options)
  const spacing = Fit.spacing(density, i.sm, i.md)
  return { ...i, side: spacing.side, md: spacing.inset, sm: spacing.gap }
}

test("folded rows use the current cell margins at every density", () => {
  for (const density of ["relaxed", "compact", "dense"]) {
    const i = densityInput(density, { size: 37, md: 9, sm: 5 })
    for (const available of [2000, 360, 170]) {
      const p = Fit.plan({ ...i, available })
      const small = Math.round(p.size * 0.82)
      assert.equal(Fit.stackWidth(p, 0), 0)
      for (const count of [1, 2, 3, 10]) {
        const art = small + Math.round(small * 0.42) * (Math.min(count, 3) - 1)
        assert.equal(Fit.stackWidth(p, count) - art, p.cell - p.size)
      }
      assert.equal(Fit.rowWidth(p, 2), 2 * p.cell)
      assert.equal(Fit.sectionWidth(p, 20, 0), 20 + 2 * p.gap)
      assert.equal(Fit.sectionWidth(p, 20, p.cell), 20 + p.gap + p.cell)
    }
  }
})

test("each step brings icons, folders and cards closer without touching the artwork", () => {
  const extra = { pins: 2, folders: 3, minimized: Windows.minimizedGroup(2, -1) }
  const plans = ["relaxed", "compact", "dense"].map(d => Fit.plan(densityInput(d, extra)))
  assert.deepEqual(plans.map(p => p.cell - p.size), [10, 6, 4])
  assert.deepEqual(plans.map(p => p.size), [36, 36, 36])
  // Room for the running mark stays, across the dock only.
  assert.deepEqual(plans.map(p => p.slot), [48, 48, 44])
  for (const [n, p] of plans.entries()) {
    assert.equal(p.edge + p.side, p.gap + p.inset)
    if (n) assert.ok(p.width < plans[n - 1].width && p.gap < plans[n - 1].gap)
    // One more folder or kept app costs exactly one cell, like an app.
    for (const more of [{ folders: 4 }, { pins: 3 }])
      assert.equal(Fit.plan(densityInput(["relaxed", "compact", "dense"][n], { ...extra, ...more })).width, p.width + p.cell)
  }
})

test("extra compact trims slots and all four edges without shrinking the artwork", () => {
  for (const size of [24, 36, 64]) {
    const compact = Fit.plan(densityInput("compact", {size}))
    const dense = Fit.plan(densityInput("dense", {size}))
    assert.equal(dense.size, size)
    assert.equal(dense.slot, size + 8)
    assert.equal(dense.gap, 1)
    assert.ok(dense.width < compact.width)
    assert.ok(dense.slot + 2 * dense.gap < compact.slot + 2 * compact.gap)
    assert.equal(Fit.rowWidth(dense, 3), 3 * (size + 4))
  }
})

test("tiny theme spacing still leaves room for the icon and its window mark", () => {
  for (const density of ["relaxed", "compact", "dense"]) {
    const p = Fit.plan(densityInput(density, { md: 1 }))
    assert.equal(p.size, 36)
    assert.equal(p.inset, 4)
  }
})

test("spacing, idle folds, smaller icons, then overflow, in order", () => {
  const full = Fit.plan(input(2000))
  const tight = Fit.plan(input(full.width - 1))
  assert.ok(tight.side < 5)
  assert.equal(tight.rows["2"].folded, false)
  const folded = Fit.plan(input(300))
  assert.equal(folded.rows["2"].folded, true)
  assert.equal(folded.size, 36)
  const smaller = Fit.plan(input(200))
  assert.equal(smaller.rows["1"].folded, false)
  assert.ok(smaller.size >= 24 && smaller.size < 36)
  assert.equal(smaller.overflow, false)
  const less = Fit.plan(input(135))
  assert.equal(less.size, 24)
  assert.ok(less.overflow)
  assert.ok(less.rows["1"].count > 0 && less.rows["1"].count < 4)
  assert.deepEqual(less.ids, ["1", "2"])
})

test("three minimized windows form one stack, with the full row reachable on hover", () => {
  const tray = (count, visit = -1, hot = "", available = 2000) =>
    input(available, { sections: [], minimized: Windows.minimizedGroup(count, visit), hot })
  for (const n of [1, 2, 3, 10]) {
    const p = Fit.plan(tray(n))
    assert.equal(p.rows.minimized.count, n)
    assert.equal(p.rows.minimized.folded, n >= 3)
    assert.equal(p.width, 2 * p.edge + p.gap + 1 + 4 + (n >= 3 ? Fit.stackWidth(p, 3) : Fit.rowWidth(p, n)))
    const open = Fit.plan(tray(n, 0, "minimized"), p)
    assert.equal(open.rows.minimized.folded, false)
    assert.equal(open.width, 2 * p.edge + p.gap + 1 + 4 + Fit.rowWidth(open, n))
  }
  // The third card is leaving: the two that stay open out right away.
  assert.equal(Windows.minimizedGroup(3, -1, 2).folded, false)
  assert.equal(Windows.minimizedGroup(3, -1, 2).count, 3)
  assert.equal(Fit.plan(tray(2, -1, "", 55)).rows.minimized.folded, false)
  assert.equal(Fit.plan(tray(8, 0, "1", 110)).rows.minimized.folded, true)
})

test("overflow keeps a minimized stack whole and gives hovered cards priority", () => {
  const crowded = (available, open) => input(available, {
    minimized: Windows.minimizedGroup(20, open ? 0 : -1), hot: open ? "minimized" : "",
    sections: [group("1", 10, { active: true })], button: true
  })
  for (let w = 1; w <= 1200; w += 7) {
    const folded = Fit.plan(crowded(w, false))
    assert.ok([0, 20].includes(folded.rows.minimized.count))
    const i = crowded(w, true)
    const p = Fit.plan(i, folded)
    assert.ok(p.width <= w)
    assert.equal(p.rows.minimized.folded, false)
    const shown = p.rows.minimized.count
    if (w >= 100) assert.ok(shown >= 1)
    if (w >= 150) assert.ok(p.rows["1"].count >= 1)
    const hidden = Fit.hidden(i, p).filter(e => e.kind === "minimized")
    assert.equal(hidden.length + shown, 20)
    assert.ok(hidden.every((e, n) => e.index === n + shown))
  }
})

test("a fourth icon never displaces an already fitted fan", () => {
  for (const tray of [false, true]) {
    function layout(n) {
      const sections = [group("1", 9, { active: true })]
      if (!tray) sections.push(group("2", n, { folded: true }))
      return input(tray ? 361 : 372, {
        sections, vertical: true, button: true, pins: 15,
        minimized: Windows.minimizedGroup(tray ? n : 0, -1)
      })
    }
    let before = layout(3), p = Fit.plan(before)
    assert.equal(p.width, before.available)
    for (const count of [4, 8, 3]) {
      const next = layout(count)
      p = Fit.refit(next, before, p)
      assert.equal(p.rows[tray ? "minimized" : "2"].count, count)
      assert.equal(p.width, before.available)
      assert.ok(!Fit.hidden(next, p).some(e => e.kind === (tray ? "minimized" : "app")))
      before = next
    }
  }
})

test("short edges leave an app to pick on both the hovered and the active workspace", () => {
  const sections = Array.from({ length: 10 }, (_, i) => group(String(i + 1), 3, {
    active: i === 0, folded: i > 0 && i !== 9, visit: i === 9 ? 0 : -1
  }))
  const i = input(160, { vertical: true, sections, hot: "10" })
  const p = Fit.plan(i)
  assert.ok(p.width <= i.available)
  assert.ok(p.rows["10"].count && p.rows["1"].count)
  assert.equal(Fit.hidden(i, p).filter(e => e.kind === "workspace").length, sections.length - p.ids.length)
})

test("opening a tray can borrow space from empty numbers and closing it restores the fan", () => {
  const layout = open => input(270, {
    vertical: true, size: 72, scale: 2, md: 12, side: 10, sm: 8, xs: 6,
    sections: [1, 2, 3, 4, 5, 10].map(n => group(String(n), 0, { active: n === 10 })),
    hot: open ? "minimized" : "", minimized: Windows.minimizedGroup(4, open ? 0 : -1)
  })
  const rest = Fit.plan(layout(false))
  assert.ok(!rest.overflow)
  const open = Fit.plan(layout(true), rest)
  assert.ok(open.rows.minimized.count > 0 && !open.rows.minimized.folded)
  assert.ok(open.rows["10"].visible)
  assert.deepEqual(Fit.plan(layout(false), open), rest)
})

test("fold animations reserve the full row width even at normal spacing", () => {
  const i = input(2000, {
    sections: [group("1", 3, { folded: true })],
    minimized: Windows.minimizedGroup(5, -1)
  })
  const p = Fit.plan(i)
  const full = p.width + Fit.rowWidth(p, 3) - Fit.stackWidth(p, 3)
    + Fit.rowWidth(p, 5) - Fit.stackWidth(p, 5)
  for (const available of [full, full - 1]) {
    const state = { ...i, available }
    const plan = Fit.plan(state)
    assert.equal(plan.level, 0)
    assert.equal(Fit.animationFits(state, plan), available === full)
  }
})

test("hover can reopen a forced fold without dropping earlier numbers or folding the active row", () => {
  const sections = [group("1", 4, { active: true }), group("2", 4, { visit: 0 }), group("3", 4, { visit: 1 })]
  const p = Fit.plan(input(355, { hot: "3", sections }))
  assert.equal(p.rows["2"].folded, true)
  for (const k of ["1", "3"]) {
    assert.equal(p.rows[k].folded, false)
    assert.equal(p.rows[k].count, 4)
  }
  assert.equal(p.overflow, false)
  const narrow = Fit.plan(input(160, { hot: "3", sections }))
  assert.deepEqual(narrow.ids, ["1", "2", "3"])
  assert.ok(narrow.rows["3"].count > 0 && narrow.rows["1"].count > 0)
})

test("hysteresis relaxes with headroom and never reuses a stale cut", () => {
  const full = Fit.plan(input(2000))
  const tight = Fit.plan(input(full.width - 1))
  assert.equal(Fit.plan(input(full.width + 2), tight).level, tight.level)
  assert.equal(Fit.plan(input(full.width + 8), tight).level, 0)
  const groups = Array.from({ length: 20 }, (_, i) => group(String(i + 1), 0))
  const before = Fit.plan(input(100, { sections: groups }))
  const after = Fit.plan(input(100, { sections: groups.map(s => ({ ...s, active: s.key === "20" })), hot: "19" }), before)
  assert.deepEqual(after.ids, ["19", "20"])
  assert.equal(Fit.hidden(input(100, { sections: groups }), after).length, 18)
})

test("overflow does not move an app back and forth at the threshold", () => {
  const many = { sections: [group("1", 40, { active: true })] }
  const first = Fit.plan(input(200, many))
  const edge = first.width + first.cell
  assert.equal(Fit.plan(input(edge, many), first).rows["1"].count, first.rows["1"].count)
  assert.equal(Fit.plan(input(edge + 8, many), first).rows["1"].count, first.rows["1"].count + 1)
})

test("an empty dock never offers an empty overflow list during a resize", () => {
  for (const available of [0, 1, 7, 12, 32, 160]) {
    const empty = input(available, { sections: [] })
    const button = Fit.plan({ ...empty, button: true })
    for (const p of [Fit.plan(empty), Fit.plan(empty, button)]) {
      assert.ok(!p.overflow)
      assert.equal(p.width, p.edge * 2)
      assert.ok(p.width <= available)
    }
  }
})

test("every hidden app, number, folder and button is reachable exactly once", () => {
  for (const scale of [0.85, 1, 1.5, 2]) {
    let prev
    for (let w = 1; w <= 3800; w += 17) {
      const i = input(w, {
        scale, size: Math.round(50 * scale), md: Math.round(7 * scale), side: Math.round(5 * scale), sm: Math.round(4 * scale),
        button: true, pins: 5, folders: 6, minimized: Windows.minimizedGroup(4, -1), hot: "10",
        sections: Array.from({ length: 12 }, (_, n) =>
          group(String(n + 1), n, { active: n === 7, folded: n === 3, visit: n === 9 ? 0 : -1 }))
      })
      const p = Fit.plan(i, prev)
      prev = p
      assert.ok(p.width <= w && p.width >= 0, `width ${p.width} at ${w} scale ${scale}`)
      assert.ok(p.size >= Math.round(24 * scale))
      assert.ok(p.width >= Math.min(w, Fit.minimumSize(i.size, scale)))
      const hidden = Fit.hidden(i, p)
      assert.equal(p.overflow, !!hidden.length)
      assert.equal(new Set(hidden.map(e => JSON.stringify(e))).size, hidden.length)
      assert.equal(hidden.filter(e => e.kind === "workspace").length + p.ids.length, i.sections.length)
      for (const g of i.sections.concat(i.minimized)) {
        const hiddenItems = hidden.filter(e => e.key === g.key && e.index !== undefined)
        assert.equal(p.rows[g.key].count + hiddenItems.length, g.count)
        assert.ok(hiddenItems.every((e, n) => e.index === p.rows[g.key].count + n))
      }
      for (const [kind, field] of [["button", "button"], ["pin", "pins"], ["folder", "folders"]])
        assert.equal(hidden.filter(e => e.kind === kind).length + Number(p[field]), Number(i[field]))
    }
  }
})
