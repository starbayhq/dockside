import { test } from "node:test"
import assert from "node:assert/strict"
import { chmodSync, existsSync, writeFileSync } from "node:fs"
import { join } from "node:path"
import { missing, shell } from "./shell.mjs"

const svg = fill => `<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32"><rect width="32" height="32" fill="${fill}"/></svg>`

test("an unrelated lookup leaves resolved icon bindings alone, including the fallback", { skip: missing }, async t => {
  const s = await shell(t, `Services.Icons { id: icons; ready: true }
    readonly property var reads: ({ app: 0, fallback: 0 })
    readonly property string app: { reads.app++; return icons.forNames(["first", "alias"]) }
    readonly property string fallback: { reads.fallback++; return icons.forNames(["missing"]) }`, ({ put }) => {
    for (const name of ["first", "application-x-executable"]) put(`.local/share/icons/hicolor/scalable/apps/${name}.svg`, svg("red"))
  }, { XDG_DATA_DIRS: "/nowhere" })
  await s.until('root.app.endsWith("/first.svg?v=0") && root.fallback.endsWith("/application-x-executable.svg?v=0")')
  const before = await s.run("root.reads")
  s.put(".local/state/omarchy/current/icons/other.svg", svg("green"))
  await s.run('icons.source("other")')
  await s.until('icons.files.other?.endsWith("/other.svg")')
  assert.deepEqual(await s.run("root.reads"), before)

  // A previously absent name can still take precedence on a refresh.
  s.put(".local/state/omarchy/current/icons/alias.svg", svg("blue"))
  s.put(".local/state/omarchy/current/icons/missing.svg", svg("blue"))
  await s.run("icons.refresh()")
  await s.until('root.app.endsWith("/alias.svg?v=0") && root.fallback.endsWith("/missing.svg?v=0")')
})

test("one-off names age out without blanking a live icon or forgetting a missing alias", { skip: missing }, async t => {
  const s = await shell(t, `Services.Icons { id: icons; ready: true }
    readonly property string app: icons.forNames(["first", "alias"])
    property int changes: 0
    onAppChanged: changes++`, ({ put }) => {
    put(".local/share/icons/hicolor/scalable/apps/first.svg", svg("red"))
  }, { XDG_DATA_DIRS: "/nowhere" })
  await s.until('root.app.endsWith("/first.svg?v=0")')
  const changes = await s.run("root.changes")
  for (let i = 0; i < 4; i++) {
    await s.run(`Array.from({length:128}, (_, j) => icons.source("unused-${i}-" + j)).length`)
    await s.until(`icons.files["unused-${i}-127"] === ""`)
  }
  assert.equal(await s.run('icons.files["unused-0-0"] === undefined && Object.keys(icons.files).length < 300'), true)
  assert.deepEqual(await s.run(`(() => {
    const finder = icons.data.find(p => p.reading !== undefined)
    return [finder.command.length, finder.reading.size, Object.keys(finder.stdout.paths).length]
  })()`), [0, 0, 0])
  assert.equal(await s.run('icons.files.first.endsWith("/first.svg") && icons.files.alias === ""'), true)
  assert.equal(await s.run("root.changes"), changes)
  s.put(".local/state/omarchy/current/icons/alias.svg", svg("green"))
  await s.run("icons.refresh()")
  await s.until('root.app.endsWith("/alias.svg?v=0")')
})

test("a theme change also refreshes icons whose first lookup is still running", { skip: missing }, async t => {
  const s = await shell(t, `Services.Icons { id: icons; ready: true }`, ({ put }) => {
    put(".local/share/icons/hicolor/scalable/apps/first.svg", svg("red"))
    put(".local/state/omarchy/current/icons/second.svg", svg("blue"))
    // Hold the first result until the theme changes and a second app arrives.
    chmodSync(put("bash", `#!/bin/sh
/usr/bin/bash "$@"
touch "$HOME/looked"
for i in $(seq 1 200); do [ -f "$HOME/release" ] && break; sleep .02; done
`), 0o700)
  }, { XDG_DATA_DIRS: "/nowhere" })
  await s.run('icons.source("first")')
  await t.waitFor(() => assert.ok(existsSync(join(s.home, "looked"))))
  s.put(".local/state/omarchy/current/icons/first.svg", svg("blue"))
  await s.run('icons.refresh(), icons.source("second")')
  s.put("release", "")
  await s.until('["first", "second"].every(n => (icons.files[n] || "").endsWith("/current/icons/" + n + ".svg"))')
})

test("icon names are literal keys and a malformed file URL falls back to the next name", { skip: missing }, async t => {
  const s = await shell(t, `Services.Icons { id: icons; ready: true }`, ({ put }) => {
    for (const name of ["constructor", "__proto__"]) put(`.local/share/icons/hicolor/scalable/apps/${name}.svg`, svg("red"))
  }, { XDG_DATA_DIRS: "/nowhere" })
  for (const name of ["constructor", "__proto__"]) {
    await s.until(`icons.forNames(["file:///bad%zz", "${name}"]).endsWith("/${name}.svg?v=0")`)
  }
  assert.equal(await s.run(`icons.source("file:///a%20b%23.png")`), "file:///a%20b%23.png?v=0")
})

