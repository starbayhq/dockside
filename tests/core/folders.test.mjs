import { test } from "node:test"
import assert from "node:assert/strict"
import { core } from "../load.mjs"

const Folders = core("Folders")

test("All drop targets decode local URLs once and reject ambiguous or non-local paths", () => {
  assert.deepEqual(Folders.droppedPaths([
    "file:///tmp/za%C5%BC%C3%B3%C5%82%C4%87%20%23%3F",
    "file://localhost/home/me/dir/",
    "file:///tmp/%2520%20%24(test)%3B%20--empty", "FILE://LOCALHOST/tmp/a%0Ab"
  ]), ["/tmp/zażółć #?", "/home/me/dir/", "/tmp/%20 $(test); --empty", "/tmp/a\nb"])
  for (const bad of ["file://other/tmp/doc", "https://example.org", "trash:///file", "file:///",
    "file:////host/file", "file://localhost//host/file", "file:///bad\nurl", "file://user@localhost/file",
    "file:////", "file:///tmp/%2e%2e", "file:///a/./b", "file:///dir%2Fname", "file:///a%00b",
    "file:///invalid%ff", "file:///unfinished%", "file:///tmp/a#anchor", "file:///tmp/a?query", "--empty"]) {
    assert.deepEqual(Folders.droppedPaths(["file:///tmp/first", bad]), [], bad)
  }
  assert.deepEqual(Folders.droppedPaths(null), [])
})

test("folder listings preserve paths, labels, views and file kinds", () => {
  const name = "b\n\thello #%?.PDF"
  const text = JSON.stringify({ count: 2, failed: false, partial: false, items: [
    { name, dir: false, size: 10, path: "/elsewhere" },
    { name: "docs", dir: true, size: 0 }
  ] })
  const { items: list } = Folders.parseListing(text, "/home/x/Downloads/", Folders.SHOWN_MAX)
  assert.deepEqual(list[0], { name, path: "/home/x/Downloads/" + name, dir: false, size: 10, ext: "pdf" })
  assert.equal(Folders.fileLabel(name), "b↵⇥hello #%?.PDF")
  assert.equal(Folders.fileUrl(list[0].path), "file:///home/x/Downloads/b%0A%09hello%20%23%25%3F.PDF")
  assert.equal(Folders.folderView("auto", 10), "fan")
  assert.equal(Folders.folderView("auto", 11), "grid")
  assert.equal(Folders.folderView("list", 3), "list")
  assert.equal(Folders.folderView("fan", 3, true), "grid")
  assert.equal(Folders.folderView("auto", 3, true), "grid")
  assert.equal(Folders.folderView("list", 3, true), "list")
  assert.equal(Folders.fileKind(list[0]), "pdf")
  assert.equal(Folders.fileKind(list[1]), "folder")
  assert.equal(Folders.thumbKind(list[0]), "image")
  assert.equal(Folders.thumbKind(list[1]), "")
  assert.equal(Folders.thumbKind({ dir: false, ext: "heic" }), "image")
  assert.equal(Folders.thumbKind({ dir: false, ext: "mkv" }), "video")
  assert.equal(Folders.thumbKind({ dir: false, ext: "zip" }), "")
})

test("invalid folder output never becomes an empty directory or an unsafe path", () => {
  const valid = { name: "file", dir: false, size: 0 }
  const format = (files, count = files.length) => JSON.stringify({ count, failed: false, partial: false, items: files })
  const parse = text => Folders.parseListing(text, "/", 3)
  for (const value of ["", "{}", "bad", format([], 1), format([valid, valid, valid, valid]), " ".repeat(131072) + format([])])
    assert.equal(parse(value).failed, true)
  for (const item of [{ name: "" }, { name: ".." }, { name: "a/\nb" }, { name: "a\0b" }, { name: "a".repeat(256) },
    { dir: 1 }, { size: -1 }, { key: "../evil" }, { key: "a".repeat(32), thumb: "../../outside.png" }])
    assert.equal(parse(format([{ ...valid, ...item }])).failed, true)
  assert.equal(parse(format([])).failed, false)
  assert.equal(parse(format([valid])).items[0].path, "/file")
  assert.equal(Folders.listCommand("/tool", "/folder", "name", 0), null)
  assert.deepEqual(Folders.listCommand("/tool", "/folder\nname", "created", 3).slice(-3), ["/folder\nname", "created", "3"])
})

