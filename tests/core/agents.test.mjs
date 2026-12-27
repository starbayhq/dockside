import { test } from "node:test"
import assert from "node:assert/strict"
import { core } from "../load.mjs"

const Windows = core("Windows")
const Agents = core("Agents")

const win = (key, ws, extra = {}) => ({ key, ws, address: key + ws, focused: false, ...extra })

test("agents land on the nearest window up their process tree", () => {
  const windows = [{ address: "term", pid: 50 }, { address: "outer", pid: 10 }]
  const agents = {
    s1: { state: "working", pids: [70, 60, 50, 10] },
    s2: { state: "waiting", pids: [80, 50] },
    s3: { state: "done", pids: [90, 10] },
    s4: { state: "working", pids: [99] }
  }
  const byWindow = Agents.agentWindows(agents, Agents.agentOwners(windows))
  assert.deepEqual(byWindow, { term: "waiting", outer: "done" })
  const info = Agents.agentInfo(null, windows, byWindow)
  assert.equal(Agents.agentSummary(windows, info).state, "waiting")
  assert.equal(Agents.agentSummary([], info).state, "")
})

test("shared window PIDs never guess a process, herdr pane or hook owner", () => {
  const outer = { address: "outer", pid: 10 }
  const a = { address: "a", pid: 20, focused: true }
  const b = { address: "b", pid: 20 }
  const inner = { address: "inner", pid: 30 }
  const windows = [outer, a, b, inner]
  const shared = { state: "done", pids: [70, 20, 10] }
  const nested = { state: "done", pids: [80, 30, 20, 10] }
  const agents = { shared, nested, outer: { state: "done", pids: [10] } }
  const scan = Agents.parseAgentScan(JSON.stringify({
    procs: { 20: "claude" }, herdr: { 20: "default" },
    sessions: { default: [{ agent: "codex", agent_status: "blocked", pane_id: "w1:p1" }] }
  }))
  for (const list of [windows, windows.toReversed()]) {
    assert.deepEqual(Agents.agentScanArgs(Agents.agentOwners(list), true, true), ["10", "30", "--skip", "20"])
    assert.deepEqual(Agents.agentWindows(agents, Agents.agentOwners(list)), { inner: "done", outer: "done" })
    assert.deepEqual(Agents.agentInfo(scan, list, {}), {})
    assert.equal(Agents.acknowledgeAgents(agents, list, "a"), agents)
    const remaining = Agents.acknowledgeAgents(agents, list, "outer")
    assert.equal(Object.getPrototypeOf(remaining), null)
    assert.deepEqual({ ...remaining }, { shared, nested })
  }
  assert.deepEqual(Agents.agentWindows({ shared }, Agents.agentOwners([outer, b])), { b: "done" })
  assert.equal(Agents.agentInfo(scan, [outer, b], {}).b.rows[0].address, "b")
})

test("agent scans respect settings and leave T3 Code to its own threads", () => {
  const t = { address: "t", pid: 31, key: "com.t3tools.T3Code" }
  const u = { address: "u", pid: 31, key: "t3code" }
  const a = { address: "a", pid: 20 }
  assert.deepEqual(Agents.agentScanArgs(Agents.agentOwners([t, u]), true, true), [])
  assert.deepEqual(Agents.agentScanArgs(Agents.agentOwners([a, t]), false, false), [])
  assert.deepEqual(Agents.agentScanArgs(Agents.agentOwners([a, t]), true, false), ["--status-only", "20", "--skip", "31"])
  assert.deepEqual(Agents.agentScanArgs(Agents.agentOwners([t, a]), false, true), ["--icons-only", "20", "--skip", "31"])
  const scan = { procs: { 31: "codex" }, herdr: { 31: "other" },
    sessions: { other: [{ agent: "claude", agent_status: "blocked" }] },
    t3: [{ title: "Work", run: "running" }] }
  const info = Agents.agentInfo(scan, [t, u], {})
  assert.equal(info.t.agent, "")
  assert.equal(info.u.state, "working")
  assert.equal(Agents.agentSummary([t, u], info).count, 1)
})

