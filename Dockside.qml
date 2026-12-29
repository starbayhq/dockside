import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import "core/Agents.js" as AgentRules
import "core/Config.js" as Config
import "core/Folders.js" as Folders
import "core/Previews.js" as Previews
import "core/Windows.js" as WindowRules
import "core/Workspaces.js" as Workspaces
import "services"
import "ui"

// Entry point. What the dock knows and does lives in services/, what it shows
// in ui/, one DockWindow for each display. This file ties them together: the
// UI asks `dock` for everything.
Item {
  id: root

  // Set by the shell.
  property var shell: null
  property string omarchyPath: ""
  property var manifest: null
  // What runs here. After an update Omarchy goes on with the code it has until
  // its shell restarts, and what is loaded later would come from the new files.
  readonly property string version: "0.1.1"
  readonly property string installed: manifest && manifest.version || version
  readonly property bool outdated: installed !== version
  // Transient, or it would be back after the restart.
  onOutdatedChanged: if (outdated) root.notify(root.t("update.title", installed),
    [root.t("update.restart"), "--sticky", "--transient", "--exec", "omarchy", "restart", "shell"])

  // ---- settings -------------------------------------------------------------

  readonly property alias settings: settings
  readonly property var config: Config.normalizeConfig(settings.value)
  Settings {
    id: settings
    onFailed: root.notify(root.t("settings.saveFailed"))
  }

  function setOption(name, value) {
    // The bar may have moved since a menu was opened.
    if (name === "position" && !root.positions.includes(value)) return
    var patch = {}
    patch[name] = value
    // A border can still be saved from before the background went.
    if (name === "background" && (value === "none" || root.config.background === "none")) patch.border = false
    settings.change(patch)
  }

  readonly property var bar: shell && shell.bar ? shell.bar : null
  readonly property string barEdge: bar && !bar.barHidden ? String(bar.position || "top") : ""
  readonly property var positions: Config.availablePositions(barEdge)
  readonly property string position: Config.dockPosition(config.position, barEdge)
  readonly property real radius: Config.dockRadius(config, Style.cornerRadius)
  // How long an animation meant to take ms runs, by the dock's own setting.
  function duration(ms) { return Config.motionDuration(root.config.motion, ms, Style.reduceMotion) }
  // Bouncing, pulsing and spinning keep their tempo and only stop.
  readonly property bool animates: displayAwake && !sessionLocked && duration(100) > 0

  Strings { id: strings }
  function t(key, a1, a2) { return strings.t(key, a1, a2) }
  function notify(text, more) { Quickshell.execDetached(["omarchy-notification-send", text].concat(more || [])) }

  // ---- displays -------------------------------------------------------------

  // The shell may not tell a plugin about the lock. What Hyprland last said can
  // rule a capture out, never allow one.
  readonly property bool sessionLocked: !!(shell && shell.sessionLocked) || Hyprland.monitors.values.some(Previews.monitorLocked)
  onSessionLockedChanged: if (sessionLocked) settingsOpen = false
  // At least one real display is on.
  readonly property bool displayAwake: {
    var monitors = Hyprland.monitors.values
    return Quickshell.screens.some(function(screen) {
      if (!screen || screen.name === "FALLBACK") return false
      var m = monitors.find(function(m) { return m && m.name === screen.name })
      var report = m && m.lastIpcObject
      return !monitors.length || (!!report && !report.disabled && report.dpmsStatus !== false)
    })
  }
  readonly property alias outputs: outputs
  Outputs { id: outputs; locked: root.sessionLocked }
  // Hyprland can switch an unfocused display's workspace silently.
  // A dock suppressed by fullscreen needs to return on the other
  // workspace, even when the keyboard stays on the first display.
  readonly property bool watchFullscreen: dockWindows.length > 1 && places.some(p =>
    p.fullscreen && p.ws > 0 && p.monitor && p.monitor !== Hyprland.focusedMonitor
      && Hyprland.workspaces.values.some(ws => ws && ws.id > 0 && ws.id !== p.ws && ws.monitor === p.monitor))
  // A display that wakes need not say so, and one that locks or sleeps has to close its popups.
  Timer {
    interval: 1000
    repeat: true
    running: root.sessionLocked || root.watchFullscreen
      || root.dockWindows.some(w => w && (w.outputOff || w.menuOpen || w.folderOpen))
    onTriggered: Hyprland.refreshMonitors()
  }

  readonly property alias theme: theme
  readonly property alias ink: theme.ink
  Theme { id: theme; config: root.config; ready: settings.loaded }

  // ---- apps and windows -----------------------------------------------------

  Apps {
    id: apps
    pins: root.pins
    windows: root.windows
    minimized: root.minimizedWindows
    interrupted: root.sessionLocked || !!root.bar?.activePopout
  }
  function entry(key) { return apps.entry(key) }
  function nameFor(key) { return apps.name(key) }
  function launch(key) { releaseKeyboard(); apps.launch(key) }
  function trackLaunch(key) { apps.trackLaunch(key) }
  readonly property bool launching: apps.launches.length > 0
  function isLaunching(key) { return apps.launchKeys.includes(key) }

  readonly property alias icons: icons
  Icons { id: icons; set: root.config.iconSet; ready: settings.loaded }
  function iconFor(key) { return icons.forNames(apps.iconNames(key)) }

  Windows {
    id: tracker
    keyFor: apps.keyFor
    watchPlaces: root.config.autohide === "smart"
    dockShown: root.dockShown
    awake: root.displayAwake && !root.sessionLocked
    onActed: { root.releaseKeyboard(); root.acted() }
  }
  signal acted()
  // The dock itself is inside its popup's grab. Picking another icon
  // doesn't count as an outside click, so hand the keyboard back before
  // focusing a window or starting the launcher.
  function releaseKeyboard() {
    for (const w of root.dockWindows)
      if (w && (w.menuOpen || w.folderOpen || w.canCancelDrag)) w.dismissPopups()
  }
  readonly property alias windows: tracker.windows
  readonly property alias focusedWindow: tracker.focusedWindow
  readonly property alias minimizedWindows: tracker.minimized
  readonly property alias mappedWindows: tracker.mapped
  readonly property alias places: tracker.places
  readonly property alias placingWindows: tracker.placingWindows
  readonly property alias activeWs: tracker.activeWs
  readonly property alias urgent: tracker.urgent
  function withPlace(w) { return tracker.withPlace(w) }
  function itemsUrgent(items) { return WindowRules.itemsUrgent(items, root.urgent) }

  function goTo(ws, monitor) { return tracker.goTo(ws, monitor) }
  // Its next window, or the first one if none has the focus.
  function activate(item) { tracker.activate(item.windows) }
  function cycleWorkspace(section, step, keepPointer) { tracker.cycleWorkspace(section, step, keepPointer) }
  function focusWindow(w) { tracker.focusWindow(w) }
  function moveWindows(list, ws, monitor, fresh) { tracker.moveTo(list, ws, monitor, fresh) }
  function closeWindows(item, ws) { tracker.close(item, ws) }
  function minimizeWindow(w) { tracker.minimize(w) }
  function restoreMinimized(w, ws) { tracker.restore(w, ws, root.dockForWorkspace(ws)?.screen?.name) }
  function closeMinimized(w) { tracker.closeMinimized(w) }

  // The apps kept in the dock. One that was uninstalled doesn't show, and is
  // back when it is installed again.
  readonly property var pins: config.pins.filter(function(key) { return !apps.missing(key) }).slice(0, Config.PINS_MAX)
  function pinned(key) { return config.pins.includes(key) }
  function pinBefore(key, before, after) {
    if (!root.pinned(key) && root.pins.length >= Config.PINS_MAX) { root.notify(root.t("pins.full", Config.PINS_MAX)); return }
    const next = Config.pinBefore(config.pins, key, before, after)
    if (next !== config.pins) settings.change({ pins: next })
  }
  function togglePin(key) {
    if (root.pinned(key)) settings.change({ pins: Config.movePin(config.pins, key, -1) })
    else root.pinBefore(key)
  }
  // To the place of another one.
  function movePin(key, other) {
    var to = config.pins.indexOf(other)
    if (to >= 0) settings.change({ pins: Config.movePin(config.pins, key, to) })
  }
  // Goes to the app, brings it back, or starts it.
  function openPin(key, ws) {
    function its(w) { return w.key === key }
    var windows = root.windows.filter(its), minimized = root.minimizedWindows.filter(its)
    if (windows.length) root.activate({ windows: windows })
    else if (minimized.length) root.restoreMinimized(minimized[minimized.length - 1], ws)
    else root.launch(key)
  }

  // ---- workspaces -----------------------------------------------------------

  readonly property alias spaces: spaces
  Spaces {
    id: spaces
    settleTime: root.duration(180)
    // A focus change replaces two sections but keeps the same layout files.
    // Only give the file watchers a new model when the set of IDs changes.
    readonly property string layoutKey: {
      if (!root.config.layoutIcons) return ""
      var ids = {}
      root.dockWindows.forEach(function(w) { if (w) w.layoutRows.forEach(function(s) { ids[s.id] = true }) })
      return Object.keys(ids).join(",")
    }
    layoutIds: layoutKey ? layoutKey.split(",") : []
    onFinished: function(path) { if (!path.length) root.notify(root.t("workspace.moveFailed")) }
  }
  function sectionsFor(block, output, active, previous) {
    return Workspaces.buildSections(root.windows, active, root.config.defaultSpaces ? 5 : 0,
      { block: block, monitor: output }, previous)
  }

  // ---- coding agents --------------------------------------------------------

  Lazy {
    id: agents
    wanted: settings.loaded && (root.config.agentStatus || root.config.agentIcons)
    file: Qt.resolvedUrl("services/Agents.qml")
    values: ({ dock: root })
  }
  function agentSummary(windows) { return agents.item ? agents.item.agentSummary(windows) : AgentRules.EMPTY_AGENT }
  function agentState(windows) { return agents.item ? agents.item.agentState(windows) : "" }
  function itemsAgentState(items) { return agents.item ? agents.item.itemsAgentState(items) : "" }
  function openAgentRow(row, owner, ws) { if (agents.item) agents.item.openAgentRow(row, owner, ws) }
  // The agent's own icon.
  function agentLogo(agent) { return agent ? icons.forNames(["omarchy-agent-" + agent]) : "" }

  // ---- folders --------------------------------------------------------------

  readonly property var folderLabels: Folders.folderLabels(config.folders)
  // Everything about files is loaded with the first folder.
  readonly property alias files: files.item
  Lazy {
    id: files
    wanted: root.config.folders.length > 0
    file: Qt.resolvedUrl("services/Files.qml")
    values: ({ dock: root })
  }

  function addFolder(path) {
    if (Folders.validFolderPath(path))
      return Folders.hasFolder(path, root.config.folders, Quickshell.env("HOME"))
        || settings.change({ folders: Folders.folderList(settings.value).concat([{ path: path }]) })
    root.notify(root.t("settings.invalidFolder"))
    return false
  }
  // patch: { sort }, { view } or { display }, or null to take it off the dock.
  function editFolder(index, patch) {
    var folders = Folders.editFolder(settings.value, index, patch)
    if (folders) settings.change({ folders: folders })
  }

  // ---- launcher, menu and settings --------------------------------------------

  Launcher { id: launcher; dock: root; omarchyPath: root.omarchyPath }
  readonly property alias gridOpen: launcher.gridOpen
  readonly property string appsButtonName: root.t(root.config.menuButton === "menu" ? "settings.option.menu" : "overflow.apps")
  function openApps() {
    if (root.config.menuButton === "grid") launcher.toggle()
    else if (root.config.menuButton === "menu") launcher.openMenu()
  }
  // A late fallback to the app grid would steal the keyboard from the
  // menu, folder or settings page the user has since opened.
  function dismissLauncher() { launcher.dismiss() }

  // Omarchy's own dock and the welcome card.
  readonly property alias omarchy: omarchy.item
  // It is changing that dock, and stays until it is done.
  property bool omarchyBusy: false
  Lazy {
    id: omarchy
    wanted: settings.loaded && (!root.config.onboardingSeen || root.settingsOpen || root.omarchyBusy)
    file: Qt.resolvedUrl("services/OmarchyDock.qml")
    values: ({ dock: root })
  }

  property bool settingsOpen: false
  property string settingsPage: "appearance"
  onSettingsOpenChanged: if (settingsOpen) {
    root.dismissLauncher()
    root.dockWindows.forEach(w => { if (w) w.dismissPopups() })
    icons.listSets()
    if (root.omarchy && !root.config.onboardingSeen) root.omarchy.dismiss()
  }
  Lazy {
    wanted: root.settingsOpen
    file: Qt.resolvedUrl("ui/settings/SettingsPanel.qml")
    values: ({ dock: root })
    big: true
  }

  // The keys are the user's to choose, in Hyprland's bindings.
  GlobalShortcut {
    appid: "dockside"
    name: "apps"
    description: root.t("settings.option.grid")
    onPressed: launcher.toggle()
  }

  IpcHandler {
    target: "dockside"
    function apps(): void { launcher.toggle() }
    function menu(): void {
      const monitor = Hyprland.focusedMonitor
      if (root.sessionLocked || !monitor) return
      root.dockWindows.find(w => w && w.monitor === monitor)?.toggleMenu()
    }
    function minimize(): void { tracker.minimizeFocused() }
    function settings(): void { if (!root.sessionLocked) root.settingsOpen = !root.settingsOpen }
    function settingsPage(page: string): void {
      if (root.sessionLocked) return
      if (root.settingsOpen) root.dismissLauncher()
      root.settingsPage = page
      root.settingsOpen = true
    }
    // hooks/agent-hook: agent <session> <working|waiting|done|end> <pid,pid,...>
    function agent(session: string, state: string, pids: string): void {
      if (agents.item) agents.item.reportAgent(session, state, pids)
    }
  }

  // ---- the docks --------------------------------------------------------------

  readonly property alias dockWindows: docks.instances
  // A live workspace can be visiting another display. Once its last
  // window is minimized and it closes, its number belongs at home again.
  function dockForWorkspace(id) {
    const monitor = Hyprland.workspaces.values.find(ws => ws && ws.id === id)?.monitor
    return dockWindows.find(w => w && (monitor ? w.monitor === monitor : w.localWorkspace(id))) || null
  }
  // At least one of them is out.
  readonly property bool dockShown: dockWindows.some(function(w) { return w && w.shown })
  Variants {
    id: docks
    model: settings.loaded && !(root.omarchy && root.omarchy.setupPending) ? Quickshell.screens : []
    delegate: Component {
      DockWindow {
        required property var modelData
        screen: modelData
        dock: root
      }
    }
  }
}
