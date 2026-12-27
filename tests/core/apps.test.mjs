import { test } from "node:test"
import assert from "node:assert/strict"
import { core } from "../load.mjs"

const Apps = core("Apps")

function resolver(entries, heuristicLookup = () => null) {
  return Apps.create({ applications: { values: entries }, heuristicLookup })
}

test("Quickshell owns exact classes, including shared web hosts and JetBrains IDEs", () => {
  const gmail = { id: "Gmail", startupClass: "chrome-mail.google.com__-Default" }
  const work = { id: "Work", startupClass: "chrome-mail.google.com__mail_u_1-Default" }
  const idea = { id: "jetbrains-idea-ce", startupClass: "jetbrains-idea" }
  const goland = { id: "jetbrains-goland", startupClass: "jetbrains-goland" }
  const entries = [work, gmail, goland, idea]
  const key = resolver(entries, id => entries.find(e => e.startupClass === id))
  assert.equal(key(gmail.startupClass), "Gmail")
  assert.equal(key(idea.startupClass), "jetbrains-idea-ce")
  assert.equal(key("jetbrains"), "jetbrains")
  assert.equal(key("chrome-mail.google.com__compose-Default"), "chrome-mail.google.com__compose-Default")
})

test("only a unique launcher on the entire web host owns another path", () => {
  const zoom = { id: "Zoom", startupClass: "chrome-app.zoom.us__wc_home-Default" }
  const meeting = "chrome-app.zoom.us__wc_join_123-Default"
  const key = resolver([zoom, { id: "Browser", command: ["browser", "https://app.zoom.us"] }])
  assert.equal(key(meeting), "Zoom")
  for (const id of ["chrome-zoom.us__wc-Default", "chrome-app.zoom.us.example__-Default",
    "chrome-app.zoom.us", "app.zoom.us", "google-chrome", "chrome-__wc-Default"])
    assert.equal(key(id), id)

  const malformed = resolver([{ id: "Broken", startupClass: "chrome-https___app.zoom.us-Default" }])
  assert.equal(malformed("chrome-https___mail.example-Default"), "chrome-https___mail.example-Default")

  const other = { id: "Personal", startupClass: "chrome-app.zoom.us__personal-Default" }
  const third = { id: "Work", startupClass: "chrome-app.zoom.us__work-Default" }
  for (const entries of [[zoom, other], [other, zoom], [other, zoom, third]])
    assert.equal(resolver(entries)(meeting), meeting)
})

test("single-label web hosts require a valid and unambiguous Chromium class", () => {
  const site = { id: "Work", startupClass: "chrome-intranet__home-Default" }
  const other = { id: "HR", startupClass: "chrome-intranet__hr-Default" }
  const meeting = "chrome-INTRANET__meeting-Default"
  assert.equal(resolver([site])(meeting), "Work")
  assert.equal(resolver([site, other])(meeting), meeting)
  for (const host of ["", "-host", "host-", "a..b", "host_name", "https_", "http_", ".local"]) {
    const id = "chrome-" + host + "__page-Default"
    assert.equal(resolver([{ ...site, startupClass: "chrome-" + host + "__home-Default" }])(id), id)
  }
})

test("Omarchy terminal commands use the basename and exact app-id flags take priority", () => {
  const nvim = { id: "Neovim", command: ["/usr/bin/nvim", "-f"], runInTerminal: true }
  const cli = { id: "CLI", command: ["xdg-terminal-exec", "--app-id=org.omarchy.nvim", "-e", "nvim"] }
  const key = resolver([nvim, { id: "GUI", command: ["nvim"], runInTerminal: false },
    { id: "Other", command: ["terminal", "--app-id", "org.example.Tool"] },
    { id: "Echo", command: ["echo", "message --app-id=demo"] }])
  assert.equal(key("org.omarchy.nvim"), "Neovim")
  assert.equal(key("org.example.Tool"), "Other")
  for (const id of ["nvim", "org.omarchy.nvi", "org.example.Toolbox", "demo"])
    assert.equal(key(id), id)
  assert.equal(resolver([nvim, cli])("org.omarchy.nvim"), "CLI")
  assert.equal(resolver([cli], () => nvim)("org.omarchy.nvim"), "Neovim")
  assert.equal(resolver([cli, { ...cli, id: "Other CLI" }, nvim])("org.omarchy.nvim"), "org.omarchy.nvim")
  assert.equal(resolver([nvim, { ...nvim, id: "Vim" }])("org.omarchy.nvim"), "org.omarchy.nvim")
})

