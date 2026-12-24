// scripts/find-icons.sh and scripts/icon-set.sh, with a home folder of their own.
import { test } from "node:test"
import assert from "node:assert/strict"
import { spawnSync } from "node:child_process"
import { mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, statSync, symlinkSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { dirname, join } from "node:path"
import { fileURLToPath } from "node:url"

const root = fileURLToPath(new URL("../../", import.meta.url))
const svg = fill => `<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32"><rect width="32" height="32" fill="${fill}"/></svg>`

function fixture(t) {
  const home = mkdtempSync(join(tmpdir(), "dockside-icons-"))
  t.after(() => rmSync(home, { recursive: true, force: true }))
  const env = { HOME: home, XDG_CACHE_HOME: home, OMARCHY_PATH: home, PATH: home + ":/usr/bin", XDG_DATA_DIRS: join(home, "system") }
  const put = (path, text = "x") => {
    mkdirSync(dirname(join(home, path)), { recursive: true })
    writeFileSync(join(home, path), text)
    return join(home, path)
  }
  const run = (script, ...args) => spawnSync("bash", [join(root, "scripts", script), ...args], { env, encoding: "utf8", timeout: 10000 })
  const found = (...names) => Object.fromEntries(run("find-icons.sh", ...names).stdout.split("\n").filter(Boolean).map(l => l.split("\t")))
  return { home, put, run, found }
}

test("an icon the theme draws goes first, then the user's, the system's, and SVG before PNG", t => {
  const { put, found } = fixture(t)
  const system = put("system/icons/hicolor/scalable/apps/app.svg")
  assert.deepEqual(found("app"), { app: system })
  const user = put(".local/share/icons/hicolor/scalable/apps/app.svg")
  assert.deepEqual(found("app"), { app: user })
  put(".local/share/icons/hicolor/256x256/apps/app.png")
  assert.deepEqual(found("app"), { app: user })
  const drawn = put(".local/state/omarchy/current/icons/app.svg")
  assert.deepEqual(found("app"), { app: drawn })
})

test("the picture that fits is taken: the smallest from 128 pixels up, else the largest", t => {
  const { put, found } = fixture(t)
  const png = (size, name) => put(`system/icons/hicolor/${size}x${size}/apps/${name}.png`)
  png(32, "small"); png(48, "small")
  png(64, "large"); png(256, "large"); png(512, "large"); png(1024, "large")
  const names = found("small", "large", "none")
  assert.match(names.small, /\/48x48\//)
  assert.match(names.large, /\/256x256\//)
  assert.equal("none" in names, false)
})

test("a name never becomes a path or a pattern", t => {
  const { put, found, home } = fixture(t)
  put("system/icons/hicolor/scalable/apps/app.svg")
  put("secret.svg")
  assert.deepEqual(found("a*", "a?p", "[a]pp", "../../../../../secret", join(home, "secret"), "a\tb", ""), {})
  assert.equal("web app" in found("web app"), false)
  put("system/icons/hicolor/scalable/apps/web app.svg")
  assert.match(found("web app")["web app"], /web app\.svg$/)
})

test("a set is drawn for the dock alone, and a failure keeps the last one", t => {
  const { home, put, run } = fixture(t)
  put("omarchy-theme-set-templates", `#!/bin/bash
for icon in "$4"/*.svg.tpl; do name=\${icon##*/}; [[ $name == bad* ]] || cp "$icon" "$3/\${name%.tpl}"; done 2>/dev/null
exit 0
`)
  spawnSync("chmod", ["700", join(home, "omarchy-theme-set-templates")])
  const cache = join(home, "dockside/icons")
  const drawn = name => readFileSync(join(cache, "test", name + ".svg"), "utf8")

  put("icons/test/one.svg", svg("red"))
  put("icons/test/two.svg.tpl", svg("blue"))
  const lines = run("icon-set.sh", "test")
  assert.equal(lines.status, 0, lines.stderr)
  assert.deepEqual(lines.stdout.trim().split("\n"), ["one", "two"].map(n => `${n}\t${join(cache, "test", n + ".svg")}`))
  assert.equal(drawn("two"), svg("blue"))
  assert.equal(statSync(cache).mode & 0o777, 0o700)

  // The user's own drawing wins over the built-in one of the same name.
  put(".config/omarchy/icons/test/one.svg", svg("green"))
  assert.equal(run("icon-set.sh", "test").status, 0)
  assert.equal(drawn("one"), svg("green"))

  // An empty file, or a template that was not drawn.
  for (const file of ["one.svg", "bad.svg.tpl"]) {
    const path = put("icons/test/" + file, "")
    rmSync(join(home, ".config/omarchy/icons/test"), { recursive: true, force: true })
    assert.equal(run("icon-set.sh", "test").status, 1, file)
    assert.equal(drawn("one"), svg("green"))
    if (file === "bad.svg.tpl") rmSync(path)
    else put("icons/test/one.svg", svg("red"))
  }
  assert.deepEqual(readdirSync(cache), ["test"])

  // Nothing is written through a link, or by a name that is a path.
  symlinkSync(join(cache, "test"), join(cache, "link"))
  for (const name of ["link", "../test", "", "/tmp"]) assert.equal(run("icon-set.sh", name).status, 1, name)
  assert.equal(drawn("one"), svg("green"))
})

test("the sets to pick from are Omarchy's, the user's and each app's own", t => {
  const { put, run } = fixture(t)
  put("icons/mono/a.svg"); put("icons/papercraft/a.svg"); put(".config/omarchy/icons/mine/a.svg"); put(".config/omarchy/icons/mono/a.svg")
  assert.deepEqual(run("icon-set.sh", "list").stdout.trim().split("\n"), ["mine", "mono", "original", "papercraft"])
})

test("Papercraft darkens the waves of Omarchy's Spotify icon, never the user's own", t => {
  const { home, put, run } = fixture(t)
  put("omarchy-theme-set-templates", `#!/bin/bash
for icon in "$4"/*.svg.tpl; do name=\${icon##*/}; cp "$icon" "$3/\${name%.tpl}"; done
`)
  spawnSync("chmod", ["700", join(home, "omarchy-theme-set-templates")])
  const paper = svg("{{ icon_paper }}")
  for (const name of ["spotify-client", "omarchy-spotify", "other"]) put(`icons/papercraft/${name}.svg.tpl`, paper)
  const drawn = name => readFileSync(join(home, "dockside/icons/papercraft", name + ".svg"), "utf8")
  assert.equal(run("icon-set.sh", "papercraft").status, 0)
  for (const name of ["spotify-client", "omarchy-spotify"]) assert.equal(drawn(name), svg("#121212"))
  assert.equal(drawn("other"), paper)
  put(".config/omarchy/icons/papercraft/spotify-client.svg", svg("green"))
  assert.equal(run("icon-set.sh", "papercraft").status, 0)
  assert.equal(drawn("spotify-client"), svg("green"))
})
