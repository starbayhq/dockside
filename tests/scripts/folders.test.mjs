// scripts/list-folder.py and scripts/previews.py: what a folder on the dock and
// Quick Look show, and the thumbnails they keep.
import { test } from "node:test"
import assert from "node:assert/strict"
import { createHash } from "node:crypto"
import { execFileSync, spawnSync } from "node:child_process"
import { chmodSync, existsSync, lstatSync, mkdirSync, mkdtempSync, readFileSync, renameSync, rmSync, statSync, symlinkSync, truncateSync,
  utimesSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { setTimeout as delay } from "node:timers/promises"
import { fileURLToPath } from "node:url"
import { crc32 } from "node:zlib"
import { core } from "../load.mjs"

const F = core("Folders"), C = core("Config")
const root = fileURLToPath(new URL("../../", import.meta.url))
const list = join(root, "scripts/list-folder.py")
const previews = join(root, "scripts/previews.py")
const png = Buffer.from("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=", "base64")
const wide = Buffer.from("iVBORw0KGgoAAAANSUhEUgAAAAIAAAABCAAAAADRSSBWAAAAC0lEQVR4nGNgYAAAAAMAAbitOmMAAAAASUVORK5CYII=", "base64")

function fixture(t) {
  const home = mkdtempSync(join(tmpdir(), "dockside-folders-"))
  t.after(() => rmSync(home, { recursive: true, force: true }))
  const dir = join(home, "folder # %\n test")
  const cache = join(home, "cache %")
  mkdirSync(dir)
  const env = { PATH: "/usr/bin", HOME: home, TMPDIR: home, XDG_CACHE_HOME: cache, LANG: "C.UTF-8" }
  const run = ([cmd, ...args]) => execFileSync(cmd, args, { env, cwd: home, timeout: 5000, encoding: "utf8" })
  function scan(sort = "added", limit = 120, path = dir) {
    const raw = run(F.listCommand(list, path, sort, limit))
    assert.ok(Buffer.byteLength(raw) <= 128 * 1024)
    return F.parseListing(raw, path, limit)
  }
  function preview(item, kind, look = true) {
    return run(F.previewCommand(previews, dir, [item.name, item.key, kind], look)).trim()
  }
  return { home, dir, cache, env, run, scan, preview }
}

test("worker handles newline names, hidden entries, subfolders, errors and empty folders", t => {
  const { dir, scan } = fixture(t)
  const name = "żółć\t\nf\t1\t2\t3\t4\tghost.jpg"
  writeFileSync(join(dir, name), "hello")
  writeFileSync(join(dir, ".secret"), "")
  const sub = join(dir, "dir\nnext")
  mkdirSync(sub)
  symlinkSync(sub, join(dir, "linked"))
  const result = scan("kind")
  assert.equal(result.count, 3)
  assert.equal(result.partial, false)
  assert.deepEqual(result.items.map(item => item.name), ["dir\nnext", "linked", name])
  assert.equal(result.items[1].dir, true)
  assert.equal(result.items[2].path, join(dir, name))
  assert.equal(result.items[2].size, 5)
  const node = path => { const at = statSync(path); return at.dev + "-" + at.ino }
  assert.equal(result.items[0].node, node(sub))
  assert.equal(result.items[1].node, node(sub))
  const link = lstatSync(join(dir, "linked"))
  assert.equal(result.items[1].link, link.dev + "-" + link.ino)
  assert.equal(result.items[1].key, undefined)
  assert.deepEqual(scan("name", 120, sub), { count: 0, items: [], partial: false, failed: false, there: "", node: node(sub) })
  // Without the folder, the nearest one above it is watched.
  for (const bad of [join(dir, "missing"), join(dir, "missing/deeper/still"), join(dir, name)]) {
    const { failed, there, node: at } = scan("name", 120, bad)
    assert.deepEqual([failed, there, at], [true, dir, node(dir)])
  }
  writeFileSync(Buffer.concat([Buffer.from(dir + "/invalid"), Buffer.of(255)]), "")
  assert.equal(scan().partial, true)
})

test("configured folders round-trip through drag URLs without resolving '..' across links", t => {
  const { home, scan } = fixture(t)
  mkdirSync(join(home, "target/nested"), { recursive: true })
  symlinkSync("target/nested", join(home, "link"))
  writeFileSync(join(home, "target/nested/100% #.txt"), "data")
  const raw = { folders: [
    { path: home + "/link/..", extra: 1 },
    { path: home + "/link/../nested", extra: 2 },
    { path: home + "//./link/./.", extra: 3 },
    { path: "~//./A//.hidden", extra: 4 }
  ] }
  const folders = C.normalizeConfig(raw).folders
  assert.deepEqual(folders.map(f => f.path), [home + "/link", "~/A/.hidden"])
  assert.equal(folders[0].name, "link")
  const child = scan("name", 120, folders[0].path).items[0]
  assert.deepEqual(F.droppedPaths([F.fileUrl(child.path)]), [home + "/link/100% #.txt"])
  assert.deepEqual(F.editFolder(raw, 0, { sort: "name" }),
    [raw.folders[0], raw.folders[1], { ...raw.folders[2], sort: "name" }, raw.folders[3]])
  assert.equal(F.validFolderPath("~/link//../dir"), false)
  assert.deepEqual(F.droppedPaths(["file:///a//b"]), [])
})

test("sort before limiting, with natural names, folder-first kinds and date tie breaks", t => {
  const { dir, scan } = fixture(t)
  mkdirSync(join(dir, "z"))
  for (let i = 160; i > 0; --i) {
    const path = join(dir, "file" + i + ".txt")
    writeFileSync(path, "")
    utimesSync(path, 100, i <= 2 ? 300 : i)
  }
  writeFileSync(join(dir, "y.PDF"), "")
  const stack = scan("name", 3)
  const popup = scan("name")
  assert.equal(stack.count, 162)
  assert.equal(stack.partial, false)
  assert.equal(stack.items.length, 3)
  assert.equal(popup.items.length, 120)
  assert.deepEqual(stack.items, popup.items.slice(0, 3))
  assert.equal(popup.items[119].name, "file120.txt")
  assert.deepEqual(scan("kind", 3).items.map(x => x.name), ["z", "y.PDF", "file1.txt"])
  assert.deepEqual(scan("modified").items.slice(2, 5).map(x => x.name), ["file1.txt", "file2.txt", "file160.txt"])
})

test("date scans keep a bounded selection even when an entire batch ties", t => {
  const { dir, run } = fixture(t)
  // Supply the entries in a known order, including late arrivals on both
  // sides of the cutoff. Count retained entries without relying on RSS.
  run(["python3", "-BES", "-c", `import contextlib, runpy, sys, types, weakref
read = runpy.run_path(sys.argv[1])["listing"]
settings = read.__globals__
live = weakref.WeakSet()
class Entry:
    def __init__(self, n, stamp):
        self.name = f"part2-file{n}.txt"
        self.stamp = stamp
        live.add(self)
    def is_symlink(self):
        return False
    def stat(self):
        return types.SimpleNamespace(st_mode=0o040755, st_size=0, st_mtime_ns=self.stamp, st_dev=1, st_ino=2)
def entries():
    # Several batches share a date. The newest file is encountered last.
    for i in range(2000, 0, -1):
        yield Entry(i, 100)
        assert len(live) <= settings["DATE_BATCH"] + limit
    yield Entry(0, 90)
    yield Entry(2001, 101)
settings["posix"] = types.SimpleNamespace(environ={}, scandir=lambda _: contextlib.nullcontext(entries()))
for limit in (3, 120):
    result = read(sys.argv[2], "modified", limit)
    assert not result["failed"] and not result["partial"] and result["count"] == 2002
    assert [item["name"] for item in result["items"]] == ["part2-file2001.txt"] + [f"part2-file{i}.txt" for i in range(1, limit)]
settings["MAX_SCAN"] = 1500
result = read(sys.argv[2], "modified", 3)
assert result["partial"] and result["count"] == 1500
assert [item["name"] for item in result["items"]] == [f"part2-file{i}.txt" for i in (501, 502, 503)]
`, list, dir])
})

test("LC_COLLATE preserves Polish letters and numeric order, including date ties", t => {
  const { dir, env, scan } = fixture(t)
  if (process.env.LOCPATH) env.LOCPATH = process.env.LOCPATH
  env.LC_COLLATE = "pl_PL.UTF-8"
  if (spawnSync("python3", ["-BES", "-c", 'import locale; locale.setlocale(locale.LC_COLLATE, "")'], { env }).status)
    return t.skip("requires pl_PL.UTF-8")
  const names = ["Las", "Łódź", "Most", "zamek", "zapis2", "zapis10", "źrebak", "żaba"]
  for (const name of names.toReversed()) {
    const path = join(dir, name)
    writeFileSync(path, "")
    utimesSync(path, 123, 123)
  }
  for (const sort of ["name", "modified", "kind"])
    assert.deepEqual(scan(sort).items.map(e => e.name), names)
  for (const sort of ["name", "modified", "kind"])
    assert.deepEqual(scan(sort, 3).items.map(e => e.name), names.slice(0, 3))
  env.LC_COLLATE = "no_such_locale"
  assert.deepEqual(scan("name").items.map(e => e.name).filter(s => s.startsWith("zapis")), ["zapis2", "zapis10"])
})

test("name and kind fetch metadata only for the selected rows and symlinks", t => {
  const { dir, run } = fixture(t)
  for (let i = 0; i < 160; i++) writeFileSync(join(dir, "file" + i), "data")
  symlinkSync("missing", join(dir, "broken"))
  const result = run(["python3", "-BES", "-c", `import os, runpy, sys
sys.path.insert(0, os.path.dirname(sys.argv[1]))
listing = runpy.run_path(sys.argv[1])["listing"]
def count(frame, event, fn):
    global reads
    if event == "c_call" and fn.__name__ == "stat" and isinstance(fn.__self__, os.DirEntry):
        reads += 1
for sort in ("name", "kind"):
    for limit in (3, 120):
        reads = 0
        sys.setprofile(count)
        result = listing(sys.argv[2], sort, limit)
        sys.setprofile(None)
        assert result["count"] == 160 and result["partial"] and len(result["items"]) == limit
        print(reads)
`, list, dir])
  assert.deepEqual(result.trim().split("\n").map(Number), [4, 121, 4, 121])
})

test("added uses change time and created follows birth time, falling back to mtime", async t => {
  const { home, dir, scan } = fixture(t)
  const old = join(home, "moving")
  writeFileSync(old, "")
  await delay(25)
  const recent = join(dir, "new")
  writeFileSync(recent, "")
  utimesSync(recent, 1, 1)
  await delay(25)
  renameSync(old, join(dir, "old"))
  assert.equal(scan("added").items[0].name, "old")
  assert.equal(scan("modified").items[0].name, "old")
  assert.equal(scan("created").items[0].name, statSync(recent).birthtimeMs > 0 ? "new" : "old")
})

test("byte, entry and time budgets yield partial results, never half a JSON record", t => {
  const { dir, scan, run } = fixture(t)
  for (let i = 0; i < 120; ++i) writeFileSync(join(dir, "\x01".repeat(240) + i), "")
  const result = scan("name")
  assert.equal(result.count, 120)
  assert.equal(result.partial, true)
  assert.ok(result.items.length > 0 && result.items.length < 120)
  // Lower the soft limits in-process so these cases stay cheap on every test run.
  const limited = run(["python3", "-BES", "-c", [
    "import runpy, sys, json",
    "sys.path.insert(0,sys.argv[1])",
    "read = runpy.run_path(sys.argv[2])['listing']",
    "read.__globals__['MAX_SCAN'] = 7",
    "a = read(sys.argv[3], 'name', 3)",
    "read.__globals__['SCAN_SECONDS'] = 0",
    "b = read(sys.argv[3], 'name', 3)",
    "print(json.dumps([a,b]))"
  ].join("\n"), join(root, "scripts"), list, dir])
  const [a, b] = JSON.parse(limited)
  assert.deepEqual([a.count, a.items.length, a.partial, b.count, b.partial, b.failed], [7, 3, true, 0, true, false])
})

function withMetadata(fields) {
  const chunks = Object.entries(fields).map(([k, v]) => {
    const body = Buffer.from("tEXt" + k + "\0" + v)
    const length = Buffer.alloc(4), crc = Buffer.alloc(4)
    length.writeUInt32BE(body.length - 4)
    crc.writeUInt32BE(crc32(body))
    return Buffer.concat([length, body, crc])
  })
  return Buffer.concat([png.subarray(0, 33), ...chunks, png.subarray(33)])
}

test("freedesktop thumbnails require matching URI, mtime and size, with a fallback across tiers", t => {
  const { dir, cache, scan } = fixture(t)
  const file = join(dir, "test\n#.jpg")
  writeFileSync(file, "data")
  const uri = F.fileUrl(file)
  const key = createHash("md5").update(uri).digest("hex") + ".png"
  const fields = { "Thumb::URI": uri, "Thumb::MTime": Math.floor(statSync(file).mtimeMs / 1000), "Thumb::Size": 4 }
  function save(size, metadata) {
    const path = join(cache, "thumbnails", size)
    mkdirSync(path, { recursive: true })
    writeFileSync(join(path, key), withMetadata(metadata))
  }
  for (const bad of [{ "Thumb::URI": uri + "z" }, { "Thumb::MTime": 0 }, { "Thumb::Size": 0 }]) {
    save("large", { ...fields, ...bad })
    assert.equal(scan().items[0].thumb, undefined)
  }
  save("normal", fields)
  assert.equal(scan().items[0].thumb, "normal/" + key)
  save("large", fields)
  const item = scan().items[0]
  assert.equal(item.thumb, "large/" + key)
  assert.equal(F.thumbKind(item), "")
  writeFileSync(file, "replacement")
  const updated = { ...fields, "Thumb::MTime": Math.floor(statSync(file).mtimeMs / 1000), "Thumb::Size": 11 }
  save("normal", updated)
  save("large", updated)
  const next = scan().items[0]
  assert.equal(next.thumb, item.thumb)
  assert.notEqual(item.key, next.key)
  utimesSync(join(cache, "thumbnails/large", key), 1, 1)
  assert.equal(scan().items[0].thumb, "normal/" + key)
})

test("a same-size rewrite with restored mtime invalidates the desktop thumbnail and prefers the local version", async t => {
  const { dir, cache, scan } = fixture(t)
  const file = join(dir, "test.png")
  writeFileSync(file, png)
  utimesSync(file, 100, 100)
  const uri = F.fileUrl(file)
  const name = createHash("md5").update(uri).digest("hex") + ".png"
  const desktop = join(cache, "thumbnails/large", name)
  mkdirSync(join(cache, "thumbnails/large"), { recursive: true })
  writeFileSync(desktop, withMetadata({ "Thumb::URI": uri, "Thumb::MTime": 100, "Thumb::Size": png.length }))
  const original = scan().items[0]
  assert.equal(original.thumb, "large/" + name)
  await delay(20)
  assert.equal(wide.length, png.length)
  writeFileSync(file, wide)
  utimesSync(file, 100, 100)
  const changed = scan().items[0]
  assert.notEqual(changed.key, original.key)
  assert.equal(changed.thumb, undefined)
  assert.equal(F.thumbKind(changed), "image")
  mkdirSync(join(cache, "dockside/thumbs"), { recursive: true })
  writeFileSync(join(cache, "dockside/thumbs", changed.key + ".png"), wide)
  utimesSync(desktop, 1, Math.ceil(Date.now() / 1000) + 1)
  assert.equal(scan().items[0].thumb, "local")
})

test("text previews stop before a split UTF-8 character and still flag malformed input", t => {
  const { dir, scan, preview } = fixture(t)
  function read(data) {
    writeFileSync(join(dir, "sample.txt"), data)
    return JSON.parse(preview(scan().items[0], "text")).text
  }
  for (const letter of ["ż", "界", "🌿"]) {
    const prefix = "a".repeat(32769 - Buffer.byteLength(letter))
    assert.equal(read(prefix + letter + "b").length, prefix.length)
    assert.equal(read(prefix.slice(1) + letter).endsWith(letter), true)
  }
  assert.equal(read(Buffer.from([97, 0xc4, 98, 0xc4])), "a�b�")
})

test("previews reject replaced files, symlinks, pipes, oversized and binary input", t => {
  const { dir, scan, preview, run } = fixture(t)
  const file = join(dir, "file\n.txt")
  writeFileSync(file, "<img src='no'>" + "x".repeat(50000))
  const item = scan().items[0]
  const text = JSON.parse(preview(item, "text")).text
  assert.ok(text.startsWith("<img src='no'>"))
  assert.equal(text.length, 32768)
  writeFileSync(file, "a\0b")
  assert.equal(preview(scan().items[0], "text"), "")
  writeFileSync(file, "replacement")
  assert.equal(preview(item, "text"), "stale")
  truncateSync(file, 33 * 1024 ** 2)
  assert.equal(preview(scan().items[0], "image", false), "")
  rmSync(file)
  run(["mkfifo", file])
  symlinkSync(file, join(dir, "linked.txt"))
  for (const e of scan().items) assert.equal(e.key, undefined)
  assert.equal(preview(item, "text"), "stale")
})

test("thumbnail and Quick Look render to separate, bounded PNGs through a file descriptor", t => {
  const { dir, cache, scan, preview, env } = fixture(t)
  if (spawnSync("vipsthumbnail", ["--help"], { env }).status !== 0) return t.skip("requires vipsthumbnail")
  writeFileSync(join(dir, "--name #\n[page=4].png"), png)
  const item = scan().items[0]
  for (const look of [false, true]) {
    assert.equal(preview(item, "image", look), item.key)
    const path = join(cache, "dockside/thumbs", (look ? "look-" : "") + item.key + ".png")
    const data = readFileSync(path)
    assert.deepEqual(data.subarray(0, 8), png.subarray(0, 8))
    assert.ok(data.readUInt32BE(16) <= (look ? 1024 : 256))
    assert.equal(statSync(path).mode & 0o077, 0)
  }
  assert.equal(scan().items[0].thumb, "local")
})

test("replacing or rewriting a source during decoding never publishes the old thumbnail or Quick Look", t => {
  const { home, dir, cache, scan, preview, env } = fixture(t)
  env.PATH = home + ":" + env.PATH
  env.INPUT = join(dir, "test.png")
  writeFileSync(env.INPUT, png)
  writeFileSync(join(home, "vipsthumbnail"), `#!/usr/bin/python3 -BES
import os, sys
from pathlib import Path
data = Path(sys.argv[1]).read_bytes()
Path(sys.argv[-1].removesuffix("[strip]")).write_bytes(data)
source = Path(os.environ["INPUT"])
if os.environ["MODE"] == "swap":
    tmp = source.with_suffix(".tmp")
    tmp.write_bytes(data)
    tmp.replace(source)
elif os.environ["MODE"] == "rewrite":
    source.write_bytes(data + b"x")
`, { mode: 0o700 })
  for (const look of [false, true]) {
    for (const mode of ["swap", "rewrite"]) {
      env.MODE = mode
      const old = scan().items[0]
      assert.equal(preview(old, "image", look), "stale")
      const base = join(cache, "dockside/thumbs", (look ? "look-" : "") + old.key)
      assert.equal(existsSync(base + ".png") || existsSync(base + ".fail"), false)
      assert.notEqual(scan().items[0].key, old.key)
    }
    env.MODE = "stable"
    const current = scan().items[0]
    assert.equal(preview(current, "image", look), current.key)
  }
})

test("old thumbnail permissions are repaired without following links", t => {
  const dir = mkdtempSync(join(tmpdir(), "dockside-private-"))
  t.after(() => rmSync(dir, { recursive: true, force: true }))
  const cache = join(dir, "dockside/thumbs")
  mkdirSync(cache, { recursive: true })
  chmodSync(cache, 0o755)
  const owned = join(cache, "a".repeat(32) + ".png")
  const outside = join(dir, "keep")
  for (const file of [owned, outside]) { writeFileSync(file, "x"); chmodSync(file, 0o644) }
  symlinkSync(outside, join(cache, "b".repeat(32) + ".png"))
  const result = spawnSync("/usr/bin/python3", ["-BIS", "scripts/previews.py", "thumbs", dir,
    "missing", "a".repeat(32), "image"], { cwd: root, env: { HOME: dir, XDG_CACHE_HOME: dir } })
  assert.equal(result.status, 0, String(result.stderr))
  assert.equal(statSync(cache).mode & 0o777, 0o700)
  assert.equal(statSync(owned).mode & 0o777, 0o600)
  assert.equal(statSync(outside).mode & 0o777, 0o644)
})