test("kept Terminal and Browser claim their launched windows unless an app has its own pin", () => {
  const foot = { id: "foot", categories: ["System", "TerminalEmulator"] }
  const web = { id: "web", categories: ["Network", "WebBrowser"] }
  const editor = { id: "editor", categories: ["TextEditor"] }
  const desktop = {
    applications: { values: [foot, web, editor] },
    heuristicLookup: id => id === "foot-client" ? foot : null,
    byId: key => [foot, web, editor].find(e => e.id === key)
  }
  const resolve = Apps.create(desktop)
  const pins = ["omarchy-terminal", "omarchy-browser"]
  const key = Apps.withPins(desktop, resolve, pins)
  assert.equal(key("foot-client"), "omarchy-terminal")
  assert.equal(key("web"), "omarchy-browser")
  for (const id of ["editor", "missing", "omarchy-terminal", "omarchy-browser"]) assert.equal(key(id), id)
  const separate = Apps.withPins(desktop, resolve, [...pins, "foot", "web"])
  assert.equal(separate("foot-client"), "foot")
  assert.equal(separate("web"), "web")
  assert.equal(Apps.withPins(desktop, resolve, ["omarchy-browser"])("foot-client"), "foot")
  assert.equal(Apps.withPins(desktop, resolve, ["foot"]), resolve)
})

test("Steam shortcuts match the full game number from a launch argument, id or icon", () => {
  const key = resolver([
    { id: "Portal", command: ["steam", "steam://rungameid/400"], icon: "steam_icon_99" },
    { id: "Portal 2", command: ["flatpak", "run", "com.valvesoftware.Steam", "steam://run/620//"] },
    { id: "Dota", command: ["/usr/bin/steam", "-applaunch", "570"] },
    { id: "Counter-Strike", icon: "/games/steam_icon_730.png" },
    { id: "steam_icon_440" },
    { id: "Invalid", command: ["steam", "steam://run/123oops"] },
    { id: "Unknown", icon: "unrelated_steam_icon_23" }
  ])
  assert.equal(key("steam_app_400"), "Portal")
  assert.equal(key("steam_icon_620"), "Portal 2")
  assert.equal(key("steam_app_570"), "Dota")
  assert.equal(key("steam_app_730"), "Counter-Strike")
  assert.equal(key("steam_app_440"), "steam_icon_440")
  for (const id of ["steam_app_40", "steam_app_99", "steam_app_123", "steam_app_23", "steam_app_730x"])
    assert.equal(key(id), id)
})

