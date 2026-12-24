import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "../core/OmarchyDock.js" as Omarchy

// Omarchy's own dock, which can be hidden while this one is in use, and the
// welcome card that offers it. Loaded for the first run and the settings only.
//
// Hiding it changes settings the two share, so every change is asked for,
// checked before and after, and leaves a way back in Dockside's own settings.
Item {
  id: omarchy

  required property var dock
  readonly property var settings: dock.settings
  readonly property bool locked: dock.sessionLocked

  // As last read: always, first-app, hidden or off; auto, glassy or none.
  property string visibility: ""
  property string background: ""
  // Null while unknown.
  property var pluginEnabled: null
  property var running: null
  property bool ready: false
  readonly property var info: Omarchy.dockState(pluginEnabled, visibility, running)
  readonly property bool active: ready && info.active
  readonly property string choice: info.choice
  property bool reading: false
  readonly property bool busy: reading || !!change
  onBusyChanged: dock.omarchyBusy = busy

  // The change under way (Omarchy.dockPlan, and how far it is).
  property var change: null
  onChangeChanged: if (!change) setupPending = false
  // This dock waits for that one to go when it was asked to beforehand, so the
  // two don't flash on screen together.
  property bool setupPending: true
  function setupWanted() { return Omarchy.hideDockOnSetup(settings.exists, settings.value) }

  Component.onCompleted: {
    setupPending = setupWanted()
    if (!setupPending || !locked) refresh()
  }
  onLockedChanged: if (!locked && setupPending && !busy) refresh()

  function refresh() {
    if (omarchy.reading || (omarchy.change && !omarchy.change.verifying && !omarchy.change.checking)) return
    omarchy.reading = true
    var script = decodeURIComponent(Qt.resolvedUrl("../scripts/dock-state.sh").toString().replace(/^file:\/\//, ""))
    reader.submit(["timeout", "-k", "1", "6", "bash", script])
  }

  Worker {
    id: reader
    stdout: StdioCollector { id: state; waitForEnd: true }
    onDone: function(ok) {
      var rows = ok ? state.text.split("\n") : []
      omarchy.visibility = rows.shift() || ""
      omarchy.background = rows.shift() || ""
      omarchy.running = ok ? rows.shift() === "true" : null
      omarchy.pluginEnabled = Omarchy.pluginEnabled(rows.join("\n"), "omarchy.dock")
      omarchy.ready = true
      omarchy.reading = false
      if (omarchy.change) omarchy.proceed(ok, omarchy.change)
      else if (omarchy.setupPending && !omarchy.locked) {
        if (!omarchy.dismissed && omarchy.active && omarchy.setupWanted()) omarchy.setMode("off", true)
        else omarchy.setupPending = false
      }
    }
  }

  function proceed(ok, change) {
    if (change.checking) {
      change.checking = false
      if (omarchy.setupPending && (omarchy.locked || omarchy.dismissed || !omarchy.setupWanted())) {
        omarchy.change = null
        return
      }
      if (!ok || change.before.visibility !== omarchy.visibility || change.before.background !== omarchy.background
          || change.before.enabled !== omarchy.pluginEnabled || (change.before.enabled === false && omarchy.running)
          || (change.welcome && !omarchy.running)) {
        omarchy.change = null
        omarchy.dock.notify(omarchy.dock.t("settings.dockFailed"))
        return
      }
      omarchy.save(change.prePatch, omarchy.next)
      return
    }
    // Showing it again while the old one still runs would put both docks on
    // screen, so see that it stopped first.
    if (change.confirmDisable && !change.failed) {
      if (ok && omarchy.pluginEnabled === false && !omarchy.running && change.before.visibility === omarchy.visibility
          && change.before.background === omarchy.background) {
        change.confirmDisable = false
        change.verifying = false
        omarchy.next()
        return
      }
      change.failed = true
    }
    if (change.ensureActive && omarchy.info.needsRestart && !change.retried) {
      change.retried = true
      retry.restart()
      return
    }
    if (!ok || change.failed || omarchy.choice !== change.target || omarchy.pluginEnabled !== (change.target !== "minimize")
        || omarchy.visibility !== change.visibility || omarchy.background !== change.background
        || omarchy.running !== omarchy.pluginEnabled) {
      omarchy.change = null
      omarchy.dock.notify(omarchy.dock.t(omarchy.info.needsRestart ? "settings.dockUnavailable" : "settings.dockFailed"))
      return
    }
    if (change.welcome && !omarchy.dismissed) {
      change.postPatch.onboardingAutoHid = change.target === "off"
      if (change.target !== "off") change.postPatch.onboardingSeen = true
    }
    omarchy.save(change.postPatch, function() { omarchy.change = null })
  }

  function save(patch, done) {
    if (!Object.keys(patch).length || omarchy.settings.change(patch, true)) { done(); return }
    omarchy.change = null
    omarchy.refresh()
  }

  // target: off (hidden), minimize (only its minimizing) or on.
  function setMode(target, welcome) {
    if (omarchy.busy || !omarchy.ready || Omarchy.CHOICES.indexOf(target) < 0) return
    var info = omarchy.info, saved = omarchy.settings.value
    if (!info.known || omarchy.pluginEnabled === null) return
    if (target === info.choice && !info.needsRestart && !info.needsVisibility
        && !(target === "minimize" && omarchy.background !== "none")) return
    var plan = Omarchy.dockPlan(target, {
      visibility: omarchy.visibility,
      background: omarchy.background,
      pluginEnabled: omarchy.pluginEnabled,
      savedMode: saved.omarchyDockRestore,
      savedBg: saved.omarchyDockBackgroundRestore
    })
    if (welcome && saved.onboardingHideDock === true) plan.prePatch.onboardingHideDock = false
    plan.target = target
    plan.welcome = !!welcome
    plan.before = { visibility: omarchy.visibility, background: omarchy.background, enabled: omarchy.pluginEnabled }
    plan.visibility = omarchy.visibility
    plan.background = omarchy.background
    plan.steps.forEach(function(step) { if (step[1] === "dock") plan[step[2]] = step[3] })
    // The settings can stay open while something else changes it. Read it again
    // before saving a way back or changing anything.
    plan.checking = true
    omarchy.change = plan
    omarchy.refresh()
  }

  function next() {
    var change = omarchy.change
    if (!change) return
    if (change.failed || !change.steps.length || change.confirmDisable) {
      change.verifying = true
      omarchy.refresh()
      return
    }
    var command = change.steps.shift()
    change.confirmDisable = command[1] === "plugin" && command[2] === "disable" && change.steps.length > 0
    writer.submit(["timeout", "-k", "1", "8"].concat(command))
  }
  // Omarchy's plugin and dock commands write the same file in their own ways,
  // the first a moment after it returns.
  Timer { id: step; interval: 200; onTriggered: omarchy.next() }
  Timer { id: retry; interval: 350; onTriggered: omarchy.refresh() }
  Worker {
    id: writer
    onDone: function(ok) {
      if (!ok) omarchy.change.failed = true
      step.restart()
    }
  }

  // ---- the welcome card -------------------------------------------------------

  property bool dismissed: false
  property bool settled: false
  Timer { running: !omarchy.dock.config.onboardingSeen; interval: 600; onTriggered: omarchy.settled = true }
  readonly property bool hidden: pluginEnabled === true && running === true && visibility === "off"
  readonly property bool welcome: settled && !setupPending && !dismissed && !dock.config.onboardingSeen
    && ready && !busy && info.known

  // It stays on the display where it came up, unless that one goes.
  property string screen: ""
  onWelcomeChanged: if (welcome) pickScreen()
  Connections {
    target: omarchy.welcome ? Quickshell : null
    function onScreensChanged() { omarchy.pickScreen() }
  }
  function pickScreen() {
    var names = Quickshell.screens.map(function(s) { return s ? s.name : "" })
      .filter(function(n) { return n && n !== "FALLBACK" })
    if (names.indexOf(omarchy.screen) >= 0) return
    var focused = Hyprland.focusedMonitor
    omarchy.screen = focused && names.indexOf(focused.name) >= 0 ? focused.name : names[0] || ""
  }

  function dismiss() {
    var config = omarchy.dock.config
    omarchy.dismissed = true
    var patch = {}
    if (!config.onboardingSeen) patch.onboardingSeen = true
    if (omarchy.settings.value.onboardingHideDock === true) patch.onboardingHideDock = false
    if (config.onboardingAutoHid) patch.onboardingAutoHid = false
    if (Object.keys(patch).length) omarchy.settings.change(patch)
  }
}
