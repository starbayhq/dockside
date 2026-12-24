import { test } from "node:test"
import assert from "node:assert/strict"
import { chmodSync, existsSync, lstatSync, mkdirSync, readFileSync, readdirSync, renameSync, rmSync, statSync, symlinkSync, writeFileSync } from "node:fs"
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
  // A key that could reach into every object is only a key, and stays in the file.
  writeFileSync(file, `{ "__proto__": { "size": 5 }, "x": 1 }`)
  await s.until("settings.value.x", 1)
  assert.deepEqual(await s.run("[({}).size === undefined, settings.value.size === undefined]"), [true, true])
  assert.equal(await s.run("settings.change({ y: 2 }, true)"), true)
  assert.match(readFileSync(file, "utf8"), /"__proto__": \{\s+"size": 5/)
  assert.equal(await s.run("settings.value.size === undefined"), true)
})

test("settings: edits by hand are read when the folder wasn't there at first", { skip: missing }, async t => {
  const config = ({ home }) => mkdirSync(join(home, ".config"))
  const settled = () => new Promise(done => setTimeout(done, 400))
  // The dock makes it, with a single save.
  for (const edit of [writeFileSync, (file, text) => { writeFileSync(file + ".tmp", text); renameSync(file + ".tmp", file) }]) {
    const s = await shell(t, body)
    assert.equal(await s.run("settings.change({ size: 1 }, true)"), true)
    await settled()
    edit(join(s.home, at), `{ "size": 2 }`)
    await s.until("settings.value", { size: 2 }, 2000)
  }
  // Someone else makes it, at once with the file or some time before.
  for (const before of [false, true]) {
    const s = await shell(t, body, config)
    await settled()
    if (before) {
      mkdirSync(join(s.home, ".config/dockside"))
      await settled()
    }
    s.put(at, `{ "size": 2 }`)
    await s.until("settings.value", { size: 2 }, 2000)
    writeFileSync(join(s.home, at), `{ "size": 3 }`)
    await s.until("settings.value", { size: 3 }, 2000)
  }
  // It is taken away and comes back, before or after the defaults count.
  for (const later of [500, 1500]) {
    const s = await shell(t, body, ({ put }) => put(at, `{ "size": 1 }`))
    await s.until("settings.value", { size: 1 })
    rmSync(join(s.home, ".config/dockside"), { recursive: true })
    await new Promise(done => setTimeout(done, later))
    s.put(at, `{ "size": 2 }`)
    await s.until("settings.value", { size: 2 }, 2000)
  }
})

test("settings: a file that changes again while it is being read is read again", { skip: missing }, async t => {
  const s = await shell(t, body, ({ put }) => put(at, `{ "size": 1 }`))
  const file = join(s.home, at), big = "x".repeat(6e6)
  for (let n = 1; n <= 8; n++) {
    s.put(at + ".big", `{ "size": 0, "mine": "${big}" }`)
    s.put(at + ".new", `{ "size": ${n} }`)
    renameSync(file + ".big", file)
    await new Promise(done => setTimeout(done, 1 + n % 2))
    renameSync(file + ".new", file)
    await s.until("settings.value.size", n, 2000)
  }
})

