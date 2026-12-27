import { test } from "node:test"
import assert from "node:assert/strict"
import { chmodSync, existsSync, mkdirSync, readFileSync } from "node:fs"
import { join } from "node:path"
import { missing, shell } from "./shell.mjs"

// The badges with a stand-in for the dock: one window of T3 Code, one terminal.
const body = `property var acts: []
  QtObject {
    id: dock
    property var config: ({ agentStatus: true, agentIcons: true })
    property bool displayAwake: true
    property bool sessionLocked: false
    property bool dockShown: true
    property int activeWs: 1
    property var t3: ({ address: "0xa", key: "t3code", pid: 4000001, ws: 1, title: "T3", toplevel: null })
    property var term: ({ address: "0xb", key: "foot", pid: ${process.pid}, ws: 1, title: "Shell", toplevel: null })
    property var mappedWindows: [t3, term]
    property var windows: mappedWindows
    readonly property var focusedWindow: windows.find(w => w.focused) || null
    signal acted()
    function focusWindow(w) { root.acts = root.acts.concat([w.address]) }
    function entry(key) { return key === "foot" ? { categories: ["TerminalEmulator"] } : null }
  }
  Services.Agents { id: agents; dock: dock }`

// Count full scans separately from the probes that can hand off to them.
function count({ home, put }) {
  chmodSync(put("python3", '#!/bin/sh\necho "$*" >> "$HOME/runs"\nexec /usr/bin/python3 "$@"\n'), 0o755)
  if (existsSync("/usr/bin/perl"))
    chmodSync(put("perl", '#!/bin/sh\necho probe >> "$HOME/runs"\nexec /usr/bin/perl "$@"\n'), 0o755)
  return which => {
    if (!existsSync(join(home, "runs"))) return 0
    const lines = readFileSync(join(home, "runs"), "utf8").trim().split("\n")
    return lines.filter(l => l && (l === "probe" ? "probe" : l.includes("--t3-only") ? "t3" : "windows") === which).length
  }
}

async function reach(check, what) {
  for (let i = 0; i < 120 && !check(); i++) await new Promise(done => setTimeout(done, 50))
  assert.ok(check(), what)
}

for (const mode of ["wal", "delete"]) {
  test(`T3 Code's threads are read when its database changes, not in between (${mode})`, { skip: missing }, async t => {
    const { DatabaseSync } = await import("node:sqlite").catch(() => ({}))
    if (!DatabaseSync) return t.skip("requires node:sqlite")
    let db, runs
    const s = await shell(t, body, ({ home, put }) => {
      runs = count({ home, put })
      mkdirSync(join(home, ".t3/userdata"), { recursive: true })
      db = new DatabaseSync(join(home, ".t3/userdata/statev2.sqlite"))
      db.exec(`PRAGMA journal_mode=${mode};
        CREATE TABLE orchestration_v2_projection_threads (thread_id, title, payload_json, updated_at, archived_at, deleted_at);
        CREATE TABLE orchestration_v2_projection_runs (run_id, thread_id, status, completed_at, ordinal);
        CREATE TABLE orchestration_v2_projection_runtime_requests (thread_id, status, kind);
        INSERT INTO orchestration_v2_projection_threads VALUES ('test', 'before', '{}', 1, NULL, NULL);`)
      if (mode === "wal") db.exec("CREATE INDEX latest ON orchestration_v2_projection_runs(thread_id, ordinal DESC)")
    })
    t.after(() => db.close())
    const title = "agents.t3Scan && agents.t3Scan[0].title"
    await s.until(title, "before")
    // Reading it must not look like a change.
    await new Promise(done => setTimeout(done, 1500))
    assert.equal(runs("t3"), 1)
    db.exec("UPDATE orchestration_v2_projection_threads SET title='after'")
    await s.until(title, "after")
    // A stream of commits reuses the reader, but each answer sees fresh
    // data. The change while hidden must cancel the outstanding reader.
    const started = runs("t3")
    assert.equal(started, 2, "a quiet database should let the first reader exit")
    db.exec("UPDATE orchestration_v2_projection_threads SET title='next'")
    await s.until(title, "next")
    assert.equal(runs("t3"), started)
    // Not while the dock is hidden, and at once when it is back.
    const before = runs("t3")
    await s.run("dock.dockShown = false")
    db.exec("UPDATE orchestration_v2_projection_threads SET title='later'")
    await new Promise(done => setTimeout(done, 1200))
    assert.deepEqual([runs("t3"), await s.run(title)], [before, "next"])
    await s.run("dock.dockShown = true")
    await s.until(title, "later")
    // The session can lock with the monitor still lit. A pending menu
    // action and any further lookups have to stop.
    await s.run("agents.pendingAgentAction = {}, dock.sessionLocked = true")
    await s.until("[agents.pendingAgentAction, agents.wantT3, agents.procScanArgs]", [null, false, ""])
    const locked = runs("t3")
    db.exec("UPDATE orchestration_v2_projection_threads SET title='on return'")
    await new Promise(done => setTimeout(done, 900))
    assert.equal(runs("t3"), locked)
    await s.run("dock.sessionLocked = false")
    await s.until(title, "on return")
    // Closing T3 Code also drops its menu if the dock is already hidden.
    await s.run("dock.dockShown = false")
    await s.run("dock.mappedWindows = [dock.term]")
    await s.until("[agents.t3Scan, agents.wantT3]", [null, false])
    assert.doesNotMatch(s.log(), /Binding loop detected/)
  })
}