test("only known T3 Code ids receive thread data, including totals outside the menu", () => {
  const app = { address: "t", pid: 31, key: "com.t3tools.T3Code" }
  const web = { address: "w", pid: 32, key: "chrome-t3code.example__home" }
  const windows = [app, web]
  for (const id of ["T3Code", "com.t3tools.T3Code", "t3code.desktop"]) assert.ok(Agents.isT3Code(id))
  for (const id of [web.key, "not-t3code", "t3code.dev", "com.t3tools.T3Code.other"])
    assert.equal(Agents.isT3Code(id), false)
  assert.deepEqual(Agents.agentScanArgs(Agents.agentOwners(windows), true, true), ["32", "--skip", "31"])
  assert.deepEqual(Agents.agentWindows({ hook: { state: "working", pids: [31, 32] } }, Agents.agentOwners(windows)), {})
  const t3 = Array.from({ length: 12 }, (_, i) => ({ title: "Work " + i, run: "running" }))
  t3[0].strongest = 3
  t3[0].workingCount = 15
  const info = Agents.agentInfo(Agents.parseAgentScan(JSON.stringify({ t3 })), windows, {})
  assert.equal(info.w, undefined)
  assert.equal(info.t.state, "waiting")
  assert.equal(info.t.count, 15)
  assert.equal(info.t.rows.length, 8)
  assert.ok(info.t.rows.every(row => row.address === "t" && row.state === "working"))
})

test("grouped terminals open the herdr menu belonging to the strongest badge", () => {
  const a = { address: "a", pid: 10 }, b = { address: "b", pid: 20 }
  const info = Agents.agentInfo({
    procs: {}, herdr: { 10: "one", 20: "two" },
    sessions: {
      one: [{ agent: "claude", agent_status: "working", pane_id: "w1:p1" }],
      two: [{ agent: "pi", agent_status: "blocked", pane_id: "w2:p1" }]
    }
  }, [a, b], {})
  for (const list of [[a, b], [b, a]]) {
    const result = Agents.agentSummary(list, info)
    assert.equal(result.agent, "pi")
    assert.equal(result.state, "waiting")
    assert.deepEqual(result.rows, [{ agent: "pi", text: "pi", state: "waiting", session: "two", pane: "w2:p1", address: "b" }])
  }
})

test("herdrState and t3ThreadState map agent states to dock badges", () => {
  assert.equal(Agents.herdrState("working"), "working")
  assert.equal(Agents.herdrState("blocked"), "waiting")
  assert.equal(Agents.herdrState("done"), "done")
  assert.equal(Agents.herdrState("idle"), "")
  const t = (o) => Agents.t3ThreadState({ run: "completed", pending: 0, completedAt: "2026-12-11T10:00:00Z", lastVisitedAt: "2026-12-11T09:00:00Z", settledAt: null, ...o })
  assert.equal(t({ run: "running" }), "working")
  assert.equal(t({ run: "running", pending: 1 }), "waiting")
  assert.equal(t({}), "done")
  assert.equal(t({ lastVisitedAt: "2026-12-11T10:00:01Z" }), "")
  assert.equal(t({ settledAt: "2026-12-11T10:05:00Z" }), "")
  assert.equal(t({ run: "failed" }), "waiting")
  assert.equal(t({ run: "interrupted" }), "")
  assert.equal(t({ run: null, completedAt: null }), "")
})