test("icons come from the theme's set, are asked for once, and are drawn again with the theme", { skip: missing }, async t => {
  const env = { XDG_DATA_DIRS: "/nowhere" }
  const s = await shell(t, `Services.Icons { id: icons; ready: true }`, ({ put }) => {
    put(".local/share/icons/hicolor/scalable/apps/own.svg", svg("red"))
    put(".local/share/icons/hicolor/scalable/apps/application-x-executable.svg", svg("gray"))
    put(".local/state/omarchy/current/icons/drawn.svg", svg("blue"))
    put(".local/state/omarchy/current/icons.revision", "1")
  }, env)
  const at = path => "file://" + join(s.home, path)
  await s.run(`icons.source("own"), icons.source("drawn"), icons.source("nothing")`)
  await s.until(`icons.source("own")`, at(".local/share/icons/hicolor/scalable/apps/own.svg") + "?v=0")
  assert.equal(await s.run(`icons.source("drawn")`), at(".local/state/omarchy/current/icons/drawn.svg") + "?v=0")
  assert.deepEqual(await s.run(`[icons.source("nothing"), icons.files.nothing]`), ["", ""])
  // The name the set draws goes before the better one it doesn't draw.
  assert.match(await s.run(`icons.forNames(["own", "drawn"])`), /drawn\.svg/)
  assert.match(await s.run(`icons.forNames(["nothing", "own"])`), /own\.svg/)
  await s.run(`icons.forNames(["nothing"])`)
  await s.until(`/x-executable/.test(icons.forNames(["nothing"]))`)
  // A file goes as it is, with what an address needs encoded.
  assert.equal(await s.run(`icons.source("/a b#.png")`), "file:///a%20b%23.png?v=0")
  // Omarchy draws the set again in place, and says so in this file. It writes
  // that in place too, which can count as one change or two.
  s.put(".local/state/omarchy/current/icons/own.svg", svg("green"))
  s.put(".local/state/omarchy/current/icons.revision", "2")
  await s.until(`icons.source("own").replace(/[1-9]\\d*$/, "new")`, at(".local/state/omarchy/current/icons/own.svg") + "?v=new")
})

test("a set for the dock alone is drawn, kept when that fails, and left again", { skip: missing }, async t => {
  const env = { XDG_DATA_DIRS: "/nowhere" }
  const s = await shell(t, `Services.Icons { id: icons }`, ({ home, put }) => {
    put("omarchy-theme-set-templates", "#!/bin/sh\nexit 0\n")
    chmodSync(join(home, "omarchy-theme-set-templates"), 0o700)
    put(".config/omarchy/icons/mine/app.svg", svg("red"))
    put(".local/state/omarchy/current/icons/app.svg", svg("blue"))
  }, env)
  await s.run(`icons.source("app")`)
  await s.until(`/current\\/icons\\/app/.test(icons.source("app"))`)
  await s.run(`icons.listSets()`)
  await s.until(`icons.sets.indexOf("mine") >= 0 && icons.sets.indexOf("original") >= 0`)
  await s.run(`icons.set = "mine"`)
  await new Promise(done => setTimeout(done, 200))
  assert.deepEqual(await s.run("icons.own"), {}, "nothing is drawn before the dock shows")
  await s.run(`icons.ready = true`)
  await s.until(`/dockside\\/icons\\/mine\\/app\\.svg/.test(icons.source("app"))`)
  assert.equal(await s.run(`icons.draws("app")`), true)
  await s.until("icons.data.filter(p => p.stdout?.paths).every(p => !Object.keys(p.stdout.paths).length)")
  // An empty picture: the last good drawing stays.
  writeFileSync(join(s.home, ".config/omarchy/icons/mine/app.svg"), "")
  await s.run(`icons.draw()`)
  await new Promise(done => setTimeout(done, 300))
  assert.match(await s.run(`icons.source("app")`), /dockside\/icons\/mine\/app\.svg/)
  await s.run(`icons.set = ""`)
  assert.match(await s.run(`icons.source("app")`), /current\/icons\/app\.svg/)
})

test("a failed or superseded icon leaves the last one up and releases the back buffer", { skip: missing }, async t => {
  const s = await shell(t, `Ui.SmoothIcon {
    id: icon; width: 32; height: 32
    pixels: QtObject {
      property bool measured: false
      function lookup(image) { return !measured && String(image.source).endsWith("/two.svg") ? undefined : null }
    }
  }
  property var front: icon.children[icon.frontA ? 0 : 1]
  property var back: icon.children[icon.frontA ? 1 : 0]`, ({ put }) => {
    put("one.svg", svg("red")); put("two.svg", svg("blue")); put("bad.svg", "<svg/>")
  })
  const show = name => s.run(`icon.source = "file://" + Quickshell.env("HOME") + "/${name}.svg", 0`)
  const shown = "[root.front.status === Image.Ready, String(root.front.source).split('/').pop()]"
  await show("one")
  await s.until(shown, [true, "one.svg"])
  await show("bad")
  await s.until("root.back.status === Image.Error")
  assert.deepEqual(await s.run(shown), [true, "one.svg"])
  // The replacement has decoded but is still waiting for its optical fit.
  await show("two")
  await s.until("root.back.status === Image.Ready && root.back.fit === undefined")
  await show("one")
  assert.equal(await s.run("String(root.back.source)"), "")
  await s.run("icon.pixels.measured = true")
  assert.deepEqual(await s.run(shown), [true, "one.svg"])
  await show("two")
  await s.until(shown, [true, "two.svg"])
  await s.run(`icon.source = ""`)
  assert.deepEqual(await s.run("[String(icon.children[0].source), String(icon.children[1].source)]"), ["", ""])
})
