.pragma library
.import "Colors.js" as Colors
.import "Windows.js" as Windows

// Coding agents: which window each runs in, its state and its menu rows.

// Coding agents report "working", "waiting" or "done" with their process and
// its ancestors (nearest first). An agent belongs to the nearest ancestor
// that owns a window: the terminal it runs in.
var AGENT_RANK = { done: 1, working: 2, waiting: 3 }

function strongerAgentState(a, b) {
  return (AGENT_RANK[b] || 0) > (AGENT_RANK[a] || 0) ? b : a
}

function isT3Code(key) {
  return /^(?:com\.t3tools\.)?t3code(?:\.desktop)?$/i.test(key)
}

// Window records are replaced when their PID, handle or other details
// change. A splash screen can come and go before it even has a PID.
function agentProcesses(windows, previous) {
  var known = [], hasT3 = false
  for (var i = 0; i < windows.length; i++) {
    var w = windows[i]
    if (w.pid > 1) known.push(w)
    // T3 Code's reader needs only its app ID, even before the PID arrives.
    if (!hasT3 && !w.minimized && w.key && isT3Code(w.key)) hasT3 = true
  }
  if (previous && known.length === previous.known.length
      && known.every(function(w, i) { return w === previous.known[i] }))
    return previous.hasT3 === hasT3 ? previous : { known: known, owners: previous.owners, hasT3: hasT3 }
  return { known: known, owners: agentOwners(known, hasT3), hasT3: hasT3 }
}

// A PID identifies a process, not necessarily a single window. A null
// owner is a boundary: neither attribute its children nor try an ancestor.
function agentOwners(windows, checkT3 = true) {
  var byPid = Object.create(null)
  for (var i = 0; i < windows.length; i++) {
    var w = windows[i]
    if (w.pid > 1) byPid[w.pid] = w.pid in byPid || !w.address || w.minimized || (checkT3 && isT3Code(w.key)) ? null : w
  }
  return byPid
}

function reportedWindow(agent, byPid) {
  for (var i = 0; i < agent.pids.length; i++) {
    var pid = agent.pids[i]
    if (pid in byPid) return byPid[pid] ? byPid[pid].address : ""
  }
  return ""
}

// { address: state } for windows with an agent in them.
function agentWindows(agents, byPid) {
  var out = {}
  for (var session of Object.keys(agents)) {
    var agent = agents[session]
    var address = reportedWindow(agent, byPid)
    if (address) out[address] = strongerAgentState(out[address] || "", agent.state)
  }
  return out
}

// A focused outer window must not dismiss a nested terminal's completion.
function acknowledgeAgents(agents, windows, address) {
  var byPid = agentOwners(windows)
  var next = agents
  for (var session of Object.keys(agents)) {
    var agent = agents[session]
    if (agent.state !== "done" || reportedWindow(agent, byPid) !== address) continue
    if (next === agents) next = Object.assign(Object.create(null), agents)
    delete next[session]
  }
  return next
}

// Reports are immutable. Replacing one, even for the same PID and state,
// gives it a new identity that an earlier liveness check cannot dismiss.
function pruneAgentReports(agents, checked, text) {
  var alive = new Set(String(text).trim().split(/\s+/).map(Number))
  var next = agents
  for (var session of Object.keys(checked)) {
    var report = checked[session]
    if (agents[session] !== report || alive.has(report.pids[0])) continue
    if (next === agents) next = Object.assign(Object.create(null), agents)
    delete next[session]
  }
  return next
}

// An agent report from the command line: null when it does not parse.
function parseAgentReport(session, state, pids) {
  session = String(session || "")
  state = String(state || "")
  if (!/^[A-Za-z0-9._:-]{1,128}$/.test(session)) return null
  if (["working", "waiting", "done", "end"].indexOf(state) < 0) return null
  pids = String(pids || "")
  if (pids.length > 512) return null
  var list = pids.split(",").map(Number).filter(function(p) { return Number.isInteger(p) && p > 1 && p <= 4194304 })
  if (!list.length && state !== "end") return null
  return { session: session, state: state, pids: list.slice(0, 32) }
}