test("a prepared T3 snapshot shares artwork while keeping each window's menu targets", () => {
  const t3 = Array.from({ length: 12 }, (_, id) => ({ id, project: "Dockside", run: "running" }))
  const threads = Agents.threadSummary(t3)
  const app = { address: "t", pid: 31, key: "t3code" }
  const windows = [app, { ...app, address: "u" }]
  const info = Agents.agentInfo({ threads }, windows, {})
  assert.deepEqual(info, Agents.agentInfo({ t3 }, windows, {}))
  assert.equal(info.t.count, 12)
  assert.equal(info.t.rows.length, 8)
  assert.equal(info.t.rows[0].projectIcon, info.u.rows[0].projectIcon)
  assert.equal(info.u.rows[0].address, "u")
})

test("pending T3 decisions outrank unread failures at the eight-row menu limit", () => {
  const app = { address: "t", pid: 31, key: "t3code" }
  const t3 = Array.from({ length: 10 }, (_, id) => ({ id, run: "failed", completedAt: "2026" }))
  t3.push({ id: 10, pending: 1 }, { id: 11, run: "waiting" })
  const info = Agents.agentInfo({ t3 }, [app], {}).t
  assert.equal(info.state, "waiting")
  assert.deepEqual(info.rows.map(row => row.id), [10, 11, 0, 1, 2, 3, 4, 5])
})

test("agentInfo joins hooks, processes, herdr and T3 Code per window", () => {
  const windows = [
    { address: "a", pid: 10, key: "Alacritty" },
    { address: "h", pid: 20, key: "Alacritty" },
    { address: "t", pid: 30, key: "com.t3tools.T3Code" },
    { address: "x", pid: 40, key: "firefox" }]
  const scan = Agents.parseAgentScan(JSON.stringify({
    procs: { 10: "codex", 30: "claude", 40: "claude" },
    herdr: { 20: "default" },
    sessions: { default: [
      { agent: "claude", agent_status: "idle", title: "Fix the bar", pane_id: "w1:p1" },
      { agent: "antigravity-cli", agent_status: "blocked", title: "site", pane_id: "w2:p1" }] },
    t3: [
      { id: "1", title: "Ship it", run: "running", pending: 0 },
      { id: "2", title: "Ask", run: "running", pending: 1 },
      { id: "3", title: "Old", run: "completed", completedAt: "b", lastVisitedAt: "c" }]
  }))
  const info = Agents.agentInfo(scan, windows, { a: "working" })
  assert.deepEqual(info.a, { agent: "codex", state: "working", count: 0, rows: [] })
  assert.equal(info.h.agent, "agy")
  assert.equal(info.h.state, "waiting")
  assert.deepEqual(info.h.rows.map(r => [r.text, r.state, r.pane]), [["Fix the bar", "", "w1:p1"], ["site", "waiting", "w2:p1"]])
  assert.equal(info.t.state, "waiting")
  assert.equal(info.t.agent, "")
  assert.equal(info.t.count, 1)
  assert.deepEqual(info.t.rows.map(r => r.state), ["working", "waiting", ""])
  assert.equal(info.x.agent, "claude")
  assert.equal(info.h.rows[0].address, "h")
  const both = Agents.agentSummary([windows[0], windows[1]], info)
  assert.deepEqual([both.agent, both.state, both.rows.length], ["agy", "waiting", 2])
  assert.deepEqual(Agents.agentSummary([windows[3]], {}), { agent: "", state: "", count: 0, rows: [] })
  assert.equal(Agents.parseAgentScan("nope"), null)
  assert.deepEqual(Agents.agentInfo(null, windows, {}), {})
})

test("parseAgentReport validates what the hook sends", () => {
  assert.deepEqual(Agents.parseAgentReport("abc-1", "working", "70,60,x,1"), { session: "abc-1", state: "working", pids: [70, 60] })
  assert.deepEqual(Agents.parseAgentReport("abc", "end", ""), { session: "abc", state: "end", pids: [] })
  assert.equal(Agents.parseAgentReport("a b", "working", "5"), null)
  assert.equal(Agents.parseAgentReport("abc", "dance", "5"), null)
  assert.equal(Agents.parseAgentReport("abc", "done", ""), null)
  assert.equal(Agents.parseAgentReport("abc", "done", "Infinity"), null)
  assert.equal(Agents.parseAgentReport("abc", "done", "42,".repeat(256)), null)
})

