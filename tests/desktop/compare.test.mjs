import { test } from "node:test"
import assert from "node:assert/strict"
import { spawnSync } from "node:child_process"
import { mkdtempSync, rmSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { fileURLToPath } from "node:url"

const script = fileURLToPath(new URL("compare.py", import.meta.url))
const workload = total => ({ focus: total / 4, switch: total / 2, launch: total / 4, total })
const run = (visible = 100, hidden = 10) => ({
  dock: "dockside", visible: workload(visible), hidden: workload(hidden), idle: 0, hiddenIdle: 0, private: 20
})

function fixture(t, initial = [run(), run(), run(900)]) {
  const dir = mkdtempSync(join(tmpdir(), "dockside-compare-"))
  t.after(() => rmSync(dir, { recursive: true, force: true }))
  let id = 0
  function save(data) {
    const path = join(dir, `${++id}.json`)
    writeFileSync(path, typeof data === "string" ? data : JSON.stringify(data))
    return path
  }
  const before = initial.map(save)
  function compare(after, ...options) {
    return spawnSync("python3", [script, "--before", ...before, "--after", ...after, ...options],
      { encoding: "utf8", timeout: 5000 })
  }
  return { before, save, compare }
}

function active(dock = "dockside", gpu = 10) {
  const parts = ["focus", "rapid", "settled", "hover"]
  if (dock === "dockside") parts.push("pulse")
  const row = () => Object.fromEntries(parts.map(key => [key, { cpu: 25, gpu }]))
  return { dock, hz: 60, scale: 2, active: { bottom: row(), right: row() } }
}

function refresh() {
  const row = () => ({ focus: { first: 1, interval: 8 }, fold: { first: 2, interval: 8 } })
  return { dock: "dockside", hz: 120, refresh: { "2x": row(), "1.5x": row() } }
}

function counted(dock = "dockside") {
  const data = active(dock)
  data["per-frame"] = data.active
  delete data.active
  for (const row of Object.values(data["per-frame"])) {
    if (dock === "dockside") {
      row.lift = { ...row.hover }
      row.bounce = { ...row.pulse }
    }
    for (const sample of Object.values(row))
      Object.assign(sample, { swaps: 100, shell: 20, helpers: 5 })
  }
  return data
}

const three = data => [data, data, data]

function grid(count = 28, gap = 8, gpuPerSwap = 0.6) {
  const frames = Array.from({ length: count }, (_, i) => 20 + gap * i)
  return { hz: 120, windows: 108, files: 10000,
    gridOpen: { cpu: 40, shell: 30, helpers: 10, gpu: gpuPerSwap * count, frames } }
}

test("grid checks CPU, GPU per swap, first swap, p95 interval and lost frames separately", t => {
  const { save, compare } = fixture(t, three(grid()))
  const slower = grid(20, 12, 0.8)
  Object.assign(slower.gridOpen, { cpu: 51, shell: 41, frames: slower.gridOpen.frames.map(t => t + 9) })
  const result = compare([grid(), slower, slower].map(save))
  assert.equal(result.status, 1, result.stderr)
  assert.match(result.stdout, /grid\.cpu\s+40\.00\s+51\.00.*REGRESSION/)
  assert.match(result.stdout, /grid\.shell.*REGRESSION/)
  assert.match(result.stdout, /grid\.gpuPerSwap\s+600\.00\s+800\.00.*µs GPU\/swap.*REGRESSION/)
  assert.match(result.stdout, /grid\.frames\s+28\.00\s+20\.00.*minimum.*REGRESSION/)
  assert.match(result.stdout, /grid\.first\s+20\.00\s+29\.00.*REGRESSION/)
  assert.match(result.stdout, /grid\.interval\s+8\.00\s+12\.00.*REGRESSION/)
  // Rendering more frames at the same unit cost can raise total GPU time.
  assert.equal(compare([grid(36, 6), grid(36, 6), slower].map(save)).status, 0)
  // A single long interval is outside the p95 for this sample.
  const noisy = grid(26, 10, 0.65)
  noisy.gridOpen.frames = noisy.gridOpen.frames.map((t, i) => t + (i ? 22 : 8))
  noisy.gridOpen.helpers += 10
  noisy.gridOpen.cpu += 10
  assert.equal(compare(three(noisy).map(save), "--tolerance", "0").status, 0)
})

test("the scale report shows preview and overlapping animation costs per swap", t => {
  const sample = { swaps: 25, gpu: 5, cpu: 17, shell: 7, helpers: 10 }
  const base = { ...grid(), previewOpen: sample, pulseSweep: sample }
  const { save, compare } = fixture(t, three(base))
  const after = { ...base, previewOpen: { ...sample, swaps: 50 } }
  const result = compare(three(after).map(save))
  assert.equal(result.status, 0, result.stderr)
  assert.match(result.stdout, /previewOpen\.gpuPerFrame\s+200\.00\s+100\.00/)
  assert.match(result.stdout, /pulseSweep\.perFrame\s+280\.00\s+280\.00/)
  assert.equal(compare(three({ ...base, pulseSweep: { ...sample, swaps: 0 } }).map(save)).status, 2)
})

test("grid requires comparable scenes, complete timings and consistent GPU support", t => {
  const data = grid()
  data.gridOpen.gpu = null
  const { save, compare } = fixture(t, three(data))
  const valid = three(data).map(save)
  const result = compare(valid)
  assert.equal(result.status, 0, result.stderr)
  assert.match(result.stdout, /GPU counters unavailable/)
  assert.equal(compare(valid, "--stock").status, 2)
  for (const bad of [
    grid(), { ...data, hz: 144 }, { ...data, files: 100 }, { ...data, windows: 50 },
    { ...data, dock: "omarchy-dock" }, { ...data, scale: 1.5 }, { ...data, refresh: {} },
    ...[{ cpu: 50 }, { gpu: undefined }, { frames: null }, { frames: [0, 200] },
      { frames: [20, 25, 30] }, { frames: [20, 19, 220] }, { frames: [0, false, 220] }]
      .map(row => ({ ...data, gridOpen: { ...data.gridOpen, ...row } }))
  ]) {
    const invalid = compare([save(bad), ...valid.slice(1)])
    assert.equal(invalid.status, 2)
    assert.doesNotMatch(invalid.stderr, /Traceback/)
  }
})

function detailed(dock, visible = 100, privateMiB = 20, change = 2) {
  const data = { ...run(visible), dock, hz: 120, scale: 1.5, private: privateMiB }
  const parts = shell => ({ shell, helpers: 0 })
  const memory = (privateMiB, graphicsMiB) => ({ privateMiB, graphicsMiB })
  for (const row of [data.visible, data.hidden])
    row.breakdown = Object.fromEntries(Object.entries(row).map(([key, ms]) => [key, parts(ms)]))
  return { ...data, idleBreakdown: parts(0), hiddenIdleBreakdown: parts(0), replay: parts(12),
    memory: { idle: memory(12, 10), visible: memory(privateMiB, 14),
      replay: memory(privateMiB + change, 13), hidden: memory(20, 10) } }
}

test("stock 112-action comparison is diagnostic and keeps replay and memory deltas per run", t => {
  const { save, compare } = fixture(t, three(detailed("omarchy-dock")))
  const data = detailed("dockside", 200)
  const after = [data, detailed("dockside", 200, 30, 10), detailed("dockside", 200, 40, 1)].map(save)
  assert.equal(compare(after).status, 2)
  const result = compare(after, "--stock")
  assert.equal(result.status, 0, result.stderr)
  assert.match(result.stdout, /120 Hz at 1\.5x/)
  assert.match(result.stdout, /visible\.total\s+100\.00\s+200\.00/)
  assert.match(result.stdout, /visible\.shell\.launch\s+25\.00\s+50\.00/)
  assert.match(result.stdout, /hiddenIdle\.helpers.*ms\/s/)
  assert.match(result.stdout, /replay\.shell\s+12\.00\s+12\.00/)
  assert.match(result.stdout, /private\.delta\s+2\.00\s+2\.00.*MiB/)
  assert.match(result.stdout, /graphics\.delta\s+-1\.00\s+-1\.00.*MiB/)
  assert.doesNotMatch(result.stdout, /limit|REGRESSION/)
  const broken = structuredClone(data)
  broken.visible.breakdown.focus.helpers++
  for (const bad of [run(), broken, { ...data, hz: 60 }, { ...data, scale: 2 },
    { ...data, replay: null }, { ...data, memory: {} }, { ...data, dock: "omarchy-dock" }]) {
    assert.equal(compare([save(bad), ...after.slice(1)], "--stock").status, 2)
  }
})

test("measure keeps replay outside the CPU gate and accepts unavailable graphics memory", t => {
  const data = detailed("dockside")
  for (const sample of Object.values(data.memory)) sample.graphicsMiB = null
  const { save, compare } = fixture(t, three(data))
  data.replay.helpers = 50
  const result = compare(three(data).map(save))
  assert.equal(result.status, 0, result.stderr)
  assert.match(result.stdout, /Graphics memory unavailable/)
  assert.match(result.stdout, /replay\.total\s+12\.00\s+62\.00/)
  assert.match(result.stdout, /visible\.total.*limit/)
  assert.doesNotMatch(result.stdout, /replay.*limit|visible\.shell\.total.*limit/)
  data.memory.replay.graphicsMiB = 1
  assert.equal(compare(three(data).map(save)).status, 2)
  assert.equal(compare(three(detailed("dockside")).map(save)).status, 2)
})

test("CPU per frame combines shell time and swaps within each run, excluding helpers", t => {
  const data = counted()
  data["per-frame"].right.focus.swaps = 300
  const { save, compare } = fixture(t, three(data))
  const after = counted()
  const result = compare(three(after).map(save))
  assert.equal(result.status, 0, result.stderr)
  assert.match(result.stdout, /both\.perFrame\.focus\s+100\.00\s+200\.00\s+µs/)
  assert.match(result.stdout, /both\.gpuPerFrame\.focus\s+50\.00\s+100\.00\s+µs GPU\/swap/)
  assert.match(result.stdout, /both\.swaps\.focus\s+400\.00\s+200\.00/)
  assert.match(result.stdout, /both\.perFrame\.total\s+150\.00\s+200\.00/)
  assert.match(result.stdout, /both\.perFrame\.lift/)
  assert.match(result.stdout, /both\.perFrame\.bounce/)
  for (const bad of [0, -1, 1.5, null, false]) {
    after["per-frame"].bottom.lift.swaps = bad
    assert.equal(compare(three(after).map(save)).status, 2)
  }
  assert.equal(compare(three(active()).map(save)).status, 2)
  const invalid = counted()
  invalid["per-frame"].right.bounce.shell = 99
  assert.equal(compare(three(invalid).map(save)).status, 2)
})

test("stock keyboard actions can use CPU without rendering a frame", t => {
  const stock = counted("omarchy-dock")
  for (const row of Object.values(stock["per-frame"])) row.focus.swaps = 0
  const { save, compare } = fixture(t, three(stock))
  const result = compare(three(counted()).map(save), "--stock")
  assert.equal(result.status, 0, result.stderr)
  assert.match(result.stdout, /both\.perFrame\.focus\s+n\/a\s+200\.00/)
  assert.match(result.stdout, /both\.gpuPerFrame\.focus\s+n\/a\s+100\.00/)
  assert.match(result.stdout, /both\.perFrame\.hover\s+200\.00\s+200\.00/)
  assert.doesNotMatch(result.stdout, /pulse|bounce|lift|REGRESSION/)
  const missing = counted("omarchy-dock")
  missing["per-frame"].bottom.hover.swaps = 0
  const bad = fixture(t, [stock, missing, stock])
  assert.equal(bad.compare(three(counted()).map(bad.save), "--stock").status, 2)
})

test("show one-off helper peaks while keeping combined CPU thresholds", t => {
  const data = active()
  for (const row of Object.values(data.active))
    for (const sample of Object.values(row)) Object.assign(sample, { shell: 25, helpers: 0 })
  const { save, compare } = fixture(t, three(data))
  const spike = structuredClone(data)
  Object.assign(spike.active.bottom.hover, { cpu: 45, helpers: 20 })
  const result = compare([data, spike, data].map(save), "--helpers")
  assert.equal(result.status, 0, result.stderr)
  assert.match(result.stdout, /bottom\.helpers\.hover\s+0\.00\s+20\.00\s+ms peak/)
  assert.match(result.stdout, /both\.shell\.hover\s+50\.00\s+50\.00/)
  const repeated = compare(three(spike).map(save), "--helpers")
  assert.equal(repeated.status, 1)
  assert.match(repeated.stdout, /bottom\.cpu\.hover.*REGRESSION/)
  assert.doesNotMatch(repeated.stdout, /bottom\.shell\.hover.*REGRESSION/)
  delete spike.active.bottom.hover.helpers
  assert.equal(compare(three(spike).map(save), "--helpers").status, 2)
  assert.equal(compare(three(active()).map(save), "--helpers").status, 2)
})

test("active gates keyboard totals, hover and pulse separately for CPU and GPU", t => {
  const { save, compare } = fixture(t, three(active()))
  const after = active()
  after.active.bottom.rapid.cpu += 16
  after.active.right.settled.gpu += 11
  after.active.right.hover.cpu += 10
  after.active.bottom.pulse.gpu += 11
  const result = compare([save(active()), save(after), save(after)])
  assert.equal(result.status, 1, result.stderr)
  assert.match(result.stdout, /bottom\.cpu\.total\s+75\.00\s+91\.00.*REGRESSION/)
  assert.match(result.stdout, /right\.gpu\.total\s+30\.00\s+41\.00.*REGRESSION/)
  assert.match(result.stdout, /bottom\.gpu\.pulse.*REGRESSION/)
  assert.doesNotMatch(result.stdout, /right\.cpu\.hover.*REGRESSION/)
  assert.match(result.stdout, /both\.cpu\.hover\s+50\.00\s+60\.00/)
  assert.doesNotMatch(result.stdout, /both\.cpu\.total.*REGRESSION/)
})

test("a faster focus change cannot hide a slower interrupted fold", t => {
  const { save, compare } = fixture(t, three(active()))
  const after = active()
  after.active.bottom.focus.cpu -= 14
  after.active.bottom.rapid.cpu += 14
  const result = compare(three(after).map(save))
  assert.equal(result.status, 1, result.stderr)
  assert.match(result.stdout, /bottom\.cpu\.rapid.*REGRESSION/)
  assert.doesNotMatch(result.stdout, /\.total.*REGRESSION/)
})

test("thread comparisons sum the selected workers in each sample and keep them out of the process total", t => {
  function load(a, b) {
    const data = active()
    for (const edge of Object.values(data.active))
      for (const action of Object.values(edge)) action.threads = { a, b, GUI: 4 }
    return data
  }
  const { save, compare } = fixture(t, [load(10, 0), load(0, 10), load(1, 1)])
  const after = three(load(12, 8)).map(save)
  const result = compare(after, "--threads", "a", "b")
  assert.equal(result.status, 1, result.stderr)
  assert.match(result.stdout, /both\.threads\.total\s+60\.00\s+120\.00.*REGRESSION/)
  assert.match(result.stdout, /both\.cpu\.total\s+150\.00\s+150\.00/)
  assert.equal(compare(after, "--threads", "a", "a").status, 2)
  const incomplete = load(10, 0)
  delete incomplete.active.right.hover.threads.b
  assert.equal(compare([save(incomplete), ...after], "--threads", "b").status, 2)
  assert.equal(compare([save(incomplete), ...after], "--threads", "GUI").status, 0)
})

test("stock comparison is explicit, descriptive and excludes Dockside-only attention", t => {
  const { save, compare } = fixture(t, three(active("omarchy-dock", 0)))
  const after = three(active()).map(save)
  assert.equal(compare(after).status, 2)
  const result = compare(after, "--stock")
  assert.equal(result.status, 0, result.stderr)
  assert.match(result.stdout, /both\.gpu\.total\s+0\.00\s+60\.00/)
  assert.doesNotMatch(result.stdout, /pulse|REGRESSION/)
})

test("active accepts missing GPU support but rejects mixed or incomplete samples", t => {
  const base = active("dockside", null)
  const { save, compare } = fixture(t, three(base))
  const after = three(base).map(save)
  const result = compare(after)
  assert.equal(result.status, 0, result.stderr)
  assert.match(result.stdout, /GPU counters unavailable/)
  const partial = structuredClone(base)
  partial.active.bottom.hover.gpu = 10
  const missing = structuredClone(base)
  delete missing.active.right.hover
  for (const bad of [partial, missing, active(), { ...base, scale: 1.5 }, { ...base, active: null }, refresh()]) {
    const invalid = compare([save(bad), ...after.slice(1)])
    assert.equal(invalid.status, 2)
    assert.doesNotMatch(invalid.stderr, /Traceback/)
  }
})

test("frame checks allow one vsync of initial latency and 2 ms of interval jitter at each scale", t => {
  const { save, compare } = fixture(t, three(refresh()))
  const after = refresh()
  after.refresh["1.5x"].fold.interval = 10
  after.refresh["2x"].focus.first = 9
  assert.equal(compare(three(after).map(save)).status, 0)
  after.refresh["1.5x"].fold.interval++
  after.refresh["2x"].focus.first++
  const result = compare(three(after).map(save))
  assert.equal(result.status, 1, result.stderr)
  assert.match(result.stdout, /1\.5x\.fold\.interval.*REGRESSION/)
  assert.match(result.stdout, /2x\.focus\.first.*REGRESSION/)
  assert.equal(compare(three({ ...after, hz: 60 }).map(save)).status, 2)
  after.refresh["2x"].focus.interval = 0
  assert.equal(compare(three(after).map(save)).status, 2)
})

test("hover and pulse timing require complete, matching reports at both scales", t => {
  const timings = refresh()
  for (const row of Object.values(timings.refresh)) {
    row.pulse = { first: 2, interval: 8 }
    row.hover = { first: 3, interval: 8 }
  }
  const { save, compare } = fixture(t, three(timings))
  assert.equal(compare(three(timings).map(save)).status, 0)
  timings.refresh["1.5x"].pulse.interval = 12
  timings.refresh["2x"].hover.first = 20
  const result = compare(three(timings).map(save))
  assert.equal(result.status, 1)
  assert.match(result.stdout, /1\.5x\.pulse\.interval.*REGRESSION/)
  assert.match(result.stdout, /2x\.hover\.first.*REGRESSION/)
  delete timings.refresh["1.5x"].hover
  assert.equal(compare(three(timings).map(save)).status, 2)
  assert.equal(compare(three(refresh()).map(save)).status, 2)
})

test("lift and bounce timings include both scales and keep older reports separate", t => {
  const data = refresh()
  for (const row of Object.values(data.refresh))
    for (const key of ["hover", "pulse", "lift", "bounce"]) row[key] = { first: 4, interval: 8 }
  const { save, compare } = fixture(t, three(data))
  const changed = structuredClone(data)
  changed.refresh["2x"].bounce.interval = 14
  changed.refresh["1.5x"].lift.first = 22
  const result = compare(three(changed).map(save))
  assert.equal(result.status, 1)
  assert.match(result.stdout, /2x\.bounce\.interval.*REGRESSION/)
  assert.match(result.stdout, /1\.5x\.lift\.first.*REGRESSION/)
  delete changed.refresh["2x"].bounce
  assert.equal(compare(three(changed).map(save)).status, 2)
  assert.equal(compare(three(refresh()).map(save)).status, 2)
})

test("compare median totals directly and report workload, idle and private costs", t => {
  const { save, compare } = fixture(t)
  // The median of each action would be zero. The median total is 120.
  const after = ["focus", "switch", "launch"].map(key => save({
    ...run(120, 20), visible: { ...workload(0), [key]: 120, total: 120 }, idle: 0.1, hiddenIdle: 0.2, private: 50
  }))
  const result = compare(after)
  assert.equal(result.status, 0, result.stderr)
  assert.match(result.stdout, /visible\.total\s+100\.00\s+120\.00/)
  assert.match(result.stdout, /hidden\.total\s+10\.00\s+20\.00/)
  assert.match(result.stdout, /visible\.focus\s+25\.00\s+0\.00/)
  assert.match(result.stdout, /idle\s+0\.00\s+0\.10.*ms\/s/)
  assert.match(result.stdout, /hiddenIdle\s+0\.00\s+0\.20.*ms\/s/)
  assert.match(result.stdout, /private\s+20\.00\s+50\.00.*MiB/)
  assert.equal(compare(after, "--tolerance", "15").status, 1)
})

test("both totals can regress independently, with a 10 ms minimum margin", t => {
  const { save, compare } = fixture(t)
  const after = [save(run()), save(run(121, 21)), save(run(121, 21)), save(run(999))]
  const result = compare(after)
  assert.equal(result.status, 1, result.stderr)
  assert.match(result.stdout, /visible\.total.*REGRESSION/)
  assert.doesNotMatch(result.stdout, /hidden\.total.*REGRESSION/)
  assert.equal(compare(after, "--tolerance", "21").status, 0)
  after[0] = save(run(100, 21))
  assert.match(compare(after, "--tolerance", "21").stdout, /hidden\.total.*REGRESSION/)
})

test("reject mixed docks, repeated runs, incomplete groups and invalid readings", t => {
  const { before, save, compare } = fixture(t)
  const two = [save(run()), save(run())]
  for (const bad of [
    "{", {}, { ...run(), dock: "omarchy-dock" }, { ...run(), idle: false }, { ...run(), private: -1 },
    { ...run(), hidden: {} }, { ...run(), visible: { ...workload(100), total: 90 } },
    JSON.stringify(run()).replace('"idle":0', '"idle":NaN')
  ]) {
    const result = compare([...two, save(bad)])
    assert.equal(result.status, 2, result.stderr)
    assert.doesNotMatch(result.stderr, /Traceback/)
  }
  assert.equal(compare(two).status, 2)
  assert.equal(compare([...two, before[0]]).status, 2)
  assert.equal(compare([...two, save(run())], "--tolerance", "nan").status, 2)
})
