import { test } from "node:test"
import assert from "node:assert/strict"
import { mkdirSync } from "node:fs"
import { join } from "node:path"
import { missing, shell } from "./shell.mjs"

// The badges with a stand-in for the dock: one window of T3 Code, one terminal.
const body = `property var acts: []
  QtObject {
    id: dock
    property var config: ({ agentStatus: true, agentIcons: true })
    property bool displayAwake: true
    property int activeWs: 1
    property var t3: ({ address: "0xa", key: "t3code", pid: 4000001, ws: 1, title: "T3", toplevel: null })
    property var term: ({ address: "0xb", key: "foot", pid: ${process.pid}, ws: 1, title: "Shell", toplevel: null })
    property var mappedWindows: [t3, term]
    property var windows: mappedWindows
    signal acted()
    function focusWindow(w) { root.acts = root.acts.concat([w.address]) }
    function entry(key) { return null }
  }
  Services.Agents { id: agents; dock: dock }`

for (const mode of ["wal", "delete"]) {
  test(`T3 Code's threads are read when its database changes, not in between (${mode})`, { skip: missing }, async t => {
    const { DatabaseSync } = await import("node:sqlite").catch(() => ({}))
    if (!DatabaseSync) return t.skip("requires node:sqlite")
    let db
    const s = await shell(t, `property int reads: 0
  ${body}
  Connections { target: agents; function onT3ScanChanged() { root.reads++ } }`, ({ home }) => {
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
    assert.equal(await s.run("root.reads"), 1)
    db.exec("UPDATE orchestration_v2_projection_threads SET title='after'")
    await s.until(title, "after")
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
})
