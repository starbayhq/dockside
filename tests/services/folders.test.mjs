import { test } from "node:test"
import assert from "node:assert/strict"
import { chmodSync, existsSync, mkdirSync, readdirSync, readFileSync, renameSync, rmSync, writeFileSync } from "node:fs"
import { join } from "node:path"
import { missing, shell } from "./shell.mjs"

// The listing with a stand-in for services/Files.qml.
const body = `property string dir: Quickshell.env("HOME") + "/Down loads # %"
  property int limit: 120
  property var made: []
  QtObject {
    id: files
    signal dirty(string dir)
    function thumbCommand(folder, entries) {
      var names = entries.filter(e => e.ext === "png").map(e => e.key)
      return names.length ? ["bash", "-c", 'for k; do echo "$k"; done', "x"].concat(names) : null
    }
    function thumbReady(key) { root.made = root.made.concat([key]) }
  }
  Services.FolderListing { id: listing; files: files; path: root.dir; sort: "name"; limit: root.limit }`
const names = "listing.entries.map(e => e.name)"

test("a folder on the dock follows its files", { skip: missing }, async t => {
  const s = await shell(t, body, ({ put }) => { put("Down loads # %/b.txt", "b"); put("Down loads # %/a.png", "a") })
  const dir = join(s.home, "Down loads # %")
  await s.until(names, ["a.png", "b.txt"])
  await s.until("root.made.length", 1)
  writeFileSync(join(dir, "c.txt"), "c")
  await s.until(names, ["a.png", "b.txt", "c.txt"])
  renameSync(join(dir, "c.txt"), join(dir, "0.txt"))
  await s.until(names, ["0.txt", "a.png", "b.txt"])
  // Another folder comes and goes by the same name.
  renameSync(dir, dir + " old")
  await s.until("listing.result.failed", true)
  mkdirSync(dir)
  writeFileSync(join(dir, "new.txt"), "n")
  await s.until(names, ["new.txt"])
  rmSync(join(dir, "new.txt"))
  await s.until("[listing.result.count, listing.result.failed]", [0, false])
  // Written in place, where only a second look sees the new size.
  writeFileSync(join(dir, "grows"), "")
  await s.until("listing.entries.map(e => e.size)", [0])
  writeFileSync(join(dir, "grows"), "12345")
  await s.until("listing.entries.map(e => e.size)", [5])
})

test("a stack keeps the first three, and a closed folder asks for nothing", { skip: missing }, async t => {
  const s = await shell(t, body, ({ put }) => { for (const n of [1, 2, 3, 4, 5]) put(`Down loads # %/${n}.txt`, "x") })
  await s.until("listing.entries.length", 5)
  await s.run("root.limit = 3")
  assert.deepEqual(await s.run(names), ["1.txt", "2.txt", "3.txt"])
  await s.run("root.limit = 0")
  await s.until("listing.entries.length", 0)
  // Opened again: the listing is asked for before anything is drawn.
  await s.run("listing.openNow(), root.limit = 120")
  await s.until("listing.entries.length", 5)
  // Another folder at once shows nothing of the last one.
  assert.deepEqual(await s.run(`root.dir = Quickshell.env("HOME") + "/none", ${names}`), [])
  await s.until("listing.result && listing.result.failed", true)
})

test("dropped files are copied in, also when the shell ends meanwhile, and a failure is told", { skip: missing }, async t => {
  const s = await shell(t, `Loader { id: loader; active: true; sourceComponent: Services.Files {
    dock: QtObject {
      property var theme: ({ named: {}, css: c => "#123456", svg: s => s, backdrop: "#000000" })
      function t(key, a1) { return a1 ? key + " " + a1 : key }
    }
  } }
  property alias files: loader.item`, ({ put }) => {
    put("one file", "1"); put("two", "2"); put("into/two", "old")
    chmodSync(put("omarchy-notification-send", '#!/bin/sh\necho "$1" >> "$HOME/said"\n'), 0o755)
  })
  const there = file => existsSync(join(s.home, file))
  const wait = async file => { for (let i = 0; i < 200 && !there(file); i++) await new Promise(done => setTimeout(done, 20)); assert.ok(there(file), file) }
  await s.run(`files.copyInto({ path: "~/into/" }, [Quickshell.env("HOME") + "/one file", Quickshell.env("HOME") + "/two"])`)
  for (const file of ["one file", "two 2"]) await wait("into/" + file)
  assert.equal(there("said"), false)
  await s.run(`files.copyInto({ path: "~/absent" }, [Quickshell.env("HOME") + "/two"])`)
  await wait("said")
  assert.equal(readFileSync(join(s.home, "said"), "utf8"), "drop.copyFailed\n")
  // The last folder leaves the dock right after the drop.
  await s.run(`files.copyInto({ path: "~/into" }, [Quickshell.env("HOME") + "/two"]), loader.active = false`)
  await wait("into/two 3")
  await s.run("loader.active = true")
  // The shell goes in the middle of a copy.
  chmodSync(s.put("cp", '#!/bin/sh\ntouch "$HOME/copying"\nsleep .6\nexec /usr/bin/cp "$@"\n'), 0o755)
  await s.run(`files.copyInto({ path: "~/into" }, [Quickshell.env("HOME") + "/said"])`)
  await wait("copying")
  await s.run("Qt.quit()").catch(() => {})
  await wait("into/said")
  await new Promise(done => setTimeout(done, 100))
  assert.deepEqual(readdirSync(join(s.home, "into")).sort(), ["one file", "said", "two", "two 2", "two 3"])
})