test("the T3 reader recovers if a query exits without a reply", { skip: missing }, async t => {
  const s = await shell(t, body, ({ put }) => {
    chmodSync(put("python3", `#!/bin/sh
case " $* " in
  *" --t3-only "*)
    if [ ! -f "$HOME/failed" ]; then touch "$HOME/failed"; exit 1; fi
    echo '[{"title":"retried"}]' ;;
  *) exec /usr/bin/python3 "$@" ;;
esac
`), 0o755)
  })
  await s.until("agents.t3Scan && agents.t3Scan[0].title", "retried")
})

test("hook badges survive unrelated window churn and follow changes in PID ownership", { skip: missing }, async t => {
  const s = await shell(t, body)
  await s.run(`agents.reportAgent("one", "waiting", "${process.pid}")`)
  await s.until('agents.agentInfo["0xb"]?.state', "waiting")
  await s.run('root.acts = [agents.agentInfo], dock.mappedWindows = [dock.term, { pid: 4000007, address: "0xc", key: "foot" }]')
  assert.equal(await s.run("agents.agentInfo === root.acts[0]"), true)
  await s.run('dock.mappedWindows = [dock.term, Object.assign({}, dock.term, { address: "0xc" })]')
  assert.deepEqual(await s.run("Object.keys(agents.agentInfo)"), [])
  await s.run("dock.mappedWindows = [dock.mappedWindows[1]]")
  assert.deepEqual(await s.run('[Object.keys(agents.agentInfo), agents.agentInfo["0xc"].state]'), [["0xc"], "waiting"])
  await s.run(`agents.reportAgent("one", "end", "${process.pid}")`)
  assert.deepEqual(await s.run("Object.keys(agents.agentInfo)"), [])
})

