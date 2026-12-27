// Rules every file of the plugin keeps, checked in its text.
import { test } from "node:test"
import assert from "node:assert/strict"
import { existsSync, readdirSync } from "node:fs"
import { source } from "./load.mjs"

const root = new URL("../", import.meta.url)
const inside = dir => readdirSync(new URL(dir, root), { recursive: true, withFileTypes: true })
  .filter(f => f.isFile()).map(f => (f.parentPath + "/" + f.name).slice(root.pathname.length).replace(/^\/|\/\//g, m => m === "//" ? "/" : ""))
const qml = ["Dockside.qml", ...inside("services"), ...inside("ui")].filter(f => f.endsWith(".qml"))
const code = [...qml, ...inside("core")].map(f => [f, source(f)])
const shipped = ["manifest.json", ...code.map(([f]) => f), ...inside("ui").filter(f => f.endsWith("qmldir")),
  ...inside("scripts"), ...inside("hooks"), ...inside("i18n")]
const en = JSON.parse(source("i18n/en.json"))

test("names of files, windows and pages are shown as they are, never as markup", () => {
  let texts = 0
  for (const [file, src] of code) {
    // Only the item's own properties, not those of an item inside it.
    for (const item of src.matchAll(/\b(?:Text|TextEdit)\s*\{([^{}]*)/g)) {
      texts++
      assert.match(item[1], /\btextFormat:\s*Text(?:Edit)?\.PlainText\b/, file + ":" + src.slice(0, item.index).split("\n").length)
    }
    assert.doesNotMatch(src, /Text(?:Edit)?\.(?:StyledText|RichText|AutoText|MarkdownText)\b/, file)
  }
  assert.ok(texts)
})

test("what comes from outside reaches a program as an argument, never as code", () => {
  for (const [file, src] of code) {
    assert.doesNotMatch(src, /\b(?:eval|Function|Qt\.createQmlObject)\s*\(/, file)
    // A shell script is one fixed text, followed by its arguments.
    for (const call of src.matchAll(/"(?:ba|z)?sh",\s*"-[a-z]*c",\s*(.*)/g)) assert.match(call[1], /^(?:'[^'\\]*'|"[^"\\]*"), /, file)
  }
})

test("the types of a folder are listed in its qmldir", () => {
  for (const dir of ["ui", "ui/folders"]) {
    const files = readdirSync(new URL(dir, root)).filter(f => f.endsWith(".qml")).sort()
    const listed = [...source(dir + "/qmldir").matchAll(/^(?:singleton )?(\w+) 1\.0 (\w+\.qml)$/gm)]
    assert.deepEqual(listed.map(l => l[2]).sort(), files, dir)
    for (const [, type, file] of listed) assert.equal(type + ".qml", file)
  }
})

test("every file of the plugin is used", () => {
  const all = [...code.map(([, src]) => src), source("manifest.json"), source("docs/agent-badges.md")].join("\n")
  for (const file of [...qml, ...inside("core"), ...inside("scripts"), ...inside("hooks")]) {
    const name = file.split("/").at(-1)
    // A singleton is used through its members. Don't mistake QuickLook.qml
    // for a reference to Look.qml when a popup is loaded by filename.
    if (new RegExp(`\\b${name.replaceAll(".", "\\.")}\\b`).test(all)) continue
    assert.ok(name.endsWith(".qml"), file)
    const usage = /^pragma Singleton$/m.test(source(file)) ? "\\." : "\\{"
    assert.match(all, new RegExp(`\\b${name.slice(0, -4)}\\s*${usage}`), file)
  }
})

test("each translation has exactly the English keys and placeholders", () => {
  for (const file of inside("i18n").filter(f => f !== "i18n/en.json")) {
    const other = JSON.parse(source(file))
    assert.deepEqual(Object.keys(other).sort(), Object.keys(en).sort(), file)
    const holes = s => (s.match(/%\d/g) || []).sort().join()
    for (const key of Object.keys(en)) assert.equal(holes(other[key]), holes(en[key]), `${file}: ${key}`)
  }
})

test("each text the dock asks for exists, and each one that exists is asked for", () => {
  const all = code.map(([, src]) => src).join("\n")
  const asked = [...all.matchAll(/\bt\("([a-zA-Z0-9.]+)"/g)].map(m => m[1])
  assert.ok(asked.length > 10)
  // A name put together at run time ("settings.page." + id) needs one that starts like it.
  for (const key of asked) assert.ok(key.endsWith(".") ? Object.keys(en).some(k => k.startsWith(key)) : key in en, key)
  const starts = [...all.matchAll(/"([a-z][a-zA-Z0-9]*\.(?:[a-zA-Z0-9]+\.)*)"/g)].map(m => m[1])
  for (const key of Object.keys(en))
    assert.ok(all.includes(`"${key}"`) || starts.some(s => key.startsWith(s)), "never shown: " + key)
})

test("other software knows the dock by Dockside's names", () => {
  const manifest = JSON.parse(source("manifest.json"))
  assert.equal(manifest.id, "starbay.dockside")
  assert.equal(manifest.name, "Dockside")
  assert.ok(existsSync(new URL(manifest.entryPoints.overlay, root)))
  const all = code.map(([, src]) => src).join("\n")
  assert.match(source("Dockside.qml"), /target: "dockside"/)
  assert.match(source("Dockside.qml"), /appid: "dockside"/)
  for (const space of ["dockside", "dockside-overlay", "dockside-settings"]) assert.match(all, new RegExp(`WlrLayershell\\.namespace: "${space}"`))
  assert.match(source("hooks/agent-hook"), /omarchy-shell dockside agent /)
})

test("the version is the same everywhere", () => {
  const latest = source("CHANGELOG.md").match(/^## \[?(\d+\.\d+\.\d+)/m)
  assert.equal(JSON.parse(source("manifest.json")).version, latest?.[1])
  // The one that runs, to compare with the one that is installed.
  assert.equal(source("Dockside.qml").match(/property string version: "(.+)"/)?.[1], latest?.[1])
})
