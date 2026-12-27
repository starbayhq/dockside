import { test } from "node:test"
import assert from "node:assert/strict"
import { chmodSync, existsSync, mkdirSync, readdirSync, readFileSync, renameSync, rmSync, utimesSync, writeFileSync } from "node:fs"
import { join } from "node:path"
import { missing, shell } from "./shell.mjs"

// The listing with a stand-in for services/Files.qml.
const body = `property string dir: Quickshell.env("HOME") + "/Down loads # %"
  property int limit: 120
  property var made: []
  QtObject {
    id: files
    signal dirty(string dir)
    signal thumbsReady(var keys)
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
  assert.deepEqual(await s.run(`[listing.previous, listing.data.find(w => w.reply !== undefined).reply]`), ["", ""])
  await s.run("root.limit = 0")
  await s.until("listing.entries.length", 0)
  // Opened again: the listing is asked for before anything is drawn.
  await s.run("listing.openNow(), root.limit = 120")
  await s.until("listing.entries.length", 5)
  // Another folder at once shows nothing of the last one.
  assert.deepEqual(await s.run(`root.dir = Quickshell.env("HOME") + "/none", ${names}`), [])
  await s.until("listing.result && listing.result.failed", true)
})

test("a delayed size check stays with the folder where the write began", { skip: missing }, async t => {
  const s = await shell(t, body, ({ put }) => {
    put("Down loads # %/first", "a")
    put("Other/second", "b")
    chmodSync(put("python3", '#!/bin/sh\necho "$*" >> "$HOME/scans"\nexec /usr/bin/python3 "$@"\n'), 0o755)
  })
  await s.until(names, ["first"])
  s.put("Down loads # %/growing", "a")
  await s.until(names, ["first", "growing"])
  await s.run('root.dir = Quickshell.env("HOME") + "/Other"')
  await s.until(names, ["second"])
  await new Promise(done => setTimeout(done, 2200))
  const runs = readFileSync(join(s.home, "scans"), "utf8").split("\n")
  assert.equal(runs.filter(line => line.includes("/Other ")).length, 1)
})

const withFiles = `Loader { id: loader; active: true; sourceComponent: Services.Files {
    dock: QtObject {
      property var theme: ({ named: {}, css: c => "#123456", svg: s => s, backdrop: "#000000" })
      function t(key, a1) { return a1 ? key + " " + a1 : key }
    }
  } }
  property alias files: loader.item`

test("file drawings stay bounded even when every file has its own extension", { skip: missing }, async t => {
  const s = await shell(t, withFiles)
  assert.deepEqual(await s.run(`(() => {
    for (let i = 0; i < 300; i++) files.kindIcon({ ext: String(i) })
    return [files.drawn.size, files.drawn.has("popup file 0"), files.drawn.has("popup file 299")]
  })()`), [256, false, true])
})

test("thumbnails follow the file across views and a disk eviction", { skip: missing }, async t => {
  const s = await shell(t, withFiles + `
    property string dir: Quickshell.env("HOME") + "/Pictures"
    Services.FolderListing {
      id: grid; files: root.files; path: root.dir; sort: "name"; limit: 120
      property int misses: 0
      onEntriesChanged: if (entries[0] && !entries[0].thumb) misses++
    }
    Services.FolderListing { id: stack; files: root.files; path: root.dir; sort: "modified"; limit: 3 }
  `, ({ put }) => {
    // A one-pixel PNG needs no resizing. Run the normal worker with a stand-in decoder.
    const png = Buffer.from("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=", "base64")
    utimesSync(put("Pictures/a.png", png), 100, 100)
    put("Pictures/z.txt", "z")
    chmodSync(put("vipsthumbnail", `#!/usr/bin/python3 -BIS
import sys
from pathlib import Path
Path(sys.argv[-1].removesuffix("[strip]")).write_bytes(Path(sys.argv[1]).read_bytes())
`), 0o700)
  })
  const ready = `grid.entries[0]?.thumb === "local" && stack.entries[1]?.thumb === "local" && files.fresh.size === 0
    && [grid, stack].every(l => !l.data.some(w => w.activeRevision >= 0 || w.queued))`
  await s.until(ready)
  assert.deepEqual(await s.run("[grid.entries[0].name, stack.entries[1].name]"), ["a.png", "a.png"])
  const [key, misses] = await s.run("[grid.entries[0].key, grid.misses]")
  const path = join(s.home, ".cache/dockside/thumbs", key + ".png")
  rmSync(path)
  // The next scan is byte-for-byte identical to the first one, before the
  // thumbnail existed. The other view can keep showing its picture.
  await s.run("grid.refresh()")
  await s.until(`grid.misses > ${misses} && stack.entries[1]?.thumb === 'local'`)
  await s.until(ready)
  assert.ok(existsSync(path))
  await s.run(`files.thumbReady("f".repeat(32))`)
  await s.until("files.fresh.size === 0")
  assert.equal(await s.run(ready), true)
})

test("dropped files are copied in, also when the shell ends meanwhile, and a failure is told", { skip: missing }, async t => {
  const s = await shell(t, withFiles, ({ put }) => {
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