test("a report by an agent's hook marks its window until it is seen or gone", { skip: missing }, async t => {
  const s = await shell(t, body)
  const state = `agents.agentState([dock.term])`
  await s.run(`agents.reportAgent("one", "working", "${process.pid}")`)
  assert.equal(await s.run(state), "working")
  await s.run(`agents.reportAgent("one", "waiting", "${process.pid}")`)
  assert.equal(await s.run(state), "waiting")
  // Turned off, it is forgotten.
  await s.run(`dock.config = { agentStatus: false, agentIcons: true }`)
  assert.equal(await s.run(state), "")
  await s.run(`dock.config = { agentStatus: true, agentIcons: true }`)
  assert.equal(await s.run(state), "")
  // What makes no sense is ignored.
  for (const args of [`"one", "sleeping", "${process.pid}"`, `"one", "working", "x"`, `"one", "working", ""`]) {
    await s.run(`agents.reportAgent(${args})`)
    assert.equal(await s.run(state), "", args)
  }
  await s.run(`agents.reportAgent("one", "working", "${process.pid}"), agents.reportAgent("one", "end", "${process.pid}")`)
  assert.equal(await s.run(state), "")
  // Its process is gone without a word.
  await s.run(`agents.reportAgent("two", "working", "4000009,${process.pid}")`)
  assert.equal(await s.run(state), "working")
  await s.run(`agents.checkAgents()`)
  await s.until("Object.keys(agents.reports).length", 0)
  // Not looked into while the dock is hidden, even if the display wakes, but as soon as it is out.
  await s.run("dock.dockShown = false")
  await s.run(`agents.reportAgent("two", "working", "4000009,${process.pid}")`)
  await s.run("dock.displayAwake = false, dock.displayAwake = true")
  await new Promise(done => setTimeout(done, 700))
  assert.equal(await s.run("Object.keys(agents.reports).length"), 1)
  await s.run("dock.dockShown = true")
  await s.until("Object.keys(agents.reports).length", 0)

  // Focus may stay put while the lock covers the terminal. A completion
  // waits until the user can see it, even without another focus event.
  await s.run("dock.mappedWindows = [Object.assign({}, dock.term, { focused: true })], dock.sessionLocked = true")
  await s.run(`agents.reportAgent("three", "done", "${process.pid}")`)
  assert.equal(await s.run("Object.keys(agents.reports).length"), 1)
  await s.run("dock.sessionLocked = false")
  await s.until("Object.keys(agents.reports).length", 0)

  // The outer terminal has focus, but the nearest parent is still unknown.
  await s.run("dock.mappedWindows = [dock.windows[0], {address:'0xc', key:'foot', pid:0}]")
  await s.run(`agents.reportAgent("four", "done", "4000002,${process.pid}")`)
  await s.run("dock.mappedWindows = dock.windows.slice()")
  assert.equal(await s.run("Object.keys(agents.reports).length"), 1)
  await s.run("dock.mappedWindows = [dock.windows[0], {address:'0xc', key:'foot', pid:4000002}]")
  assert.equal(await s.run("agents.agentState([dock.windows[1]])"), "done")
})

test("a hidden dock acknowledges completions and cancels pending actions when focus changes", { skip: missing }, async t => {
  const s = await shell(t, body)
  const focus = "dock.mappedWindows = [Object.assign({}, dock.term, { focused: true, toplevel: 1 })]"
  const done = `agents.reportAgent("hidden", "done", "${process.pid}")`
  const reports = "Object.keys(agents.reports)"
  await s.run("dock.dockShown = false")
  // The first report can arrive with the right terminal already in front.
  await s.run(focus)
  assert.equal(await s.run("agents.processes"), null)
  await s.run(done)
  assert.deepEqual(await s.run(reports), [])
  await s.run("dock.mappedWindows = [dock.term]")
  await s.run(done)
  assert.deepEqual(await s.run(reports), ["hidden"])
  assert.equal(await s.run(`agents.procOwners[${process.pid}].address`), "0xb")
  await s.run(focus)
  assert.deepEqual(await s.run(reports), [])
  assert.equal(await s.run("agents.processes"), null)
  assert.equal(await s.run("agents.focusedKey"), "")

  // A pending menu action needs the original handle even with no reports.
  for (const change of ["dock.acted()", "dock.activeWs++", "dock.mappedWindows = [dock.term]"]) {
    await s.run("agents.pendingAgentAction = { focus: dock.focusedWindow.toplevel }")
    await s.run("dock.mappedWindows = dock.mappedWindows.slice()")
    assert.equal(await s.run("agents.pendingAgentAction.focus"), 1)
    await s.run(change)
    assert.equal(await s.run("agents.pendingAgentAction"), null)
  }
  assert.doesNotMatch(s.log(), /Binding loop detected/)
})

