import { test } from "node:test"
import assert from "node:assert/strict"
import { chmodSync, writeFileSync } from "node:fs"
import { join } from "node:path"
import { missing, shell } from "./shell.mjs"

const svg = fill => `<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32"><rect width="32" height="32" fill="${fill}"/></svg>`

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
  // An empty picture: the last good drawing stays.
  writeFileSync(join(s.home, ".config/omarchy/icons/mine/app.svg"), "")
  await s.run(`icons.draw()`)
  await new Promise(done => setTimeout(done, 300))
  assert.match(await s.run(`icons.source("app")`), /dockside\/icons\/mine\/app\.svg/)
  await s.run(`icons.set = ""`)
  assert.match(await s.run(`icons.source("app")`), /current\/icons\/app\.svg/)
})

test("an icon that can't be read leaves the last one up", { skip: missing }, async t => {
  const s = await shell(t, `Ui.SmoothIcon { id: icon; width: 32; height: 32 }
  property var front: icon.children[icon.frontA ? 0 : 1]`, ({ put }) => {
    put("one.svg", svg("red")); put("two.svg", svg("blue")); put("bad.svg", "<svg/>")
  })
  const show = name => s.run(`icon.source = "file://" + Quickshell.env("HOME") + "/${name}.svg", 0`)
  const shown = "[root.front.status === Image.Ready, String(root.front.source).split('/').pop()]"
  await show("one")
  await s.until(shown, [true, "one.svg"])
  await show("bad")
  await s.until("icon.children[icon.frontA ? 1 : 0].status === Image.Error")
  assert.deepEqual(await s.run(shown), [true, "one.svg"])
  await show("two")
  await s.until(shown, [true, "two.svg"])
  await s.run(`icon.source = ""`)
  assert.deepEqual(await s.run("[String(icon.children[0].source), String(icon.children[1].source)]"), ["", ""])
})