test("settings: a change on its way never overwrites what was written to the file meanwhile", { skip: missing }, async t => {
  const s = await shell(t, body + `
  // Changes a setting and the file at once, as if someone saved it in between.
  function both(patch, text) { settings.change(patch); other.setText(text) }
  FileView { id: other; path: settings.path; blockWrites: true; atomicWrites: false }`,
    ({ put }) => put(at, `{ "size": 40, "pins": ["a"] }`))
  const file = join(s.home, at)
  const read = () => readFileSync(file, "utf8")
  const both = (patch, text) => s.run(`root.both(${JSON.stringify(patch)}, ${JSON.stringify(text)})`).catch(() => {})
  await s.until("settings.value.size", 40)
  // Another setting: both stay.
  await both({ size: 41 }, `{ "size": 40, "pins": ["a", "b"] }`)
  await s.until("Object.keys(settings.pending).length", 0)
  assert.deepEqual(JSON.parse(read()), { size: 41, pins: ["a", "b"] })
  assert.equal(await s.run("root.failures"), 0)
  // The same one: the file's, and the dock says that its own is lost.
  await both({ pins: ["a"] }, `{ "size": 41, "pins": ["c"] }`)
  await s.until("[settings.value, root.failures]", [{ size: 41, pins: ["c"] }, 1])
  assert.deepEqual(JSON.parse(read()), { size: 41, pins: ["c"] })
  // A mistake, or half a file: left as it is.
  await both({ size: 42 }, `{ "size": 41, "pins": ["c", "d"`)
  await s.until("[settings.broken, settings.value.size, root.failures]", [true, 41, 2])
  await new Promise(done => setTimeout(done, 400))
  assert.equal(read(), `{ "size": 41, "pins": ["c", "d"`)
  // An editor empties it first: the change waits for the rest.
  writeFileSync(file, `{ "size": 41, "pins": ["c", "d"] }`)
  await s.until("settings.broken", false)
  await both({ size: 43 }, "")
  await new Promise(done => setTimeout(done, 400))
  assert.equal(read(), "")
  writeFileSync(file, `{ "size": 41, "pins": ["e"] }`)
  await s.until("[settings.value, Object.keys(settings.pending).length]", [{ size: 43, pins: ["e"] }, 0])
  assert.deepEqual(JSON.parse(read()), { size: 43, pins: ["e"] })
  assert.equal(await s.run("root.failures"), 2)
  // At once: half of it is lost to the file, and that is not a success.
  const now = (patch, text) => s.run(`other.setText(${JSON.stringify(text)}), settings.change(${JSON.stringify(patch)}, true)`)
  assert.equal(await now({ size: 44, pins: ["x"] }, `{ "size": 43, "pins": ["f"] }`), false)
  assert.deepEqual(JSON.parse(read()), { size: 44, pins: ["f"] })
  assert.deepEqual(await s.run("[settings.value, root.failures]"), [{ size: 44, pins: ["f"] }, 3])
  assert.equal(await now({ size: 45 }, `{ "size": 44, "pins": ["g"] }`), true)
  assert.deepEqual(JSON.parse(read()), { size: 45, pins: ["g"] })
})

test("settings: a file that is gone or empty for good settles, and what waits with it", { skip: missing }, async t => {
  const s = await shell(t, body, ({ put }) => put(at, `{ "size": 40 }`))
  const file = join(s.home, at)
  await s.until("settings.value.size", 40)
  // Gone, with changes under way all the time: the defaults, and the new setting.
  rmSync(file)
  for (const position of ["left", "right", "top"]) await s.run(`settings.change({ position: "${position}" })`)
  assert.equal(await s.run(`settings.change({ opacity: 1 }, true)`), false)
  assert.equal(await s.run(`settings.change({ size: 40 }, true)`), false, "what the file said before is not on disk")
  assert.deepEqual(await s.run("[settings.value, root.failures]"), [{ size: 40, position: "top" }, 2])
  await s.until("[settings.value, Object.keys(settings.pending).length]", [{ position: "top" }, 0], 2500)
  assert.deepEqual(JSON.parse(readFileSync(file, "utf8")), { position: "top" })
  // Empty, as after a save on a full disk: nothing is taken for a wish.
  await s.run("settings.change({ size: 41 }, true)")
  writeFileSync(file, "")
  await s.run("settings.change({ size: 42 })")
  await s.until("[settings.broken, settings.value, root.failures]", [true, { position: "top", size: 41 }, 3], 2500)
  assert.equal(await s.run("settings.change({ size: 43 }, true)"), false)
  assert.equal(readFileSync(file, "utf8"), "")
  rmSync(file)
  await s.until("[settings.broken, settings.value]", [false, {}], 2500)
  assert.equal(await s.run("settings.change({ size: 44 }, true)"), true)
})

test("settings: an empty file from the start is as good as none", { skip: missing }, async t => {
  const s = await shell(t, body, ({ put }) => put(at, ""))
  assert.deepEqual(await s.run("[settings.loaded, settings.broken, settings.value]"), [true, false, {}])
  assert.equal(await s.run("settings.change({ size: 44 }, true)"), true)
  assert.deepEqual(JSON.parse(readFileSync(join(s.home, at), "utf8")), { size: 44 })
})

test("settings: closing saves what waits, but not over a mistake", { skip: missing }, async t => {
  for (const broken of [false, true]) {
    const s = await shell(t, body + `
  Loader { id: loader; active: true; sourceComponent: Services.Settings {} }
  FileView { id: other; path: settings.path; blockWrites: true; atomicWrites: false }
  function close(text) { loader.item.change({ size: 50 }); if (text) other.setText(text); loader.active = false }`,
      ({ put }) => put(at, `{ "size": 40 }`))
    await s.until("loader.item.value.size", 40)
    await s.run(`root.close(${broken ? '"{ oops"' : '""'})`).catch(() => {})
    await s.until("loader.item === null", true)
    const text = readFileSync(join(s.home, at), "utf8")
    if (broken) assert.equal(text, "{ oops")
    else assert.deepEqual(JSON.parse(text), { size: 50 })
  }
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