test("only bounded, regular, uncached inputs need preview work", () => {
  const image = { key: "a".repeat(32), ext: "png", size: 1 }
  assert.equal(Folders.lookKind(image), "image")
  assert.equal(Folders.lookKind({ ...image, key: undefined }), "")
  assert.equal(Folders.lookKind({ ...image, dir: true }), "")
  assert.equal(Folders.lookKind({ ...image, ext: "txt", size: 9 * 1024 ** 2 }), "")
  assert.equal(Folders.thumbKind({ ...image, thumb: "large/example.png" }), "")
  for (const entry of [{ ...image, ext: "constructor" }, { ...image, size: 33 * 1024 ** 2 }]) {
    assert.equal(Folders.lookKind(entry), "")
    assert.equal(Folders.thumbKind(entry), "")
  }
  assert.equal(Folders.fileKind({ ext: "__proto__" }), "file")
})

test("folder rows ignore cache hits but track actual file changes and order", () => {
  const file = { path: "/dir/image.png", dir: false, key: "a".repeat(32), size: 23 }
  const folder = { path: "/dir/child", dir: true, size: 0 }
  const rows = [file, folder]
  assert.ok(Folders.sameFolderRows(rows, [{ ...file, thumb: "local" }, folder]))
  for (const patch of [{ key: "b".repeat(32) }, { size: 12 }, { dir: true }, { path: "/new" }])
    assert.equal(Folders.sameFolderRows(rows, [{ ...file, ...patch }, folder]), false)
  assert.equal(Folders.sameFolderRows(rows, [folder, file]), false)
  assert.equal(Folders.sameFolderRows(rows, [file]), false)
})

test("a dropped folder becomes a new one only if it isn't on the dock", () => {
  const dirs = Folders.folders({ folders: [{ path: "~/Downloads/" }, { path: "/a//./b" }] })
  const add = paths => Folders.newFolder(paths, dirs, "/home/user")
  for (const paths of [null, [], ["/"], ["/home/user/Downloads"], ["/a/b/"], ["/a", "/b"], ["/abc\n"], ["../abc"], ["~/docs"], ["/a/../b"]])
    assert.equal(add(paths), "")
  assert.equal(add(Folders.droppedPaths(["file:///Pr%C3%B3ba%20%20/"])), "/Próba  ")
})

test("editing a visible folder keeps hidden entries, duplicates and unknown keys", () => {
  const raw = JSON.parse('{"folders":[{"path":"~/A","__proto__":{"x":1},"mine":2},{"path":"../bad"},{"path":"~/A"}]}')
  const sorted = Folders.editFolder(raw, 0, { sort: "name" })
  assert.equal(JSON.stringify(sorted), '[{"path":"~/A","__proto__":{"x":1},"mine":2,"sort":"name"},{"path":"../bad"},{"path":"~/A"}]')
  assert.equal(JSON.stringify(Folders.editFolder(raw, 1, null)), '[{"path":"~/A","__proto__":{"x":1},"mine":2},{"path":"../bad"}]')
  assert.equal(Folders.editFolder(raw, 2, null), null)
  assert.equal(raw.folders.length, 3)
})

test("your own folders get the drawing they have in Files", () => {
  const icon = (path, rest) => Folders.folders({ folders: [{ path, ...rest }] })[0].icon
  for (const [path, name] of [["~/Downloads", "folder-download"], ["~/Pictures/", "folder-pictures"], ["/home/sam/Music", "folder-music"],
    ["~/Work", "folder"], ["~/Work/Music", "folder"], ["/mnt/Music", "folder"]]) assert.equal(icon(path), name, path)
  assert.equal(icon("~/Music", { icon: "folder" }), "folder")
  assert.equal(icon("~/Music", { icon: "../x" }), "folder-music")
})
