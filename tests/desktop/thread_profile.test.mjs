import { test } from "node:test"
import assert from "node:assert/strict"
import { spawnSync } from "node:child_process"
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { fileURLToPath } from "node:url"

const here = fileURLToPath(new URL(".", import.meta.url))

function sample(t, before, after, ms) {
  const dir = mkdtempSync(join(tmpdir(), "dockside-threads-"))
  t.after(() => rmSync(dir, { recursive: true, force: true }))
  for (const [side, tasks] of Object.entries({ before, after })) {
    for (const [id, name, cpu, waits, start = 1] of tasks) {
      const path = join(dir, side, String(id))
      mkdirSync(path, { recursive: true })
      const stat = [id, `(${name})`, "S", ...Array(18).fill(0), start, 0]
      writeFileSync(join(path, "stat"), stat.join(" ") + "\n")
      if (cpu !== null) writeFileSync(join(path, "schedstat"), `${cpu} 0 0\n`)
      if (waits !== null) writeFileSync(join(path, "status"),
        `voluntary_ctxt_switches:\t${waits}\nnonvoluntary_ctxt_switches:\t130\n`)
    }
  }
  const cmd = `import json, sys
from thread_profile import profile, snapshot
before, after, ms = sys.argv[1:]
print(json.dumps(profile(snapshot(before, 10), snapshot(after, 10), float(ms))))`
  const result = spawnSync("python3", ["-B", "-c", cmd, join(dir, "before"), join(dir, "after"), String(ms)],
    { cwd: here, encoding: "utf8", timeout: 5000 })
  assert.equal(result.status, 0, result.stderr)
  return JSON.parse(result.stdout)
}

test("shell threads share a name bucket, keep idle zeros and exclude exited workers", t => {
  const data = sample(t, [
    [10, "quickshell", 500, 1], [11, "QSGRenderThread", 0, 8], [12, "job (pool)", 50, 32],
    [13, "job (pool)", 100, 7], [14, "idle", 100, 0], [15, "gone", 300, 0]
  ], [
    [10, "quickshell", 500500, 3], [11, "QSGRenderThread", 1250000, 14], [12, "job (pool)", 250050, 33],
    [13, "job (pool)", 750100, 10], [14, "idle", 100, 0], [16, "new", 2000, 2]
  ], 3)
  assert.deepEqual(data.threads, { GUI: .5, QSGRenderThread: 1.25, "job (pool)": 1, idle: 0 })
  assert.deepEqual(data.threadSwitches, { GUI: 2, QSGRenderThread: 6, "job (pool)": 4, idle: 0 })
  assert.equal(data.switches, 12)
  assert.equal(data.unattributed, .25)
})

test("a replaced or renamed thread cannot donate counters to its predecessor", t => {
  const data = sample(t, [[20, "worker", 50, 2, 1], [21, "old", 1, 1]],
    [[20, "worker", 500000, 4, 2], [21, "new", 600000, 2]], 1)
  assert.deepEqual(data.threads, {})
  assert.equal(data.switches, null)
  assert.equal(data.unattributed, 1)
})

test("missing, invalid and regressing counters are independent of usable readings", t => {
  const data = sample(t, [
    [10, "main", 0, 1], [12, "worker", null, 2], [13, "invalid", -1, 1], [14, "reset", 1000, 7]
  ], [
    [10, "main", 1000000, null], [12, "worker", 1000, 6], [13, "invalid", 0, "bad"], [14, "reset", 0, 1]
  ], .99)
  assert.deepEqual(data.threads, { GUI: 1 })
  assert.deepEqual(data.threadSwitches, { worker: 4 })
  assert.equal(data.switches, 4)
  assert.equal(data.unattributed, 0)
})