test("closing the last badged terminal while hidden clears its ownership without scanning", { skip: missing }, async t => {
  let runs
  const s = await shell(t, body, files => { runs = count(files) })
  await s.until("agents._lastProcJson.length > 0", true)
  const before = runs("windows")
  const probes = runs("probe")
  await s.run(`agents.procScan = {
    procs: { ${process.pid}: "codex" }, owners: { ${process.pid}: dock.term },
    trees: { ${process.pid}: { children: [], boundaries: [] } }, herdr: {}, sessions: {}, stale: {}
  }`)
  assert.equal(await s.run("agents.agentSummary([dock.term]).agent"), "codex")
  await s.run("dock.dockShown = false")
  await s.run("dock.mappedWindows = [dock.t3]")
  assert.deepEqual(await s.run("[agents.hasData, agents.agentSummary([dock.term]).agent, Object.keys(agents.procScan.owners)]"), [false, "", []])
  assert.equal(runs("windows"), before)
  assert.equal(runs("probe"), probes)
  assert.doesNotMatch(s.log(), /Binding loop detected/)
})

test("scan workers release their window and report snapshots on completion and cancellation", { skip: missing }, async t => {
  const s = await shell(t, body)
  const held = `(() => {
    const workers = Array.from(agents.data)
    return [!!workers.find(w => w && "owners" in w).owners, !!workers.find(w => w && "checked" in w).checked]
  })()`
  await s.until("agents._lastProcJson.length > 0")
  await s.run(`agents.reportAgent("alive", "working", "${process.pid}")`)
  assert.deepEqual(await s.run(`agents.runProcScan(), agents.checkAgents(), ${held}`), [true, true])
  await s.until(held, [false, false])
  // Cancel before either queued process can publish.
  assert.deepEqual(await s.run(`agents.runProcScan(), agents.checkAgents(), dock.dockShown = false, ${held}`), [false, false])
  assert.equal(await s.run("agents.reports.alive.state"), "working")
})

test("an unresolved client leaves owners in place while T3 detection follows the app ID", { skip: missing }, async t => {
  const s = await shell(t, body)
  await s.run("dock.mappedWindows = [dock.term]")
  await s.run("root.acts = [agents.procOwners], 0")
  for (const key of ["other", "T3Code", ""]) {
    const client = key ? `, { key: "${key}", address: "0xc", pid: 0 }` : ""
    await s.run(`dock.mappedWindows = [dock.term${client}]`)
    assert.deepEqual(await s.run("[agents.procOwners === root.acts[0], agents.wantT3]"), [true, key === "T3Code"])
  }
  await s.run(`dock.mappedWindows = [dock.term, { key: "other", address: "0xc", pid: ${process.pid} }]`)
  assert.equal(await s.run(`agents.procOwners[${process.pid}]`), null)
  assert.doesNotMatch(s.log(), /Binding loop detected/)
})

test("a short-lived window leaves an unchanged process tree alone", { skip: missing }, async t => {
  let runs
  const s = await shell(t, body, files => { runs = count(files) })
  await s.until("agents._lastProcJson.length > 0", true)
  const before = runs("windows")
  const probes = runs("probe")
  const add = 'dock.mappedWindows = [dock.t3, dock.term, { address: "0xc", key: "foot", pid: 4000032, ws: 1 }]'
  await s.run("agents._procAt = 0, agents._procIdleStep = 3")
  await s.run(add)
  await new Promise(done => setTimeout(done, 100))
  await s.run("dock.mappedWindows = [dock.t3, dock.term]")
  await new Promise(done => setTimeout(done, 850))
  assert.equal(runs("windows"), before)
  assert.equal(runs("probe"), probes)
  assert.equal(await s.run("agents.procScanInterval"), 30000)
  await s.run(add)
  await reach(() => runs("windows") > before, "a lasting window still needs a scan")
  await s.until("agents.poll", false)
  await s.run("dock.dockShown = false")
  const hidden = runs("windows")
  await s.run("dock.dockShown = true")
  await reach(() => runs("windows") > hidden, "check the same roots after a reveal")
})