test("late hook checks remove only their own unchanged reports, including special keys", () => {
  const checked = Object.create(null)
  checked.__proto__ = { state: "working", pids: [81, 10] }
  checked.constructor = { state: "working", pids: [83, 10] }
  checked.gone = { state: "waiting", pids: [84, 20] }
  checked.alive = { state: "done", pids: [85, 30] }
  const current = Object.assign(Object.create(null), checked)
  current.new = { state: "working", pids: [82, 10] }
  current.constructor = { ...checked.constructor }
  current.__proto__ = { state: "waiting", pids: [86, 10] }
  const kept = Agents.pruneAgentReports(current, checked, "85\n")
  assert.equal(Object.getPrototypeOf(kept), null)
  assert.deepEqual(Object.keys(kept).sort(), ["__proto__", "alive", "constructor", "new"])
  const windows = [{ pid: 10, address: "outer" }, { pid: 30, address: "other" }]
  assert.deepEqual(Agents.agentWindows(kept, Agents.agentOwners(windows)), { outer: "waiting", other: "done" })
  assert.equal(Agents.acknowledgeAgents(kept, windows, "other").__proto__, current.__proto__)
  assert.deepEqual(Agents.agentWindows(Object.create({ inherited: checked.alive }), Agents.agentOwners(windows)), {})
})

test("unrelated PID churn preserves valid results but nested boundaries and owner changes invalidate them", () => {
  const a = { address: "a", pid: 10, key: "kitty", ws: 1, toplevel: {} }
  const b = { address: "b", pid: 20, key: "foot", ws: 2, toplevel: {} }
  const hidden = { pid: 30 }
  const before = Agents.agentOwners([a, b, hidden, { pid: 40 }])
  const scan = Agents.parseAgentScan(JSON.stringify({
    procs: { 10: "pi", 20: "claude" },
    trees: { 10: { children: [11, 12], boundaries: [30] }, 20: { children: [21], boundaries: [] } }
  }))
  const current = Agents.agentOwners([{ ...a, ws: 2 }, b, hidden, { pid: 50 }])
  const saved = Agents.mergeAgentScan(Agents.emptyAgentScan(), scan, before, current)
  assert.deepEqual(saved.procs, scan.procs)
  assert.equal(Agents.mergeAgentScan(saved, null, null, current), saved)
  for (const windows of [
    [a, b], [a, b, hidden, { pid: 12 }], [a, b, hidden, { pid: 10 }], [b, hidden],
    [{ ...a, toplevel: {} }, b, hidden], [{ ...a, address: "z" }, b, hidden],
    [{ ...a, key: "other" }, b, hidden], [{ ...a, pid: 60 }, b, hidden]
  ]) {
    const changed = Agents.agentOwners(windows)
    assert.deepEqual(Agents.mergeAgentScan(Agents.emptyAgentScan(), scan, before, changed).procs, { 20: "claude" })
    assert.deepEqual(Agents.mergeAgentScan(saved, null, null, changed).procs, { 20: "claude" })
  }
})

