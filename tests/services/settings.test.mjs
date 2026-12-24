import { test } from "node:test"
import assert from "node:assert/strict"
import { chmodSync, existsSync, lstatSync, readFileSync, readdirSync, renameSync, rmSync, statSync, symlinkSync, writeFileSync } from "node:fs"
import { join } from "node:path"
import { missing, shell } from "./shell.mjs"

const body = `property int failures: 0
  Services.Settings { id: settings; onFailed: root.failures++ }`
const at = ".config/dockside/config.json"

test("settings: a first change makes the file, and quick ones share a save", { skip: missing }, async t => {
  const s = await shell(t, body)
  const read = () => JSON.parse(readFileSync(join(s.home, at), "utf8"))
  assert.deepEqual(await s.run("[settings.loaded, settings.exists, settings.value]"), [true, false, {}])
  assert.equal(existsSync(join(s.home, at)), false)
  await s.run(`settings.change({ position: "left" }), settings.change({ size: 40 }), settings.change({ size: 50 })`)
  assert.deepEqual(await s.run("settings.value"), { position: "left", size: 50 })
  await s.until("[settings.exists, Object.keys(settings.pending).length]", [true, 0])
  assert.deepEqual(read(), { position: "left", size: 50 })
  // `now` returns once it is on disk.
  assert.equal(await s.run(`settings.change({ size: 60 }, true)`), true)
  assert.deepEqual(read(), { position: "left", size: 60 })
  assert.deepEqual(readdirSync(join(s.home, ".config/dockside")), ["config.json"])
})

test("settings: edits by hand are read, and what the dock doesn't know is kept", { skip: missing }, async t => {
  const s = await shell(t, body, ({ put }) => put(at, `{ "size": 40, "mine": { "a": [1] } }`))
  const file = join(s.home, at)
  await s.until("settings.value", { size: 40, mine: { a: [1] } })
  chmodSync(file, 0o600)
  await s.run("settings.change({ size: 44 }, true)")
  assert.deepEqual(JSON.parse(readFileSync(file, "utf8")), { size: 44, mine: { a: [1] } })
  assert.equal(statSync(file).mode & 0o777, 0o600)
  // An editor that writes in place, one that renames over it, and one that empties it first.
  writeFileSync(file, `{ "size": 1 }`)
  await s.until("settings.value", { size: 1 })
  s.put(at + ".tmp", `{ "size": 2 }`)
  renameSync(file + ".tmp", file)
  await s.until("settings.value", { size: 2 })
  writeFileSync(file, "")
  await new Promise(done => setTimeout(done, 300))
  assert.deepEqual(await s.run("settings.value"), { size: 2 })
  writeFileSync(file, `{ "size": 3 }`)
  await s.until("settings.value", { size: 3 })
  // Taken away: the defaults, once it is gone for good.
  rmSync(file)
  await s.until("settings.value", {})
  writeFileSync(file, `{ "size": 4 }`)
  await s.until("settings.value", { size: 4 })
  // A key that could reach into every object is only a key.
  writeFileSync(file, `{ "__proto__": { "size": 5 }, "x": 1 }`)
  await s.until("settings.value.x", 1)
  assert.equal(await s.run("({}).size === undefined"), true)
})

test("settings: a file with a mistake is left alone until it is fixed", { skip: missing }, async t => {
  const s = await shell(t, body, ({ put }) => put(at, `{ "size": 40 }`))
  const file = join(s.home, at)
  await s.until("settings.value", { size: 40 })
  for (const broken of [`{ "size": 50, }`, `[1]`, `null`, `"text"`]) {
    writeFileSync(file, broken)
    await s.until("settings.broken", true)
    assert.deepEqual(await s.run("[settings.value, settings.change({ size: 60 }, true)]"), [{ size: 40 }, false], broken)
    assert.equal(readFileSync(file, "utf8"), broken)
    writeFileSync(file, `{ "size": 40 }`)
    await s.until("settings.broken", false)
  }
  assert.equal(await s.run("root.failures"), 4)
  assert.match(s.log(), /ignoring .*config\.json until it is fixed/)
  assert.equal(await s.run("settings.change({ size: 60 }, true)"), true)
})

test("settings: a save that fails takes the change back, and a link stays a link", { skip: missing || process.getuid() === 0 && "root can write anywhere" }, async t => {
  const s = await shell(t, body, ({ home, put }) => {
    const real = put("dotfiles/dockside.json", `{ "size": 40 }`)
    put(".config/dockside/.keep", "")
    symlinkSync(real, join(home, at))
  })
  const real = join(s.home, "dotfiles/dockside.json")
  await s.until("settings.value", { size: 40 })
  assert.equal(await s.run("settings.change({ size: 41 }, true)"), true)
  assert.equal(lstatSync(join(s.home, at)).isSymbolicLink(), true)
  assert.deepEqual(JSON.parse(readFileSync(real, "utf8")), { size: 41 })
  chmodSync(join(s.home, "dotfiles"), 0o500)
  chmodSync(real, 0o400)
  assert.equal(await s.run("settings.change({ size: 42 }, true)"), false)
  assert.deepEqual(await s.run("[settings.value, root.failures]"), [{ size: 41 }, 1])
  chmodSync(join(s.home, "dotfiles"), 0o700)
  chmodSync(real, 0o600)
  assert.equal(await s.run("settings.change({ size: 43 }, true)"), true)
})
