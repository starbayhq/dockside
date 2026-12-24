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
    property bool dockShown: true
    property int activeWs: 1
    property var t3: ({ address: "0xa", key: "t3code", pid: 4000001, ws: 1, title: "T3", toplevel: null })
    property var term: ({ address: "0xb", key: "foot", pid: ${process.pid}, ws: 1, title: "Shell", toplevel: null })
    property var mappedWindows: [t3, term]
    property var windows: mappedWindows
    signal acted()
    function focusWindow(w) { root.acts = root.acts.concat([w.address]) }
    function entry(key) { return key === "foot" ? { categories: ["TerminalEmulator"] } : null }
  }
  Services.Agents { id: agents; dock: dock }`

// Writes down each run of scripts/agents.py.
function count({ home, put }) {
  chmodSync(put("python3", '#!/bin/sh\necho "$*" >> "$HOME/runs"\nexec /usr/bin/python3 "$@"\n'), 0o755)
  return which => existsSync(join(home, "runs")) ? readFileSync(join(home, "runs"), "utf8").split("\n").filter(l => l && l.includes("--t3-only") === (which === "t3")).length : 0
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
    })
    t.after(() => db.close())
    const title = "agents.t3Scan && agents.t3Scan[0].title"
    await s.until(title, "before")
    // Reading it must not look like a change.
    await new Promise(done => setTimeout(done, 1500))
    assert.equal(runs("t3"), 1)
    db.exec("UPDATE orchestration_v2_projection_threads SET title='after'")
    await s.until(title, "after")
    // Not while the dock is hidden, and at once when it is back.
    const before = runs("t3")
    await s.run("dock.dockShown = false")
    db.exec("UPDATE orchestration_v2_projection_threads SET title='later'")
    await new Promise(done => setTimeout(done, 1200))
    assert.deepEqual([runs("t3"), await s.run(title)], [before, "after"])
    await s.run("dock.dockShown = true")
    await s.until(title, "later")
    // T3 Code is closed: nothing to read, nothing kept.
    await s.run("dock.mappedWindows = [dock.term]")
    await s.until("[agents.t3Scan, agents.wantT3]", [null, false])
  })
}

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
})

test("terminals are looked into less and less often, and not while the dock is hidden", { skip: missing }, async t => {
  let runs
  const s = await shell(t, body, files => { runs = count(files) })
  await s.run("dock.mappedWindows = [Object.assign({}, dock.term, { focused: true })]")
  await s.until("[agents.canStartAgent, agents.poll]", [true, true])
  await reach(() => runs("windows"), "never looked into")
  await s.until("agents.procScanInterval", 5000)
  // The same answer again and again: 5, 10, 20, then 30 seconds.
  for (const [step, wait] of [[1, 10000], [2, 20000], [3, 30000], [3, 30000]]) {
    await s.run("agents.runProcScan()")
    await s.until("[agents._procIdleStep, agents.procScanInterval]", [step, wait])
  }
  await s.run("dock.dockShown = false")
  const before = runs("windows")
  await s.run("agents.runProcScan(), agents.scanSoon(0)")
  await new Promise(done => setTimeout(done, 700))
  assert.equal(runs("windows"), before)
  assert.equal(await s.run("agents.seen"), false)
  await s.run("dock.dockShown = true")
  await reach(() => runs("windows") > before, "not looked into again")
})