test("rotating windows and sessions retain only live data and distinguish an empty response", () => {
  const w = { address: "a", pid: 10, key: "foot", ws: 1, toplevel: {} }
  const owners = Agents.agentOwners([w])
  const panes = Array.from({ length: 8 }, (_, i) => ({ agent: "pi", pane_id: "p" + i }))
  panes.push({ agent: "cursor", agent_status: "blocked", pane_id: "p8" })
  const scan = (sessions, name = "__proto__") => Agents.parseAgentScan(JSON.stringify({
    herdr: { 10: name }, sessions, trees: { 10: { children: [11], boundaries: [] } }
  }))
  const full = scan({ ["__proto__"]: panes })
  const saved = Agents.mergeAgentScan(Agents.emptyAgentScan(), full, owners, owners)
  const skipped = Agents.mergeAgentScan(saved, Agents.parseAgentScan('{"deferred":[10]}'), owners, owners)
  const timedOut = Agents.mergeAgentScan(skipped, scan({}), owners, owners)
  for (const value of [saved, skipped, timedOut]) {
    assert.equal(Object.getPrototypeOf(value.sessions), null)
    const entry = Agents.agentInfo(value, [w], {}).a
    assert.equal(entry.rows.length, 8)
    assert.equal(entry.rows[0].pane, "p8")
    assert.equal(entry.rows[0].session, "__proto__")
    assert.equal(entry.agent, "cursor-agent")
  }
  for (const fresh of [scan({ ["__proto__"]: [] }), scan({}, "other"), Agents.parseAgentScan("{}")]) {
    const next = Agents.mergeAgentScan(saved, fresh, owners, owners)
    assert.deepEqual(Agents.agentInfo(next, [w], {}), {})
  }
})

test("t3ThreadUrl builds bounded deep links and rejects unsafe ids", () => {
  assert.equal(Agents.t3ThreadUrl("8b92cbdd-b3d0-4ac6-9317-f3b7e2c3cbc5", "bbab9f48-143f-42dc-8059-5e8357792b85"),
    "t3code://threads/8b92cbdd-b3d0-4ac6-9317-f3b7e2c3cbc5/bbab9f48-143f-42dc-8059-5e8357792b85")
  assert.equal(Agents.t3ThreadUrl("env1", "mcp:launch:abc"), "t3code://threads/env1/mcp%3Alaunch%3Aabc")
  assert.equal(Agents.t3ThreadUrl("env1", 42), "t3code://threads/env1/42")
  for (const [env, id] of [
    ["", "th"], [null, "th"], ["-bad", "th"], ["../etc", "th"], ["a/b", "th"], ["a\nb", "th"], ["a".repeat(129), "th"],
    ["env1", ""], ["env1", null], ["env1", "."], ["env1", ".."], ["env1", "a\nb"], ["env1", "a\0b"], ["env1", "x".repeat(257)]
  ]) {
    assert.equal(Agents.t3ThreadUrl(env, id), "")
  }
})

test("groupThreadRows groups multi-thread projects in priority order and leaves singletons flat", () => {
  const rows = [
    { id: "1", text: "One", state: "working", project: "dockside", projectId: "p1" },
    { id: "2", text: "Loose", state: "", project: "", projectId: "" },
    { id: "3", text: "Two", state: "waiting", project: "dockside", projectId: "p1" },
    { id: "4", text: "Solo", state: "", project: "omazen", projectId: "p2" },
    { id: "5", text: "Proto A", state: "", project: "constructor", projectId: "constructor" },
    { id: "6", text: "Proto B", state: "done", project: "constructor", projectId: "constructor" },
    { id: "7", text: "Same Name", state: "", project: "dockside", projectId: "p3" }
  ]
  const out = Agents.groupThreadRows(rows)
  assert.equal(out.length, 5)
  assert.equal(out[0].kind, "group")
  assert.equal(out[0].title, "dockside")
  assert.equal(out[0].count, 2)
  assert.equal(out[0].state, "waiting")
  assert.equal(out[0].icon.kind, "monogram")
  assert.deepEqual(out[0].rows.map(r => r.id), ["1", "3"])
  assert.deepEqual(out[1], { kind: "row", row: rows[1], note: "", icon: null })
  assert.deepEqual(out[2], { kind: "row", row: rows[3], note: "omazen",
    icon: { kind: "monogram", text: "ON", color: Agents.t3ProjectColorName("omazen") } })
  assert.equal(out[3].kind, "group")
  assert.equal(out[3].id, "constructor")
  assert.equal(out[3].state, "done")
  assert.deepEqual(out[4], { kind: "row", row: rows[6], note: "dockside",
    icon: { kind: "monogram", text: "DE", color: Agents.t3ProjectColorName("dockside") } })
})

