import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "../core/Agents.js" as Agents

// The coding agents in the open windows and what each is doing, from three
// places: their hooks (hooks/agent-hook), the processes under a window, and T3
// Code's threads. Loaded only while badges or agent icons are on.
Item {
  id: agents
  required property var dock
  readonly property var config: dock.config
  readonly property bool displayAwake: dock.displayAwake
  // Nothing is looked for while no dock is out to show it. Once one is, that is
  // caught up on.
  readonly property bool seen: dock.dockShown
  onSeenChanged: if (seen) {
    agents.scanSoon(2000)
    agents.checkAgents()
  }
  readonly property var mappedWindows: dock.mappedWindows
  readonly property var windows: dock.windows
  function focusWindow(w) { dock.focusWindow(w) }
  Component.onCompleted: {
    if (agents.wantT3) t3Read.restart()
    agents.scanSoon(0)
  }

  // ---- agents -------------------------------------------------------------

  // { session: { state, pids } } as reported by hooks/agent-hook.
  readonly property var _emptyObj: ({})
  property var reports: Object.create(null)
  readonly property bool badgesEnabled: agents.config.agentStatus
  onBadgesEnabledChanged: if (!badgesEnabled) {
    agents.reports = Object.create(null)
    agents.t3Scan = null
    agents._lastT3Json = ""
  }
  // Build one ownership map per window update for hooks, badges and the scanner.
  readonly property var procOwners: agents.displayAwake && (agents.config.agentStatus || agents.config.agentIcons)
    ? Agents.agentOwners(agents.mappedWindows) : agents._emptyObj
  readonly property var agentByWindow: agents.agentStatusActive ? Agents.agentWindows(agents.reports, agents.procOwners) : agents._emptyObj
  // Process/herdr scan and T3 Code threads kept separately so T3 Code is
  // purely event-driven on its SQLite WAL and non-T3 process scans back off
  // on idle.
  property var procScan: Agents.emptyAgentScan()
  property var t3Scan: null
  property string _lastProcJson: ""
  property string _lastT3Json: ""
  readonly property var agentScan: ({
    procs: agents.procScan.procs || {},
    herdr: agents.procScan.herdr || {},
    sessions: agents.procScan.sessions || {},
    stale: agents.procScan.stale,
    t3: agents.t3Scan
  })
  readonly property var agentInfo: agents.displayAwake && (agents.config.agentStatus || agents.config.agentIcons)
    ? Agents.agentInfo(agents.agentScan, agents.mappedWindows, agents.agentByWindow, agents.procOwners) : agents._emptyObj

  // { agent, state, count, rows } of an icon's windows, with what the
  // settings turn off left out.
  function agentSummary(windows) {
    if (!windows || !windows.length || (!agents.config.agentStatus && !agents.config.agentIcons))
      return Agents.EMPTY_AGENT
    var a = Agents.agentSummary(windows, agents.agentInfo)
    if (a === Agents.EMPTY_AGENT) return a
    if (!agents.config.agentStatus || !agents.config.agentIcons) {
      return {
        agent: agents.config.agentIcons ? a.agent : "",
        state: agents.config.agentStatus ? a.state : "",
        count: agents.config.agentStatus ? a.count : 0,
        rows: agents.config.agentStatus ? a.rows : []
      }
    }
    return a
  }
  function agentState(windows) {
    return agents.config.agentStatus ? agents.agentSummary(windows).state : ""
  }
  function itemsAgentState(items) {
    return agents.config.agentStatus ? Agents.itemsAgentState(items, agents.agentInfo) : ""
  }
  // The menu and the periodic scan can both be old. Check the original
  // window now, then confirm the pane or thread with a fresh, scoped read.
  property var pendingAgentAction: null
  Connections {
    target: agents.dock
    // Anything else the user does with a window calls it off.
    function onActed() { agents.pendingAgentAction = null }
    function onActiveWsChanged() { agents.pendingAgentAction = null }
  }
  function openAgentRow(row, owner, ws) {
    agents.pendingAgentAction = null
    if (!agents.agentStatusActive || !Agents.liveAgentOwner(row, owner, ws, agents.mappedWindows)) return
    var t3 = Agents.isT3Code(owner.key)
    if (!t3 && agents.procScan.herdr[owner.pid] !== row.session) return
    var args = t3 ? ["--t3-only", "--thread=" + JSON.stringify(row.id)]
      : Agents.agentScanArgs(agents.procOwners, true, false, owner.pid).concat(["--pane=" + row.pane])
    var focused = agents.windows.find(function(w) { return w.focused })
    agents.pendingAgentAction = { row: row, owner: owner, ws: ws, t3: t3, owners: agents.procOwners,
      focus: focused && focused.toplevel }
    agentAction.submit(agents.agentCommand.concat(args))
  }
  Worker {
    id: agentAction
    stdout: StdioCollector { id: actionData }
    onDone: function(ok) {
      var r = agents.pendingAgentAction
      agents.pendingAgentAction = null
      if (!ok || !r || !agents.agentStatusActive) return
      var row = r.row
      var scan
      if (r.t3) {
        scan = { t3: Agents.parseT3Threads(actionData.text), procs: {}, herdr: {} }
      } else {
        const fresh = Agents.parseAgentScan(actionData.text)
        if (!fresh || agents.procScan.herdr[r.owner.pid] !== row.session) return
        scan = Agents.mergeAgentScan(Agents.emptyAgentScan(), fresh, r.owners, agents.procOwners)
      }
      // The display limit applies only to menu construction.
      var info = Agents.agentInfo(scan, agents.mappedWindows, {}, agents.procOwners, Infinity)
      var w = Agents.liveAgentWindow(row, r.owner, r.ws, agents.mappedWindows, info)
      if (!w) return
      agents.focusWindow(w)
      if (r.t3) {
        var match = scan.t3 && scan.t3.find(function(t) { return t.id === row.id })
        var url = Agents.t3ThreadUrl(match && match.env, row.id)
        if (url) Quickshell.execDetached(["gio", "open", "--", url])
      } else {
        Quickshell.execDetached(["herdr"].concat(row.session === "default" ? [] : ["--session", row.session])
          .concat(["agent", "focus", row.pane]))
      }
    }
  }

  readonly property string agentScript: decodeURIComponent(Qt.resolvedUrl("../scripts/agents.py").toString().replace(/^file:\/\//, ""))
  readonly property var agentCommand: ["timeout", "-k", "1", "5", "python3", "-BIS", agents.agentScript]
  readonly property string t3Dir: (Quickshell.env("T3CODE_HOME") || Quickshell.env("HOME") + "/.t3") + "/userdata"
  readonly property bool hasT3Window: {
    for (var i = 0; i < agents.windows.length; i++) if (Agents.isT3Code(agents.windows[i].key)) return true
    return false
  }
  readonly property string procScanArgs: agents.displayAwake
    ? Agents.agentScanArgs(agents.procOwners, agents.config.agentStatus, agents.config.agentIcons).join(" ") : ""
  onProcOwnersChanged: {
    var valid = Agents.mergeAgentScan(agents.procScan, null, null, agents.procOwners)
    if (valid === agents.procScan) return
    agents.procScan = valid
    agents._lastProcJson = ""
    agents.scanSoon(2000)
  }
  onProcScanArgsChanged: {
    agents._procIdleStep = 0
    if (agents.procScanArgs) agents.scanSoon(2000)
    else {
      procScanSoon.stop()
      procScanProc.submit(null)
      agents._procAfter = 0
      agents._lastProcJson = ""
      agents.procScan = Agents.emptyAgentScan()
    }
  }

  // T3 Code writes its database when something happens, so watch that.
  readonly property bool agentStatusActive: agents.displayAwake && agents.config.agentStatus
  readonly property bool wantT3: agents.agentStatusActive && agents.hasT3Window && agents.seen
  onWantT3Changed: {
    if (wantT3 && agents.t3Scan) agents.readT3()
    else if (wantT3) t3Read.start()
    else {
      t3Read.stop()
      t3Retry.stop()
      t3Retry.interval = 2000
      t3ScanProc.submit(null)
      if (!agents.config.agentStatus || !agents.hasT3Window) {
        agents._lastT3Json = ""
        agents.t3Scan = null
      }
    }
  }
  component Watched: FileView {
    watchChanges: true
    preload: false
    printErrors: false
    onFileChanged: if (agents.wantT3 && !t3Read.running) t3Read.start()
  }
  Watched { path: agents.wantT3 ? agents.t3Dir + "/statev2.sqlite" : "" }
  Watched { path: agents.wantT3 ? agents.t3Dir + "/statev2.sqlite-wal" : "" }
  Timer {
    id: t3Read
    interval: 600
    onTriggered: agents.readT3()
  }
  function readT3() {
    if (agents.wantT3) t3ScanProc.submit(agents.agentCommand.concat(["--t3-only"]), "threads")
  }
  // A locked database or an interrupted query need not generate another
  // filesystem event. Keep the last good rows and retry even with a watcher.
  Timer {
    id: t3Retry
    interval: 2000
    onTriggered: { interval = Math.min(30000, interval * 2); agents.readT3() }
  }
  Worker {
    id: t3ScanProc
    stdout: StdioCollector { id: t3Data }
    onDone: function(ok) {
      if (!agents.wantT3) return
      var txt = ok ? t3Data.text : ""
      var parsed = txt && txt === agents._lastT3Json ? agents.t3Scan : Agents.parseT3Threads(txt)
      if (!parsed) {
        if (!t3Retry.running) t3Retry.start()
        return
      }
      t3Retry.stop()
      t3Retry.interval = 2000
      agents._lastT3Json = txt
      agents.t3Scan = parsed
    }
  }

  // Looked at when windows come or go. An agent can also start in a window that
  // is open already, but only where commands are typed: while such a window has
  // the focus, or an agent is known, look again now and then, less often as
  // nothing changes.
  property int _procIdleStep: 0
  readonly property string focusedKey: {
    var w = agents.windows.find(function(w) { return w.focused })
    return w ? w.key : ""
  }
  readonly property bool canStartAgent: {
    var entry = agents.focusedKey ? agents.dock.entry(agents.focusedKey) : null
    return !!entry && Array.from(entry.categories || []).some(function(c) {
      return ["TerminalEmulator", "Development", "IDE", "TextEditor"].indexOf(c) >= 0
    })
  }
  // Also on the way out of such a window, for an agent just started there.
  onCanStartAgentChanged: { agents._procIdleStep = 0; agents.scanSoon(5000) }
  readonly property bool poll: canStartAgent || hasHerdrWindow || Object.keys(agents.procScan.procs || {}).length > 0
  property int _procAfter: 0
  readonly property bool hasHerdrWindow: Object.keys(agents.procScan.herdr || {}).length > 0
  readonly property bool herdrBusy: {
    var sessions = agents.procScan.sessions || {}
    for (const s of Object.keys(sessions)) {
      var list = sessions[s] || []
      for (var i = 0; i < list.length; i++) {
        var st = list[i] && list[i].agent_status
        if (st === "working" || st === "blocked") return true
      }
    }
    return false
  }
  readonly property int procScanInterval: hasHerdrWindow ? (herdrBusy ? 3000 : 6000)
    : _procIdleStep === 0 ? 5000 : _procIdleStep === 1 ? 10000 : _procIdleStep === 2 ? 20000 : 30000

  function runProcScan() {
    if (!agents.procScanArgs || !agents.seen) return
    if (procScanProc.activeRevision !== -1 || procScanProc.queued) {
      agents.scanSoon(0)
      return
    }
    agents._procAt = Date.now()
    procScanProc.owners = agents.procOwners
    procScanProc.statusEnabled = agents.config.agentStatus
    procScanProc.iconsEnabled = agents.config.agentIcons
    procScanProc.submit(agents.agentCommand.concat(["--after=" + agents._procAfter], agents.procScanArgs.split(" ")))
  }
  // Soon, but `apart` ms after the last one, however much windows come, go or
  // take turns.
  property double _procAt: 0
  function scanSoon(apart) {
    if (!agents.procScanArgs) return
    var wait = Math.max(250, apart - (Date.now() - agents._procAt))
    if (procScanSoon.running && procScanSoon.due <= Date.now() + wait) return
    procScanSoon.due = Date.now() + wait
    procScanSoon.interval = wait
    procScanSoon.restart()
  }
  Timer {
    id: procScanSoon
    property double due: 0
    onTriggered: agents.runProcScan()
  }
  Timer {
    id: procScanTimer
    interval: agents.procScanInterval
    repeat: true
    running: !!agents.procScanArgs && agents.poll && agents.seen
    onTriggered: if (!procScanSoon.running) agents.runProcScan()
  }
  Worker {
    id: procScanProc
    property var owners
    property bool statusEnabled
    property bool iconsEnabled
    stdout: StdioCollector { id: procData }
    onDone: function(ok) {
      if (!ok || !agents.procScanArgs || statusEnabled !== agents.config.agentStatus || iconsEnabled !== agents.config.agentIcons) return
      var txt = procData.text
      if (txt && txt === agents._lastProcJson) {
        if (!agents.hasHerdrWindow && agents._procIdleStep < 3) agents._procIdleStep++
        return
      }
      var scan = Agents.parseAgentScan(txt)
      if (!scan) return
      agents._procIdleStep = 0
      agents._procAfter = scan.after
      agents.procScan = Agents.mergeAgentScan(agents.procScan, scan, owners, agents.procOwners)
      // A repeated failure must still expire the previous snapshot.
      agents._lastProcJson = owners === agents.procOwners && !Object.keys(agents.procScan.stale).length ? txt : ""
    }
  }

  function reportAgent(session, state, pids) {
    if (!agents.badgesEnabled) return
    var report = Agents.parseAgentReport(session, state, pids)
    if (!report) return
    var next = Object.assign(Object.create(null), agents.reports)
    if (report.state === "end") delete next[report.session]
    else {
      if (!(report.session in next) && Object.keys(next).length >= 128) return
      next[report.session] = { state: report.state, pids: report.pids, updated: Date.now() }
    }
    // A terminal whose PID has not arrived can still be the nearest
    // owner. Let the refresh resolve it before acknowledging its parent.
    var focused = report.state === "done" && agents.agentStatusActive
      && !agents.windows.some(function(w) { return w.pid === 0 })
      && agents.windows.find(function(w) { return w.focused })
    agents.reports = focused ? Agents.acknowledgeAgents(next, agents.mappedWindows, focused.address) : next
    // A new terminal's pid shows in Hyprland's data only after a refresh.
    if (agents.agentStatusActive) Hyprland.refreshToplevels()
  }

  // "done" has been seen once its window is in focus: the badge goes.
  onWindowsChanged: {
    var focused = agents.windows.find(function(w) { return w.focused })
    if (agents.pendingAgentAction && agents.pendingAgentAction.focus !== (focused && focused.toplevel))
      agents.pendingAgentAction = null
    // The old badge map can still reflect a shared or missing PID here.
    if (!focused || !focused.address || !agents.agentStatusActive || !Object.keys(agents.reports).length) return
    var next = Agents.acknowledgeAgents(agents.reports, agents.mappedWindows, focused.address)
    if (next !== agents.reports) agents.reports = next
  }

  // An agent that died without reporting "end" (a killed terminal) is
  // dropped: its own process is the first pid it reported.
  onAgentStatusActiveChanged: {
    if (!agents.agentStatusActive) {
      aliveProc.submit(null)
      agentAction.submit(null)
      agents.pendingAgentAction = null
    } else if (Object.keys(agents.reports).length) {
      Hyprland.refreshToplevels()
      agents.checkAgents()
    }
  }
  function checkAgents() {
    if (!agents.agentStatusActive || !agents.seen || !Object.keys(agents.reports).length) return
    var now = Date.now()
    var expired = Object.keys(agents.reports).filter(function(k) { return now - agents.reports[k].updated > 86400000 })
    if (expired.length) {
      var fresh = Object.assign(Object.create(null), agents.reports)
      expired.forEach(function(k) { delete fresh[k] })
      agents.reports = fresh
      if (!Object.keys(fresh).length) return
    }
    aliveProc.checked = agents.reports
    var pids = Object.keys(agents.reports).map(function(s) { return String(agents.reports[s].pids[0]) })
    aliveProc.submit(["bash", "-c", 'for p in "$@"; do [ -d "/proc/$p" ] && echo "$p"; done; true', "alive"].concat(pids))
  }
  Timer {
    id: aliveTimer
    interval: 20000
    repeat: true
    running: agents.agentStatusActive && agents.seen && Object.keys(agents.reports).length > 0
    onTriggered: if (!aliveProc.running) agents.checkAgents()
  }

  Worker {
    id: aliveProc
    property var checked
    stdout: StdioCollector { id: aliveData }
    onDone: function(ok) {
      if (ok && agents.agentStatusActive) agents.reports = Agents.pruneAgentReports(agents.reports, checked, aliveData.text)
    }
  }
}
