// scripts/copy-into.sh: files dropped into a folder on the dock.
import { test } from "node:test"
import assert from "node:assert/strict"
import { execFile, execFileSync, spawnSync } from "node:child_process"
import { chmodSync, existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, readlinkSync, rmSync, statSync, symlinkSync,
  writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { fileURLToPath } from "node:url"
import { promisify } from "node:util"

const copy = fileURLToPath(new URL("../../scripts/copy-into.sh", import.meta.url))

function fixture(t) {
  const dir = mkdtempSync(join(tmpdir(), "dockside-copy-"))
  t.after(() => rmSync(dir, { recursive: true, force: true }))
  const dest = join(dir, "target folder")
  mkdirSync(dest)
  return { dir, dest }
}

test("folder drops never clobber files, merge directories or follow a destination link", t => {
  const { dir, dest } = fixture(t)
  const file = join(dir, "name.txt"), folder = join(dir, "folder"), dot = join(dir, ".config")
  writeFileSync(file, "new")
  writeFileSync(dot, "hidden")
  mkdirSync(folder)
  writeFileSync(join(folder, "child"), "new child")
  writeFileSync(join(dest, "name.txt"), "old")
  symlinkSync("absent", join(dest, "name 2.txt"))
  mkdirSync(join(dest, "folder"))
  writeFileSync(join(dest, "folder", "child"), "old child")
  symlinkSync("folder", join(dest, ".config"))
  execFileSync("bash", [copy, dest, file, folder + "/", dot, join(dest, "name.txt")])
  assert.equal(readFileSync(join(dest, "name.txt"), "utf8"), "old")
  assert.equal(readlinkSync(join(dest, "name 2.txt")), "absent")
  assert.equal(readFileSync(join(dest, "name 3.txt"), "utf8"), "new")
  assert.equal(readFileSync(join(dest, "folder", "child"), "utf8"), "old child")
  assert.equal(readFileSync(join(dest, "folder 2", "child"), "utf8"), "new child")
  assert.equal(readlinkSync(join(dest, ".config")), "folder")
  assert.equal(readFileSync(join(dest, ".config 2"), "utf8"), "hidden")
  assert.ok(!readdirSync(dest).some(f => f.startsWith(".dockside-") || f === "absent" || f === "name 4.txt"))
})

test("concurrent folder drops publish each source under a separate name", async t => {
  const { dir, dest } = fixture(t)
  const sources = ["left", "right"].map(name => {
    mkdirSync(join(dir, name))
    const path = join(dir, name, "same.txt")
    writeFileSync(path, name)
    return path
  })
  await Promise.all(sources.map(source => promisify(execFile)("bash", [copy, dest, source])))
  assert.deepEqual(readdirSync(dest).sort(), ["same 2.txt", "same.txt"])
  assert.deepEqual(readdirSync(dest).map(file => readFileSync(join(dest, file), "utf8")).sort(), ["left", "right"])
})

test("failed copies publish no partial folder and leave no staging files", t => {
  const { dir, dest } = fixture(t)
  const result = spawnSync("bash", [copy, dest, dir], { timeout: 5000 })
  assert.ifError(result.error)
  assert.notEqual(result.status, 0)
  assert.deepEqual(readdirSync(dest), [])
})

test("copy numbers full-length names by byte count without splitting UTF-8 or losing the extension", t => {
  const { dir, dest } = fixture(t)
  const limit = Number(execFileSync("getconf", ["NAME_MAX", dest], { encoding: "utf8" }))
  const prefix = "a".repeat(limit - 8)
  const name = prefix + "📂.txt", folder = "b".repeat(limit)
  const file = join(dir, name)
  writeFileSync(file, "new")
  writeFileSync(join(dest, name), "old")
  mkdirSync(join(dir, folder))
  mkdirSync(join(dest, folder))
  for (let n = 2; n < 10; n++) writeFileSync(join(dest, folder.slice(2) + " " + n), "taken")
  writeFileSync(join(dir, folder, "child"), "child")
  execFileSync("/bin/bash", [copy, dest, file, file, join(dir, folder)], {
    env: { HOME: dir, PATH: "/usr/bin", LC_ALL: "C" }, timeout: 5000
  })
  assert.equal(readFileSync(join(dest, name), "utf8"), "old")
  for (const n of [2, 3]) assert.equal(readFileSync(join(dest, prefix + " " + n + ".txt"), "utf8"), "new")
  assert.equal(readFileSync(join(dest, folder.slice(3) + " 10", "child"), "utf8"), "child")
  assert.equal(readdirSync(dest).length, 13)
})

test("copy fails if the destination is replaced before publication", t => {
  const { dir, dest } = fixture(t), file = join(dir, "note")
  writeFileSync(file, "data")
  writeFileSync(join(dir, "cp"), '#!/bin/bash\nset -e\n/usr/bin/cp "$@"\nmv "target folder" old\nmkdir "target folder"\n', {mode: 0o700})
  const result = spawnSync("/bin/bash", [copy, dest, file], {
    cwd: dir, env: { HOME: dir, PATH: dir + ":/usr/bin" }, timeout: 5000
  })
  assert.equal(result.status, 1)
  assert.deepEqual(readdirSync(dest), [])
  assert.deepEqual(readdirSync(join(dir, "old")), [])
})

test("a failed copy cleans a read-only partial directory without changing the source", t => {
  let src
  t.after(() => { if (src && existsSync(src)) chmodSync(src, 0o755) })
  const { dir, dest } = fixture(t)
  src = join(dir, "source")
  mkdirSync(src)
  writeFileSync(join(src, "note"), "data")
  chmodSync(src, 0o555)
  // Reproduce cp failing after successfully copying a read-only subtree,
  // even when the test runner has permission to read the whole fixture.
  writeFileSync(join(dir,"cp"), '#!/bin/sh\n/usr/bin/cp "$@" || exit 2\nexit 1\n', {mode: 0o700})
  const run = spawnSync("/bin/bash", [copy, dest, src], {
    env: { HOME: dir, PATH: dir + ":/usr/bin" }, timeout: 5000
  })
  assert.equal(run.status, 1)
  assert.equal(statSync(src).mode & 0o777, 0o555)
  assert.equal(readFileSync(join(src,"note"), "utf8"), "data")
  assert.deepEqual(readdirSync(dest), [])
})