test("t3 project monograms, colors and icon normalization match T3 Code", () => {
  // What T3 Code itself gives these names.
  assert.equal(Agents.t3ProjectMonogram("starbay.hatchway"), "SH")
  assert.equal(Agents.t3ProjectMonogram("harbor.night-crossing"), "HC")
  assert.equal(Agents.t3ProjectMonogram("priselp"), "PP")
  assert.equal(Agents.t3ProjectMonogram("unlost"), "UT")
  assert.equal(Agents.t3ProjectMonogram("t3code"), "T3")
  assert.equal(Agents.t3ProjectMonogram("日本語"), "日")
  assert.equal(Agents.t3ProjectMonogram("..."), "PR")
  assert.equal(Agents.t3ProjectColorName("starbay.hatchway"), "blue")
  assert.equal(Agents.t3ProjectColorName("priselp"), "lime")
  assert.equal(Agents.t3ProjectColorName("unlost"), "blue")
  assert.equal(Agents.t3ProjectColorName("harbor.night-crossing"), "amber")
  assert.equal(Agents.t3ProjectColorHex("cyan", "#0e1726"), "#22d3ee")
  assert.equal(Agents.t3ProjectColorHex("cyan", "#f8f5ec"), "#0891b2")
  assert.deepEqual(Agents.t3ProjectIcon("Dockside Light", { kind: "emoji", emoji: "🪐" }), { kind: "emoji", emoji: "🪐" })
  assert.deepEqual(Agents.t3ProjectIcon("Web", { kind: "file", path: "/tmp/a b/favicon.png" }),
    { kind: "monogram", text: "WB", color: Agents.t3ProjectColorName("Web") })
  assert.equal(Agents.t3ProjectIcon("Web", { kind: "png", data: "iVBORw0KGgoAAA==" }).url, "data:image/png;base64,iVBORw0KGgoAAA==")
  assert.deepEqual(Agents.t3ProjectIcon("Web", { kind: "file", path: "relative/favicon.png" }),
    { kind: "monogram", text: "WB", color: Agents.t3ProjectColorName("Web") })
  assert.deepEqual(Agents.t3ProjectIcon("Web", { kind: "monogram", color: "emerald" }),
    { kind: "monogram", text: "WB", color: "emerald" })
})

test("itemsAgentState and itemsUrgent scan items without intermediate arrays", () => {
  const items = [
    { key: "a", windows: [{ address: "0x1" }, { address: "0x2" }] },
    { key: "b", windows: [] },
    { key: "c", windows: [{ address: "0x3" }] }
  ]
  const info = { "0x1": { state: "done" }, "0x3": { state: "working" } }
  assert.equal(Agents.itemsAgentState(items, info), "working")
  assert.equal(Agents.itemsAgentState(items, { "0x1": { state: "waiting" }, "0x3": { state: "working" } }), "waiting")
  assert.equal(Agents.itemsAgentState([], info), "")
  assert.equal(Windows.itemsUrgent(items, { "0x2": true }), true)
  assert.equal(Windows.itemsUrgent(items, { "0x9": true }), false)
  assert.equal(Windows.itemsUrgent([], { "0x2": true }), false)
})