// A stable signature avoids scanning again on focus and workspace changes.
// Other window roots, including T3 Code, stop the scanner at nested windows.
function agentScanArgs(owners, status, icons, onlyPid) {
  if (!status && !icons) return []
  var roots = [], skip = []
  Object.keys(owners).forEach(function(pid) {
    if (owners[pid] && (!onlyPid || Number(pid) === onlyPid)) roots.push(pid)
    else skip.push(pid)
  })
  if (!roots.length) return []
  if (!icons) roots.unshift("--status-only")
  if (!status) roots.unshift("--icons-only")
  return skip.length ? roots.concat(["--skip"], skip) : roots
}

// herdr's names for agents whose command is named otherwise.
var HERDR_AGENTS = { "antigravity-cli": "agy", cursor: "cursor-agent" }

// herdr's agent_status as a badge: "blocked" waits on an answer, "done" has
// not been looked at yet, "idle" says nothing.
function herdrState(status) {
  return status === "working" ? "working" : status === "blocked" ? "waiting" : status === "done" ? "done" : ""
}

// scripts/agents.py's output: null when it does not parse.
function parseAgentScan(text) {
  var raw
  try { raw = JSON.parse(text) } catch (e) { return null }
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) return null
  function obj(v) { return v && typeof v === "object" && !Array.isArray(v) ? v : {} }
  return {
    procs: obj(raw.procs),
    herdr: obj(raw.herdr),
    sessions: Object.assign(Object.create(null), obj(raw.sessions)),
    trees: obj(raw.trees),
    deferred: Array.isArray(raw.deferred) ? raw.deferred : [],
    deferredSessions: Array.isArray(raw.deferredSessions) ? raw.deferredSessions : [],
    idleCheck: raw.idleCheck && typeof raw.idleCheck.hosts === "string" && typeof raw.idleCheck.leaves === "string"
      ? raw.idleCheck : null,
    after: Number.isInteger(raw.after) && raw.after > 1 ? raw.after : 0,
    t3: Array.isArray(raw.t3) ? raw.t3 : null
  }
}

function sameAgentWindow(a, b) {
  return a && b && a.toplevel === b.toplevel && a.pid === b.pid && a.address === b.address && a.key === b.key
}

// Only changes in this subtree can affect its ownership. An unrelated
// window may have opened or closed while herdr was preparing its reply.
function validAgentTree(owner, tree, current) {
  return owner && sameAgentWindow(owner, current[owner.pid]) && tree
    && Array.isArray(tree.children) && Array.isArray(tree.boundaries)
    && tree.children.every(function(pid) { return !(pid in current) })
    && tree.boundaries.every(function(pid) { return pid in current })
}

function emptyAgentScan() {
  return { procs: {}, herdr: {}, sessions: Object.create(null), stale: Object.create(null), owners: {}, trees: {} }
}

