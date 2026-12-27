// Optional benchmark. Use a private database and a single T3 Code window.
import { test } from "node:test"
import assert from "node:assert/strict"
import { execFileSync } from "node:child_process"
import { chmodSync, mkdirSync, readFileSync } from "node:fs"
import { join } from "node:path"
import { setTimeout as delay } from "node:timers/promises"
import { missing, shell } from "./shell.mjs"

const body = `QtObject {
    id: dock
    property var config: ({ agentStatus: true, agentIcons: true })
    property bool displayAwake: true
    property bool sessionLocked: false
    property bool dockShown: true
    property var mappedWindows: [{ address: "0xa", key: "t3code", pid: 4000001, ws: 1 }]
    property var windows: mappedWindows
    property var focusedWindow: null
    signal acted()
  }
  Services.Agents { id: agents; dock: dock }`

test("CPU time for 15 successive T3 Code updates", { skip: missing }, async t => {
  const { DatabaseSync } = await import("node:sqlite")
  let db
  const s = await shell(t, body, ({ home, put }) => {
    chmodSync(put("python3", '#!/bin/sh\necho "$*" >> "$HOME/runs"\nexec /usr/bin/python3 "$@"\n'), 0o755)
    mkdirSync(join(home, ".t3/userdata"), { recursive: true })
    db = new DatabaseSync(join(home, ".t3/userdata/statev2.sqlite"))
    db.exec(`PRAGMA journal_mode=WAL;
      CREATE TABLE orchestration_v2_projection_threads (thread_id TEXT PRIMARY KEY, title TEXT, payload_json TEXT, updated_at INTEGER, archived_at, deleted_at);
      CREATE TABLE orchestration_v2_projection_runs (thread_id TEXT, status TEXT, completed_at, ordinal INTEGER);
      CREATE INDEX latest ON orchestration_v2_projection_runs(thread_id, ordinal DESC);
      CREATE TABLE orchestration_v2_projection_runtime_requests (thread_id, status, kind);
      WITH RECURSIVE n(i) AS (VALUES(1) UNION ALL SELECT i+1 FROM n WHERE i<1000)
        INSERT INTO orchestration_v2_projection_threads SELECT i, 'thread'||i, '{}', i, NULL, NULL FROM n;
      WITH RECURSIVE n(i) AS (VALUES(0) UNION ALL SELECT i+1 FROM n WHERE i<7)
        INSERT INTO orchestration_v2_projection_runs SELECT thread_id, 'completed', 1, i FROM orchestration_v2_projection_threads CROSS JOIN n;`)
  })
  t.after(() => db.close())
  const tick = 1000 / Number(execFileSync("getconf", ["CLK_TCK"]))
  const launches = () => readFileSync(join(s.home, "runs"), "utf8").split("\n").filter(line => line.includes("--t3-only")).length
  function cpu() {
    // utime, stime, cutime and cstime include the reaped readers.
    const stat = readFileSync(`/proc/${s.pid}/stat`, "utf8")
    return stat.slice(stat.lastIndexOf(")") + 2).split(" ").slice(11, 15).reduce((sum, n) => sum + Number(n), 0) * tick
  }
  const title = "agents.t3Scan && agents.t3Scan[0].title"
  const update = db.prepare("UPDATE orchestration_v2_projection_threads SET title=? WHERE thread_id='1000'")
  await s.until(title, "thread1000")
  await delay(2000)
  const before = cpu(), initial = launches()
  for (let i = 1; i <= 15; i++) {
    update.run("title" + i)
    await delay(740)
    assert.equal(await s.run(title), "title" + i)
  }
  await delay(2100)
  assert.equal(readFileSync(`/proc/${s.pid}/task/${s.pid}/children`, "utf8").trim(), "")
  t.diagnostic(`${cpu() - before} ms CPU (${tick} ms ticks), ${launches() - initial} reader launches`)
})