test("agent actions stay with their handle, owner PID, app, workspace and row", () => {
  const w = { address: "a", pid: 10, key: "kitty", ws: 1, toplevel: {} }
  const pane = { session: "default", pane: "w1:p1", agent: "pi", address: "a" }
  const app = { ...w, key: "T3Code" }, thread = { id: "thread", address: "a" }
  const info = row => ({ a: { rows: [row] } })
  for (const [owner, row] of [[w, pane], [app, thread]]) {
    for (const patch of [{ ws: 2 }, { toplevel: {} }, { address: "new" }, { pid: 20 }, { key: "other" }])
      assert.equal(Agents.liveAgentWindow(row, owner, 1, [{ ...owner, ...patch }], info(row)), null)
    assert.equal(Agents.liveAgentWindow(row, owner, 1, [], info(row)), null)
    assert.equal(Agents.liveAgentWindow(row, owner, 1, [owner], {}), null)
    assert.equal(Agents.liveAgentWindow(row, owner, 1, [owner], info({ ...row, state: "done" })), owner)
  }
  assert.equal(Agents.liveAgentWindow(pane, w, 1, [w, { pid: 10 }], info(pane)), null)
  for (const patch of [{ session: "else" }, { pane: "w2:p1" }, { agent: "codex" }])
    assert.equal(Agents.liveAgentWindow(pane, w, 1, [w], info({ ...pane, ...patch })), null)
  assert.equal(Agents.liveAgentWindow(thread, app, 1, [app], info({ ...thread, id: "other" })), null)
})

test("a window on a special workspace still counts when two share a process", () => {
  const a = win("kitty", 1, { pid: 20 }), b = { pid: 20 }, outer = win("kitty", 2, { pid: 30 })
  const reports = { shared: { state: "done", pids: [70, 20, 30] } }
  const scan = Agents.parseAgentScan(JSON.stringify({ procs: { 20: "claude" }, herdr: { 20: "work" },
    sessions: { work: [{ agent: "pi", agent_status: "blocked", pane_id: "w1:p1" }] } }))
  for (const windows of [[a, b, outer], [outer, b, a]]) {
    assert.deepEqual(Agents.agentScanArgs(Agents.agentOwners(windows), true, true), ["30", "--skip", "20"])
    assert.deepEqual(Agents.agentWindows(reports, Agents.agentOwners(windows)), {})
    assert.deepEqual(Agents.agentInfo(scan, windows, {}), {})
    assert.equal(Agents.acknowledgeAgents(reports, windows, "kitty1"), reports)
  }
})

test("a minimized window is the end of a process tree, and isn't scanned", () => {
  const normal = win("foot", 1, { pid: 100 }), hidden = win("foot", 0, { minimized: true, pid: 200 })
  const owners = Agents.agentOwners([normal, hidden])
  assert.equal(owners[100], normal)
  assert.equal(owners[200], null)
})

test("T3 discovery can precede a PID and stops when only minimized windows remain", () => {
  const t3 = { key: "T3Code", pid: 0, address: "0xa" }
  const parked = { ...t3, minimized: true, pid: 31 }
  assert.equal(Agents.agentProcesses([t3, parked]).hasT3, true)
  const { owners, hasT3 } = Agents.agentProcesses([parked, { pid: 32 }])
  assert.equal(hasT3, false)
  assert.deepEqual(Object.keys(owners), ["31", "32"])
  assert.equal(owners[31], null)
  assert.equal(owners[32], null)
})

test("unresolved windows preserve ownership until a PID or handle changes", () => {
  const term = win("foot", 1, { pid: 20, toplevel: {} })
  const waiting = win("foot", 2, { pid: 0 })
  const initial = Agents.agentProcesses([term])
  assert.equal(Agents.agentProcesses([waiting, term], initial), initial)
  const t3 = Agents.agentProcesses([term, { ...waiting, key: "T3Code" }], initial)
  assert.equal(t3.hasT3, true)
  assert.equal(t3.owners, initial.owners)
  const closed = Agents.agentProcesses([term], t3)
  assert.equal(closed.hasT3, false)
  assert.equal(closed.owners, initial.owners)
  const shared = Agents.agentProcesses([term, { ...waiting, pid: 20 }], closed)
  assert.equal(shared.owners[20], null)
  assert.equal(initial.owners[20], term)
  const replacement = { ...term, toplevel: {} }
  assert.equal(Agents.agentProcesses([replacement], initial).owners[20], replacement)
})