// Skipped windows and sessions retain their last result. Allow one failed
// snapshot before expiring its rows. A successful empty result clears them now.
// With no new scan, immediately evict stale owners on a window model change.
function mergeAgentScan(previous, scan, requested, current) {
  var old = previous.owners
  function stillValid(pid) { return validAgentTree(old[pid], previous.trees[pid], current) }
  if (!scan && Object.keys(old).every(stillValid)) return previous
  var next = emptyAgentScan()
  var deferred = new Set(scan ? scan.deferred : [])
  var attempted = new Set(scan ? Object.values(scan.herdr) : [])
  if (scan) for (var name of scan.deferredSessions || []) attempted.delete(name)
  for (var pid of Object.keys(current)) {
    if (!current[pid]) continue
    var fresh = scan && requested[pid] && !deferred.has(Number(pid))
    var data = fresh ? scan : previous
    var owner = fresh ? requested[pid] : old[pid]
    if (!owner || !validAgentTree(owner, data.trees[pid], current)) continue
    next.owners[pid] = owner
    next.trees[pid] = data.trees[pid]
    if (data.procs[pid]) next.procs[pid] = data.procs[pid]
    var session = data.herdr[pid]
    if (!session) continue
    next.herdr[pid] = session
    var rows = scan && scan.sessions[session]
    if (!rows && previous.herdr[pid] === session && stillValid(pid)) {
      var failed = attempted.has(session)
      if (failed && previous.stale[session]) continue
      rows = previous.sessions[session]
      if (rows && rows.length && (failed || previous.stale[session])) next.stale[session] = true
    }
    if (Array.isArray(rows)) next.sessions[session] = rows
  }
  return next
}

// Only an actual array can replace the last successful query, including [].
function parseT3Threads(text) {
  if (!text || text.length > 2097152) return null
  try {
    var rows = JSON.parse(text)
    if (Array.isArray(rows) && rows.length <= 12 && rows.every(function(r) { return r && typeof r === "object" })) return rows
  } catch (e) {}
  return null
}

// A T3 Code thread as T3's own awareness reads it: a pending question or
// approval waits on you, a live run works, a finished or failed run you have
// not opened since is "done" or "waiting", and a settled thread is quiet.
var T3_LIVE = ["queued", "preparing", "starting", "running", "waiting"]

function t3ThreadState(t) {
  if (t.pending > 0 || t.run === "waiting") return "waiting"
  if (T3_LIVE.indexOf(t.run) >= 0) return "working"
  if (t.settledAt || !t.completedAt || (t.lastVisitedAt && t.lastVisitedAt >= t.completedAt)) return ""
  return t.run === "failed" ? "waiting" : t.run === "completed" ? "done" : ""
}

// T3 Code project icon palette and deterministic monogram generator, matching
// T3 Code's sidebar badges (dark -400 / light -600 Tailwind shades).
var T3_ICON_COLORS = [
  "gray", "red", "orange", "amber", "yellow", "lime", "green", "emerald", "teal",
  "cyan", "sky", "blue", "indigo", "violet", "purple", "fuchsia", "pink", "rose"
]

var T3_ICON_DARK = {
  gray: "#9ca3af", red: "#f87171", orange: "#fb923c", amber: "#fbbf24",
  yellow: "#facc15", lime: "#a3e635", green: "#4ade80", emerald: "#34d399",
  teal: "#2dd4bf", cyan: "#22d3ee", sky: "#38bdf8", blue: "#60a5fa",
  indigo: "#818cf8", violet: "#a78bfa", purple: "#c084fc", fuchsia: "#e879f9",
  pink: "#f472b6", rose: "#fb7185"
}

var T3_ICON_LIGHT = {
  gray: "#4b5563", red: "#dc2626", orange: "#ea580c", amber: "#d97706",
  yellow: "#ca8a04", lime: "#65a30d", green: "#16a34a", emerald: "#059669",
  teal: "#0d9488", cyan: "#0891b2", sky: "#0284c7", blue: "#2563eb",
  indigo: "#4f46e5", violet: "#7c3aed", purple: "#9333ea", fuchsia: "#c026d3",
  pink: "#db2777", rose: "#e11d48"
}