test("idle checks follow new window roots up to the full scanner's limit", { skip: missing || !existsSync("/usr/bin/perl") }, async t => {
  let runs
  const s = await shell(t, body, files => { runs = count(files) })
  await s.until("agents._lastProcJson.length > 0")
  const first = runs("windows")
  const limit = await s.run("JSON.parse(agents._lastProcJson).idleCheck.maxRoots")
  assert.ok(limit >= 2)
  // Both test processes are real, readable non-hosts. The T3 boundary is skipped.
  await s.run(`agents._procAt = 0, agents._procIdleStep = 3, dock.mappedWindows =
    [dock.t3, dock.term, { address: "0xc", key: "app", pid: ${s.pid}, ws: 1 }]`)
  await reach(() => runs("probe") === 1, "new roots should get a fresh probe")
  await s.until("agents.procScanInterval", 5000)
  await s.run("agents.runProcScan()")
  await s.until("agents.procScanInterval", 10000)
  assert.equal(runs("windows"), first)
  assert.equal(runs("probe"), 2)
  await s.run(`agents._procAt = 0, dock.mappedWindows = Array.from({ length: ${limit + 1} },
    (_, i) => ({ address: "0x" + i, key: "app", pid: 4001000 + i, ws: 1 }))`)
  await reach(() => runs("windows") > first, "oversized root lists must go straight to the full scanner")
  assert.equal(runs("probe"), 2)
})

test("a failed idle check retries the full scanner directly", { skip: missing || !existsSync("/usr/bin/perl") }, async t => {
  let runs
  const s = await shell(t, body, files => {
    runs = count(files)
    chmodSync(files.put("perl", '#!/bin/sh\ntouch "$HOME/checked"\nexit 1\n'), 0o755)
  })
  await s.until("agents._lastProcJson.length > 0")
  const before = runs("windows")
  await s.run("agents.runProcScan()")
  await reach(() => existsSync(join(s.home, "checked")), "no idle check")
  await reach(() => runs("windows") > before, "no fallback scan")
  await s.until("agents._procIdleStep", 1)
})

test("terminals are looked into less and less often, and not while the dock is hidden", { skip: missing }, async t => {
  let runs
  const s = await shell(t, body, files => { runs = count(files) })
  await s.run("dock.mappedWindows = [Object.assign({}, dock.term, { focused: true })]")
  await s.until("[agents.canStartAgent, agents.poll]", [true, true])
  await reach(() => runs("windows"), "never looked into")
  await s.until("agents.procScanInterval", 5000)
  await s.until("agents._lastProcJson.length > 0")
  const first = runs("windows")
  // The same answer again and again: 5, 10, 20, then 30 seconds.
  for (const [step, wait] of [[1, 10000], [2, 20000], [3, 30000], [3, 30000]]) {
    await s.run("agents.runProcScan()")
    await s.until("[agents._procIdleStep, agents.procScanInterval]", [step, wait])
  }
  if (existsSync("/usr/bin/perl"))
    assert.equal(runs("windows"), first, "confirm idle roots without launching Python again")
  await s.run("dock.dockShown = false")
  const before = runs("windows")
  const probes = runs("probe")
  await s.run("agents.runProcScan(), agents.scanSoon(0)")
  await new Promise(done => setTimeout(done, 700))
  assert.equal(runs("windows"), before)
  assert.equal(runs("probe"), probes)
  assert.equal(await s.run("agents.seen"), false)
  await s.run("dock.dockShown = true")
  await reach(() => runs("windows") > before || runs("probe") > probes, "not looked into again")
  if (existsSync("/usr/bin/perl")) {
    await s.until("agents.procScanInterval >= 10000")
    assert.equal(runs("windows"), before, "an idle reveal needs only a fresh probe")
  }
  // The generic pinned terminal launcher has no TerminalEmulator category.
  await s.run(`dock.mappedWindows = [Object.assign({}, dock.term, { focused: true, key: "omarchy-terminal" })]`)
  assert.equal(await s.run("agents.canStartAgent"), true)
})
