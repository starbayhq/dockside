import { test } from "node:test"
import assert from "node:assert/strict"
import { spawnSync } from "node:child_process"
import { mkdtempSync, rmSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { fileURLToPath } from "node:url"

const here = fileURLToPath(new URL(".", import.meta.url))

function fixture(t) {
  const dir = mkdtempSync(join(tmpdir(), "dockside-retention-"))
  t.after(() => rmSync(dir, { recursive: true, force: true }))
  return dir
}

function report(passes = 3) {
  const samples = Array.from({ length: passes * 4 }, (_, i) => ({
    warmMiB: 90, privateMiB: 80 + i % 4, anonymousMiB: 42, qmlMiB: 5,
    graphicsMiB: 32, liveBytes: 2400000, descriptors: 53, threads: 23
  }))
  return { dock: "dockside", perPass: 4, passes, samples }
}

function check(t, data) {
  const path = join(fixture(t), "retention.json")
  writeFileSync(path, JSON.stringify(data))
  return spawnSync("python3", ["-B", "retention.py", path], { cwd: here, encoding: "utf8", timeout: 5000 })
}

test("cache fill, a single spike and a larger open popup don't count as retained memory", t => {
  const data = report()
  for (const [i, row] of data.samples.entries()) {
    row.warmMiB += 3 * i
    row.graphicsMiB = row.qmlMiB = null
    if (i < 4) row.privateMiB -= 20
    if (i >= 8) row.liveBytes += 2048
  }
  data.samples.at(-1).privateMiB += 100
  const result = check(t, data)
  assert.equal(result.status, 0, result.stderr)
  assert.match(result.stdout, /graphicsMiB +unavailable/)
  assert.match(result.stdout, /qmlMiB +unavailable/)
})

test("three matched increases catch retained items, buffers and workers separately", t => {
  const data = report()
  for (const row of data.samples.slice(-3)) {
    row.liveBytes += 25344
    row.graphicsMiB += 20
    row.descriptors += 4
    row.threads += 4
  }
  const result = check(t, data)
  assert.equal(result.status, 1, result.stderr)
  for (const key of ["liveBytes", "graphicsMiB", "descriptors", "threads"])
    assert.match(result.stdout, new RegExp(key + ".*REGRESSION"))
  assert.doesNotMatch(result.stdout, /privateMiB.*REGRESSION/)
})

test("the long run distinguishes a plateau from continued anonymous and QML growth", t => {
  const data = report(6)
  for (const [i, row] of data.samples.entries()) {
    row.privateMiB += i >= 8 ? 10 : 0
    row.anonymousMiB += i * 0.5
    row.qmlMiB += i * 0.1
  }
  const result = check(t, data)
  assert.equal(result.status, 1, result.stderr)
  assert.doesNotMatch(result.stdout, /privateMiB.*REGRESSION/)
  assert.match(result.stdout, /anonymousMiB.*REGRESSION/)
  assert.match(result.stdout, /qmlMiB.*REGRESSION/)
})

test("truncated reports, partial counter support and invalid samples fail validation", t => {
  const data = report()
  for (const [key, value] of [["graphicsMiB", null], ["liveBytes", -1], ["descriptors", 2.5], ["privateMiB", false]]) {
    const copy = structuredClone(data)
    copy.samples[4][key] = value
    assert.equal(check(t, copy).status, 2)
  }
  data.samples.pop()
  assert.equal(check(t, data).status, 2)
})

test("anonymous memory and named Qt heap pages can overlap the private total", t => {
  const path = join(fixture(t), "smaps")
  writeFileSync(path, [
    "1000-2000 rw-p 00000000 00:01 1 /memfd:JSGCHeap:QtQml (deleted)",
    "Private_Dirty: 512 kB", "Private_Clean: 512 kB", "Anonymous: 512 kB",
    "2000-3000 rw-p 00000000 00:00 0 [heap]",
    "Private_Dirty: 1024 kB", "Shared_Dirty: 512 kB", "Anonymous: 1024 kB"
  ].join("\n"))
  const cmd = "from retention import process_memory; import sys, json; print(json.dumps(process_memory(sys.argv[1])))"
  const result = spawnSync("python3", ["-B", "-c", cmd, path], { cwd: here, encoding: "utf8", timeout: 5000 })
  assert.equal(result.status, 0, result.stderr)
  assert.deepEqual(JSON.parse(result.stdout), [2, 1.5, 1])
})

test("DRM counts resident memory once per device and client, across all its regions", t => {
  const dir = fixture(t)
  const info = "drm-client-id: 12\ndrm-pdev: 0000:00:02.0\ndrm-total-vram: 100 MiB\ndrm-resident-vram: 2 MiB\ndrm-resident-gtt: 512 KiB\n"
  writeFileSync(join(dir, "3"), info)
  writeFileSync(join(dir, "4"), info)
  writeFileSync(join(dir, "5"), info.replace("02.0", "03.0"))
  writeFileSync(join(dir, "6"), "drm-client-id: 13\ndrm-resident-memory: 1048576\n")
  const cmd = "from retention import graphics_memory; import sys; print(graphics_memory(sys.argv[1]))"
  const result = spawnSync("python3", ["-B", "-c", cmd, dir], { cwd: here, encoding: "utf8", timeout: 5000 })
  assert.equal(result.status, 0, result.stderr)
  assert.equal(Number(result.stdout), 6)
})