function t3ProjectMonogram(title) {
  var s = String(title || "")
  if (typeof s.normalize === "function") s = s.normalize("NFKC")
  var words = s.trim().split(/[\s._\-/\\:,;|()\[\]{}<>@#$%^&*+=~`"'!?]+/).filter(Boolean)
  if (!words.length) return "PR"
  var chars = Array.from(words[0])
  var first = chars[0] || "P"
  if (/^[\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af]/.test(first)) return first
  var second = chars.slice(1).find(function(c) { return /^[0-9]$/.test(c) })
    || (words.length > 1 ? Array.from(words[words.length - 1])[0] : chars[chars.length - 1])
    || first
  return (first + second).toUpperCase()
}

function t3ProjectColorName(title) {
  var s = String(title || "")
  if (typeof s.normalize === "function") s = s.normalize("NFKC")
  s = s.trim().toLowerCase() || "project"
  var n = 0
  for (var i = 0; i < s.length; i++) {
    var cp = s.codePointAt(i)
    if (cp > 0xffff) i++
    n = (n * 31 + cp) % T3_ICON_COLORS.length
  }
  return T3_ICON_COLORS[n] || "blue"
}

function t3ProjectColorHex(colorName, surface) {
  var name = Object.prototype.hasOwnProperty.call(T3_ICON_DARK, colorName) ? colorName : "blue"
  var s = typeof surface === "string" ? Colors.parseCss(surface) : surface
  var rgb = s && typeof s.r === "number" && typeof s.g === "number" && typeof s.b === "number"
    ? { r: s.r, g: s.g, b: s.b } : { r: 0, g: 0, b: 0 }
  var lum = Colors.luminance(rgb)
  var light = Colors.contrastFromLum(0, lum) > Colors.contrastFromLum(1, lum)
  return light ? T3_ICON_LIGHT[name] : T3_ICON_DARK[name]
}

function t3ProjectIcon(title, raw) {
  var fallbackText = t3ProjectMonogram(title)
  var fallbackColor = t3ProjectColorName(title)
  if (raw && typeof raw === "object") {
    if (raw.kind === "emoji" && typeof raw.emoji === "string") {
      var emoji = raw.emoji.trim()
      if (emoji.length >= 1 && emoji.length <= 16 && !/[\x00-\x1f]/.test(emoji))
        return { kind: "emoji", emoji: emoji }
    }
    if (raw.kind === "png" && typeof raw.data === "string" && raw.data.length <= 87384
        && /^iVBORw0KGgo[A-Za-z0-9+/]+=*$/.test(raw.data)) {
      return { kind: "png", url: "data:image/png;base64," + raw.data, text: fallbackText, color: fallbackColor }
    }
    if (raw.kind === "monogram") {
      var color = typeof raw.color === "string" && Object.prototype.hasOwnProperty.call(T3_ICON_DARK, raw.color)
        ? raw.color : fallbackColor
      var text = typeof raw.text === "string" ? raw.text.trim() : ""
      if (!text || text.length > 8 || /[\x00-\x1f]/.test(text)) text = fallbackText
      return { kind: "monogram", text: text, color: color }
    }
  }
  return { kind: "monogram", text: fallbackText, color: fallbackColor }
}

// Pending decisions share the badge with failures but come first in the menu.
function t3MenuRank(t) {
  if (t.pending > 0 || t.run === "waiting") return 4
  return AGENT_RANK[t3ThreadState(t)] || 0
}

var MENU_ROWS = 8

// All T3 windows share a snapshot. Sort and prepare its project artwork
// once per database change, even when unrelated windows keep coming and going.
function threadSummary(recent, limit = MENU_ROWS) {
  if (!recent) return null
  var state = "", count = 0
  recent.forEach(function(t) {
    var current = t3ThreadState(t)
    state = strongerAgentState(state, current)
    if (current === "working") count++
  })
  // The scanner also counts the threads beyond the returned rows.
  if (recent.length) {
    state = strongerAgentState(state, ["", "done", "working", "waiting"][recent[0].strongest])
    count = Math.max(count, recent[0].workingCount || 0)
  }
  if (recent.length > limit) recent = recent.slice().sort(function(a, b) { return t3MenuRank(b) - t3MenuRank(a) })
  var rows = recent.slice(0, limit).map(function(t) {
    var row = { id: t.id, text: Windows.clip(t.title, 128), state: t3ThreadState(t) }
    var project = Windows.clip(t.project, 64)
    if (project) {
      row.project = project
      row.projectId = typeof t.projectId === "string" && t.projectId ? t.projectId.slice(0, 128) : project
      row.projectIcon = t3ProjectIcon(project, t.projectIcon)
    }
    return row
  })
  return { state: state, count: count, rows: rows }
}

// { address: { agent, state, count, rows } } for windows with an agent in
// them. `reports` is agentWindows' { address: state } from the hooks; rows
// are what the window's menu lists (herdr's agents, T3 Code's threads). T3
// Code's windows share one badge and the same recent threads.
function agentInfo(scan, windows, reports, owners = agentOwners(windows), limit = MENU_ROWS) {
  var out = {}
  function put(address, agent, state) {
    var cur = out[address] || (out[address] = { agent: "", state: "", count: 0, rows: [] })
    if (agent && (!cur.agent || strongerAgentState(cur.state, state) !== cur.state)) cur.agent = agent
    cur.state = strongerAgentState(cur.state, state)
    return cur
  }
  for (var address in reports || {}) put(address, "", reports[address])
  if (!scan) return out
  var threads = scan.threads || threadSummary(scan.t3, limit)
  windows.forEach(function(w) {
    var key = String(w.pid)
    if (isT3Code(w.key)) {
      if (!threads) return
      var cur = put(w.address, "", threads.state)
      cur.count = threads.count
      cur.rows = threads.rows.map(function(t) { return Object.assign({ address: w.address }, t) })
      return
    }
    // A previous scan may still contain a PID that has since become shared.
    if (!owners[key]) return
    var agent = scan.procs[key]
    if (typeof agent === "string" && /^[a-z0-9-]{1,64}$/.test(agent)) put(w.address, agent, "")
    var session = scan.herdr[key]
    var list = typeof session === "string" && Object.prototype.hasOwnProperty.call(scan.sessions, session)
      && Array.isArray(scan.sessions[session]) ? scan.sessions[session] : []
    if (list.length > limit) {
      function rank(a) { return AGENT_RANK[herdrState(a && a.agent_status)] || 0 }
      list = list.slice().sort(function(a, b) { return rank(b) - rank(a) })
    }
    list.forEach(function(a) {
      if (!a || typeof a !== "object") return
      var id = String(a.agent || "")
      var logo = Object.prototype.hasOwnProperty.call(HERDR_AGENTS, id) ? HERDR_AGENTS[id] : id
      var cur = put(w.address, logo, herdrState(a.agent_status))
      if (scan.stale && scan.stale[session]) cur.stale = true
      if (cur.rows.length < limit)
        cur.rows.push({ agent: id, text: Windows.clip(a.title || id, 128), state: herdrState(a.agent_status),
          session: session, pane: String(a.pane_id || ""), address: w.address })
    })
  })
  return out
}

// Group T3 Code threads that share a project (2+ threads) into tree groups,
// ordered by each group's first (highest-priority, most recent) thread.
// Single-thread projects stay flat with the project name as a subtle note;
// unassigned threads stay flat without a note.
function groupThreadRows(rows) {
  var list = Array.isArray(rows) ? rows : []
  var counts = Object.create(null)
  var grouped = Object.create(null)
  list.forEach(function(r) {
    if (!r || !r.project) return
    var key = r.projectId || r.project
    counts[key] = (counts[key] || 0) + 1
    if (!grouped[key]) grouped[key] = []
    grouped[key].push(r)
  })
  var emitted = Object.create(null)
  var out = []
  list.forEach(function(r) {
    if (!r) return
    var key = r.project ? (r.projectId || r.project) : ""
    if (key && counts[key] >= 2) {
      if (emitted[key]) return
      emitted[key] = true
      var members = grouped[key]
      var state = ""
      members.forEach(function(m) { state = strongerAgentState(state, m.state || "") })
      out.push({ kind: "group", id: key, title: r.project, count: members.length, state: state,
        icon: r.projectIcon || t3ProjectIcon(r.project, null), rows: members })
    } else {
      out.push({ kind: "row", row: r, note: r.project || "",
        icon: r.project ? (r.projectIcon || t3ProjectIcon(r.project, null)) : null })
    }
  })
  return out
}

// A ranking change can move a valid target out of the cached menu. Check
// ownership before asking for the selected ID independently of that menu.
function liveAgentOwner(row, owner, ws, mapped) {
  if (!row || !owner || !owner.toplevel || !(owner.pid > 1) || row.address !== owner.address) return null
  var current = Windows.liveWindows([owner], mapped, owner.key, ws)[0]
  if (!sameAgentWindow(owner, current)) return null
  if (isT3Code(current.key)) {
    if (typeof row.id !== "string" && !Number.isSafeInteger(row.id)) return null
    if (!/^[^\0]{1,256}$/.test(String(row.id))) return null
  } else {
    if (!/^[a-zA-Z0-9][a-zA-Z0-9:._-]{0,63}$/.test(row.pane || "")) return null
    if (agentOwners(mapped)[current.pid] !== current) return null
  }
  return current
}

function liveAgentWindow(row, owner, ws, mapped, info) {
  var current = liveAgentOwner(row, owner, ws, mapped)
  if (!current) return null
  var entry = info[current.address]
  if (!entry) return null
  if (isT3Code(current.key))
    return entry.rows.some(function(r) { return r.id === row.id }) ? current : null
  return entry.rows.some(function(r) {
    return r.session === row.session && r.pane === row.pane && r.agent === row.agent
  }) ? current : null
}

// Deep link to a specific T3 Code thread on the local environment, matching
// T3 Code's desktop URL handler (t3code://threads/<environmentId>/<threadId>).
function t3ThreadUrl(envId, threadId) {
  if (typeof envId !== "string" || !/^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$/.test(envId)) return ""
  if (typeof threadId !== "string" && !Number.isSafeInteger(threadId)) return ""
  var id = String(threadId)
  if (!/^[^\0\r\n]{1,256}$/.test(id) || id === "." || id === "..") return ""
  return "t3code://threads/" + encodeURIComponent(envId) + "/" + encodeURIComponent(id)
}

// What an icon standing for some windows shows: the strongest state, the
// agent of the window that has it, the count of T3 Code's working threads
// and the menu of the strongest window with rows.
var EMPTY_AGENT = { agent: "", state: "", count: 0, rows: [] }

function agentSummary(windows, info) {
  if (!windows || !windows.length || !info) return EMPTY_AGENT
  var out = null
  var menu = null
  for (var j = 0; j < windows.length; j++) {
    var i = info[windows[j].address]
    if (!i) continue
    if (!out) out = { agent: "", state: "", count: 0, rows: [] }
    if (i.agent && (!out.agent || strongerAgentState(out.state, i.state) !== out.state)) out.agent = i.agent
    out.state = strongerAgentState(out.state, i.state)
    if (i.count > out.count) out.count = i.count
    if (i.rows.length && (!menu || (menu.stale && !i.stale)
        || (!!menu.stale === !!i.stale && strongerAgentState(menu.state, i.state) !== menu.state))) {
      out.rows = i.rows
      menu = i
    }
  }
  return out || EMPTY_AGENT
}

// Strongest agent state across a list of section/shelf items without allocating.
function itemsAgentState(items, info) {
  if (!items || !items.length || !info) return ""
  var state = ""
  for (var i = 0; i < items.length; i++) {
    var ws = items[i].windows
    if (!ws) continue
    for (var j = 0; j < ws.length; j++) {
      var entry = info[ws[j].address]
      if (entry && entry.state) {
        state = strongerAgentState(state, entry.state)
        if (state === "waiting") return state
      }
    }
  }
  return state
}
