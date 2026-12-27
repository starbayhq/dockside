import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "../core/Agents.js" as Agents
import "../core/Windows.js" as Windows

// The coding agents in the open windows and what each is doing, from three
// places: their hooks (hooks/agent-hook), the processes under a window, and T3
// Code's threads. Loaded only while badges or agent icons are on.
Item {
  id: agents
  required property var dock
  readonly property var config: dock.config
  readonly property bool awake: dock.displayAwake && !dock.sessionLocked
  // Nothing is looked for while no dock is out to show it. Once one is, that is
  // caught up on.
  readonly property bool seen: dock.dockShown
  // Scans stop here. Remember whether one left any badges to maintain.
  // A window closing can clear the scan during an ownership update.
  property bool keepScanOwners: false
  onSeenChanged: if (seen) {
    agents.scanSoon(2000)
    agents.checkAgents()
  } else {
    keepScanOwners = hasHerdrWindow || Object.keys(procScan.procs).length > 0
    rootsSettled.stop()
    focusSettled.stop()
    procScanSoon.stop()
    procScanProc.cancel()
    // The same terminal may have started an agent while out of sight.
    procScanProc.recheck = true
    aliveProc.cancel()
  }
  readonly property var mappedWindows: dock.mappedWindows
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
  // Reuse the map for hooks, badges and the scanner while the same windows
  // have process IDs.
  // Hidden docks still need owners for existing badges and pending actions.
  // The first hook report also enables tracking before its badge is read.
  readonly property var last: ({ processes: null, badges: {} })
  readonly property var processes: {
    const track = agents.awake
      && (agents.seen || agents.keepScanOwners || agents.pendingAgentAction || Object.keys(agents.reports).length)
      && (agents.config.agentStatus || agents.config.agentIcons)
    return last.processes = track ? Agents.agentProcesses(agents.mappedWindows, last.processes) : null
  }
  readonly property var procOwners: processes ? processes.owners : agents._emptyObj
  // A new window can steal a PID from a reported terminal. Recheck the
  // mapping, but keep the badges if their addresses and states didn't change.
  readonly property var agentByWindow: {
    const next = agents.agentStatusActive && Object.keys(reports).length
      ? Agents.agentWindows(reports, procOwners) : agents._emptyObj
    if (!Windows.sameBadges(last.badges, next)) last.badges = next
    return last.badges
  }
  // Process/herdr scan and T3 Code threads kept separately so T3 Code is
  // purely event-driven on its SQLite WAL and non-T3 process scans back off
  // on idle.
  property var procScan: Agents.emptyAgentScan()
  property var t3Scan: null
  readonly property var threads: Agents.threadSummary(t3Scan)
  property string _lastProcJson: ""
  property string _lastT3Json: ""
  readonly property var agentScan: ({
    procs: agents.procScan.procs || {},
    herdr: agents.procScan.herdr || {},
    sessions: agents.procScan.sessions || {},
    stale: agents.procScan.stale,
    threads: agents.threads
  })
  // Most desktops have nothing to badge. Preserve the empty result when
  // ordinary windows come and go, so each icon needn't ask again.
  readonly property bool hasScans: !!t3Scan?.length || hasHerdrWindow || hasProcesses
  readonly property bool hasData: hasScans || Object.keys(reports).length > 0
  readonly property var agentInfo: {
    if (!awake || !hasData || !(config.agentStatus || config.agentIcons)) return agents._emptyObj
    // Hooks already identify their windows. Only a scan needs to join
    // process and thread details to the entire list of clients.
    if (!hasScans) return Agents.agentInfo(null, [], agentByWindow)
    return Agents.agentInfo(agentScan, mappedWindows, agentByWindow, procOwners)
  }

  // { agent, state, count, rows } of an icon's windows, with what the
  // settings turn off left out.
  function agentSummary(windows) {
    if (!agents.hasData || !windows || !windows.length || (!agents.config.agentStatus && !agents.config.agentIcons))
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
    return agents.hasData && agents.config.agentStatus ? Agents.itemsAgentState(items, agents.agentInfo) : ""
  }
  // The menu and the periodic scan can both be old. Check the original
  // window now, then confirm the pane or thread with a fresh, scoped read.
  property var pendingAgentAction: null
  Connections {
    target: agents.pendingAgentAction ? agents.dock : null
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
    agents.pendingAgentAction = { row: row, owner: owner, ws: ws, t3: t3, owners: agents.procOwners,
      focus: agents.dock.focusedWindow && agents.dock.focusedWindow.toplevel }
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
  readonly property string agentTimeout: "5"
  readonly property var agentCommand: ["timeout", "-k", "1", agentTimeout, "python3", "-BIS", agents.agentScript]
  readonly property string idleScript: decodeURIComponent(Qt.resolvedUrl("../scripts/agents-idle.pl").toString().replace(/^file:\/\//, ""))
  readonly property string t3Dir: (Quickshell.env("T3CODE_HOME") || Quickshell.env("HOME") + "/.t3") + "/userdata"
  readonly property bool hasT3Window: processes ? processes.hasT3
    : agents.dock.windows.some(function(w) { return Agents.isT3Code(w.key) })
  readonly property string procScanArgs: agents.awake && agents.seen
    ? Agents.agentScanArgs(agents.procOwners, agents.config.agentStatus, agents.config.agentIcons).join(" ") : ""
  onProcOwnersChanged: {
    var valid = Agents.mergeAgentScan(agents.procScan, null, null, agents.procOwners)
    if (valid === agents.procScan) return
    agents.procScan = valid
    agents._lastProcJson = ""
    agents.scanSoon(2000)
  }
  onProcScanArgsChanged: {
    if (agents.procScanArgs) {
      // Wait out splash screens and short-lived dialogs. A continuous
      // stream of changes must still give a new terminal its first scan.
      var now = Date.now()
      if (!rootsSettled.running) rootsSettled.deadline = now + 2000
      if (now >= rootsSettled.deadline) rootsSettled.check()
      else {
        rootsSettled.interval = Math.min(400, rootsSettled.deadline - now)
        rootsSettled.restart()
      }
    } else {
      rootsSettled.stop()
      procScanSoon.stop()
      procScanProc.cancel()
      if (!agents.seen && agents.awake) return
      procScanProc.scanned = ""
      agents._procIdleStep = 0
      agents._procAfter = 0
      agents._lastProcJson = ""
      agents.procScan = Agents.emptyAgentScan()
    }
  }
  Timer {
    id: rootsSettled
    property double deadline: 0
    onTriggered: check()
    function check() {
      stop()
      // A window that disappeared again may have left exactly the same
      // roots. Invalidation of an existing agent tree schedules its own scan.
      if (procScanProc.recheck || procScanProc.scanned !== agents.procScanArgs) {
        agents._procIdleStep = 0
        agents.scanSoon(2000)
      }
    }
  }

  // T3 Code writes its database when something happens, so watch that.
  readonly property bool agentStatusActive: agents.awake && agents.config.agentStatus
  readonly property bool wantT3: agents.agentStatusActive && agents.hasT3Window && agents.seen
  // The last T3 window can close while the dock is hidden, when wantT3
  // is already false. Never carry its menu over to a new instance.
  onHasT3WindowChanged: if (!hasT3Window) {
    agents._lastT3Json = ""
    agents.t3Scan = null
  }
  onWantT3Changed: {
    if (wantT3 && agents.t3Scan) agents.readT3()
    else if (wantT3) t3Read.start()
    else {
      t3Read.stop()
      t3Retry.stop()
      t3Retry.interval = 2000
      t3ScanProc.cancel()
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
    if (agents.wantT3) t3ScanProc.request()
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
    // During a burst of writes, reuse the reader for a few snapshots.
    // Keep the five-second process limit and allow time for the last query.
    stdinEnabled: true
    property double reuseUntil: 0
    property bool reading: false
    property bool again: false
    function request() {
      if (reading) { again = true; return }
      releaseT3.stop()
      reading = true
      if (current && running && Date.now() < reuseUntil) write("\n")
      else {
        reuseUntil = Date.now() + 2800
        submit(agents.agentCommand.concat(["--t3-only", "--burst"]))
      }
    }
    function cancel() {
      releaseT3.stop()
      reading = again = false
      submit(null)
    }
    stdout: SplitParser {
      onRead: function(line) {
        if (t3ScanProc.current && t3ScanProc.reading) t3ScanProc.receive(line)
      }
    }
    onDone: if (reading) receive("")
    function receive(txt) {
      reading = false
      if (!agents.wantT3) return
      var parsed = txt && txt === agents._lastT3Json ? agents.t3Scan : Agents.parseT3Threads(txt)
      if (!parsed) {
        var changed = again
        cancel()
        if (changed) Qt.callLater(agents.readT3)
        else if (!t3Retry.running) t3Retry.start()
        return
      }
      t3Retry.stop()
      t3Retry.interval = 2000
      if (parsed !== agents.t3Scan) {
        agents._lastT3Json = txt
        agents.t3Scan = parsed
      }
      if (again) { again = false; Qt.callLater(agents.readT3) }
      else releaseT3.restart()
    }
  }
  Timer { id: releaseT3; interval: 1500; onTriggered: t3ScanProc.cancel() }

  // Looked at when windows come or go. An agent can also start in a window that
  // is open already, but only where commands are typed: while such a window has
  // the focus, or an agent is known, look again now and then, less often as
  // nothing changes.
  property int _procIdleStep: 0
  readonly property string focusedKey: seen ? dock.focusedWindow?.key || "" : ""
  readonly property bool canStartAgent: {
    if (agents.focusedKey === "omarchy-terminal") return true
    if (!agents.focusedKey) return false
    const categories = agents.dock.entry(agents.focusedKey)?.categories
    if (!categories) return false
    for (let i = 0, n = categories.length; i < n; i++) {
      const c = categories[i]
      if (c === "TerminalEmulator" || c === "Development" || c === "IDE" || c === "TextEditor") return true
    }
    return false
  }
  // Check on entering and leaving a terminal, but skip intermediate windows
  // crossed while cycling to the one the user wants.
  onCanStartAgentChanged: if (seen) {
    if (focusSettled.terminal === canStartAgent) focusSettled.stop()
    else focusSettled.restart()
  }
  Timer {
    id: focusSettled
    interval: 400
    property bool terminal: false
    onTriggered: {
      if (terminal === agents.canStartAgent) return
      terminal = agents.canStartAgent
      agents._procIdleStep = 0
      agents.scanSoon(5000)
    }
  }
  readonly property bool hasProcesses: Object.keys(agents.procScan.procs || {}).length > 0
  readonly property bool poll: canStartAgent || hasHerdrWindow || hasProcesses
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
    rootsSettled.stop()
    // A scan that already covers the current focus also settles it.
    focusSettled.stop()
    focusSettled.terminal = agents.canStartAgent
    procScanProc.requested = agents.procScanArgs
    procScanProc.owners = agents.procOwners
    procScanProc.statusEnabled = agents.config.agentStatus
    procScanProc.iconsEnabled = agents.config.agentIcons
    // The probe re-reads every current root and its window boundaries, even
    // after a reveal or a change of windows. Never shortcut a rotating scan.
    var command = agents.agentCommand
    var check = procScanProc.idleCheck
    const args = agents.procScanArgs.split(" ")
    const skip = args.indexOf("--skip")
    const roots = (skip < 0 ? args.length : skip) - (args[0].startsWith("--") ? 1 : 0)
    if (check && agents._lastProcJson && !agents._procAfter && !agents.hasProcesses && !agents.hasHerdrWindow
        && roots <= check.maxRoots)
      command = ["perl", "-f", agents.idleScript, "/proc", check.hosts, check.leaves, agents.agentScript, agents.agentTimeout]
    procScanProc.submit(command.concat(["--idle-hint", "--after=" + agents._procAfter], args))
  }
  // Soon, but `apart` ms after the last one, however much windows come, go or
  // take turns.
  property double _procAt: 0
  function scanSoon(apart) {
    if (!agents.seen || !agents.procScanArgs) return
    var wait = Math.max(250, apart - (Date.now() - agents._procAt))
    if (procScanSoon.running && procScanSoon.due <= Date.now() + wait) return
    procScanSoon.due = Date.now() + wait
    procScanSoon.interval = wait
    procScanSoon.restart()
  }
  Timer {
    id: procScanSoon
    property double due: 0
    onTriggered: {
      // A change-triggered scan does the periodic check's work too.
      if (procScanTimer.running) procScanTimer.restart()
      agents.runProcScan()
    }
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
    property string requested: ""
    property string scanned: ""
    property bool recheck: false
    property var idleCheck: null
    // Only the pending scan needs the original window handles.
    property var owners: null
    function cancel() { owners = null; submit(null) }
    property bool statusEnabled
    property bool iconsEnabled
    stdout: StdioCollector { id: procData }
    onDone: function(ok) {
      const original = owners
      owners = null
      if (!agents.procScanArgs || statusEnabled !== agents.config.agentStatus || iconsEnabled !== agents.config.agentIcons) return
      if (!ok) {
        // If the shortcut itself fails, try the scanner directly.
        if (idleCheck) { idleCheck = null; agents.scanSoon(0) }
        return
      }
      var txt = procData.text
      if (txt === "idle" || (txt && txt === agents._lastProcJson)) {
        // New terminals get the initial interval even if they are all idle.
        if (scanned !== requested) agents._procIdleStep = 0
        else if (!agents.hasHerdrWindow && agents._procIdleStep < 3) agents._procIdleStep++
        scanned = requested
        recheck = false
        return
      }
      var scan = Agents.parseAgentScan(txt)
      if (!scan) return
      idleCheck = scan.idleCheck
      scanned = requested
      recheck = false
      agents._procIdleStep = 0
      agents._procAfter = scan.after
      agents.procScan = Agents.mergeAgentScan(agents.procScan, scan, original, agents.procOwners)
      // A repeated failure must still expire the previous snapshot.
      agents._lastProcJson = original === agents.procOwners && !Object.keys(agents.procScan.stale).length ? txt : ""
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
    agents.reports = report.state === "done" ? agents.acknowledgeFocused(next) : next
    // Once the terminal's PID is known, further hook events need no
    // compositor round trip.
    if (agents.agentStatusActive && agents.seen && agents.missingPid()) Hyprland.refreshToplevels()
  }

  // "done" has been seen once its window is in focus: the badge goes.
  // Until a new terminal's PID arrives it may still be the nearest owner.
  function missingPid() { return agents.dock.windows.some(function(w) { return w.pid === 0 }) }
  function acknowledgeFocused(reports) {
    if (!agents.agentStatusActive || !Object.keys(reports).length || agents.missingPid()) return reports
    var focused = agents.dock.focusedWindow
    return focused && focused.address ? Agents.acknowledgeAgents(reports, agents.dock.mappedWindows, focused.address) : reports
  }
  // A completion still follows focus when the dock is tucked away. Other
  // hook reports need no work when the user switches windows.
  readonly property bool hasCompletion: agentStatusActive && Object.keys(reports).some(k => reports[k].state === "done")
  Connections {
    target: agents.hasCompletion || agents.pendingAgentAction ? agents.dock : null
    function onFocusedWindowChanged() { agents.checkFocus() }
    function onWindowsChanged() { agents.checkFocus() }
  }
  function checkFocus() {
    var focused = agents.dock.focusedWindow
    if (agents.pendingAgentAction && agents.pendingAgentAction.focus !== (focused && focused.toplevel))
      agents.pendingAgentAction = null
    if (!agents.hasCompletion) return
    var next = agents.acknowledgeFocused(agents.reports)
    if (next !== agents.reports) agents.reports = next
  }

  // An agent that died without reporting "end" (a killed terminal) is
  // dropped: its own process is the first pid it reported.
  onAgentStatusActiveChanged: {
    if (!agents.agentStatusActive) {
      aliveProc.cancel()
      agentAction.submit(null)
      agents.pendingAgentAction = null
    } else if (Object.keys(agents.reports).length) {
      // A terminal can retain focus all the way through a lock or sleep.
      agents.reports = agents.acknowledgeFocused(agents.reports)
      agents.checkAgents()
    }
  }
  function checkAgents() {
    if (!agents.agentStatusActive || !agents.seen || !Object.keys(agents.reports).length) return
    if (agents.missingPid()) Hyprland.refreshToplevels()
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
    property var checked: null
    function cancel() { checked = null; submit(null) }
    stdout: StdioCollector { id: aliveData }
    onDone: function(ok) {
      const original = checked
      checked = null
      if (ok && agents.agentStatusActive) agents.reports = Agents.pruneAgentReports(agents.reports, original, aliveData.text)
    }
  }
}