test("Flatpak -applaunch belongs only to a game launched by Steam itself", () => {
  const command = ["flatpak", "run", "com.valvesoftware.Steam", "-applaunch", "400"]
  const game = { id: "Portal", command }
  const client = { id: "com.valvesoftware.Steam" }
  assert.equal(resolver([game], () => client)("steam_app_400"), "Portal")
  assert.equal(resolver([game], () => game)("steam"), "steam")
  assert.equal(resolver([{ ...client, command }])("steam_app_400"), "steam_app_400")
  const options = ["--branch=stable", "--arch=x86_64", "--command=/app/bin/steam", "--file-forwarding"]
  for (const flags of [options, ["--arch", "x86_64", "--command", "steam", "--branch", "stable"]]) {
    const args = ["/usr/bin/flatpak", "run", ...flags, ...command.slice(2)]
    assert.equal(resolver([{ ...game, command: args }])("steam_app_400"), "Portal")
  }
  for (const args of [command.with(0, "myflatpak"), command.with(1, "list"),
    command.with(2, "com.valvesoftware.Steam.Other"), command.with(4, "400x"),
    ["flatpak", "run", ...options, "org.example.Other", ...command.slice(2)],
    ["flatpak", "run", ...options, ...command.with(2, "com.valvesoftware.Steam.Other").slice(2)],
    ["flatpak", "run", "--command", ...command.slice(2)],
    ["flatpak", "run", "--unknown=steam", ...command.slice(2)],
    [...command.slice(0, 3), "unrelated", ...command.slice(3)]])
    assert.equal(resolver([{ ...game, command: args }])("steam_app_400"), "steam_app_400")
})

test("Steam games and the client cannot claim one another, even via a misleading class", () => {
  const game = { id: "Portal", icon: "steam_icon_400" }
  for (const client of [{ id: "steam" }, { id: "com.valvesoftware.Steam" }]) {
    const key = resolver([client, game], id => id === "steam" ? game : client)
    assert.equal(key("steam"), "steam")
    assert.equal(key("steam_app_400"), "Portal")
    assert.equal(key("steam_app_620"), "steam_app_620")
    assert.equal(resolver([client, game], () => client)("steam"), client.id)
    assert.equal(resolver([{ ...client, icon: game.icon }])("steam_app_400"), "steam_app_400")
  }
  assert.equal(resolver([game], () => game)("steam_app_620"), "steam_app_620")
  assert.equal(resolver([game, { ...game, id: "Duplicate" }])("steam_app_400"), "steam_app_400")
})

test("one lazy index per revision, including bounded misses and same-size replacements", () => {
  let scans = 0, lookups = 0
  let entries = [{ id: "Mail", startupClass: "chrome-mail.example__-Default" }]
  const desktop = {
    applications: { get values() { scans++; return entries } },
    heuristicLookup(id) { lookups++; return entries.find(e => e.startupClass === id) }
  }
  const inbox = "chrome-mail.example__-Default"
  const compose = "chrome-mail.example__compose-Default"
  const key = Apps.create(desktop)
  assert.equal(key(inbox), "Mail")
  assert.equal(key(inbox), "Mail")
  assert.equal(scans, 0)
  for (let n = 0; n < 100; n++) {
    assert.equal(key(compose), "Mail")
    assert.equal(key("org.omarchy.nvim"), "org.omarchy.nvim")
    assert.equal(key("constructor"), "constructor")
  }
  assert.equal(lookups, 4)
  assert.equal(scans, 1)
  // One-off window classes must not accumulate for the lifetime of the shell.
  for (let n = 0; n < 600; n++) key("temporary-" + n)
  assert.equal(key("temporary-599"), "temporary-599")
  assert.equal(lookups, 604)
  assert.equal(key(compose), "Mail")
  assert.equal(lookups, 605)
  assert.equal(scans, 1)
  entries = [{ id: "Neovim", command: ["nvim"], runInTerminal: true }]
  const refreshed = Apps.create(desktop)
  assert.equal(refreshed(inbox), inbox)
  assert.equal(refreshed(compose), compose)
  assert.equal(refreshed("org.omarchy.nvim"), "Neovim")
  assert.equal(scans, 2)
})

test("an app's icon is looked for under the names icon sets give it", () => {
  assert.deepEqual(Apps.iconNames("/x/T3.png", "com.t3tools.T3Code"), ["/x/T3.png", "com.t3tools.T3Code", "t3code", "com.t3tools.t3code"])
  assert.deepEqual(Apps.iconNames("", "unlost"), ["unlost"])
  assert.deepEqual(Apps.iconNames("Spotify", "Spotify"), ["Spotify", "spotify"])
})
