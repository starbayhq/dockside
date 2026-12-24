import QtQuick
import Quickshell.Hyprland
import "../core/Previews.js" as Previews
import "../core/Windows.js" as Windows
import "../core/Workspaces.js" as Workspaces

// The open windows, and what the dock does with them.
//
// Every window has a small watcher. Whatever changes, all windows are read once,
// right after, and a window that is still the same keeps its object, so nothing
// that shows it has to update.
Item {
  id: tracker

  // Turns a window's app id into a desktop id (services/Apps.qml).
  required property var keyFor
  // Whether the dock hides from windows, and so needs to know where they are.
  property bool watchPlaces: false
  // Not while nobody can see it.
  property bool awake: true

  // On normal workspaces: { key, ws, address, focused, pid, monitor, output, toplevel, source }.
  property var windows: []
  // On Omarchy's special:minimized workspace, with the workspace they left as
  // originWs and their title.
  property var minimized: []
  // All of them and, for whoever looks for a process's window, the { pid } of
  // every other window.
  property var mapped: []
  // Where windows are: { ws, monitor, at, size, fullscreen }, dialogs included.
  property var places: []

  // The user did something with windows here, whatever else was under way.
  signal acted()

  readonly property int activeWs: {
    var m = Hyprland.focusedMonitor
    return m && m.activeWorkspace ? m.activeWorkspace.id : -1
  }

  // ---- reading them ---------------------------------------------------------

  onKeyForChanged: tracker.touch()
  function touch() { Qt.callLater(tracker.read) }

  Instantiator {
    model: Hyprland.toplevels
    delegate: QtObject {
      required property var modelData
      readonly property var wayland: modelData.wayland
      readonly property var stamp: [modelData.address, modelData.workspace, modelData.monitor, modelData.lastIpcObject,
        wayland && [wayland.appId, wayland.activated, wayland.parent],
        modelData.workspace && modelData.workspace.name === Windows.MINIMIZED_WORKSPACE && wayland && wayland.title]
      onStampChanged: tracker.touch()
    }
    onObjectAdded: tracker.touch()
    onObjectRemoved: tracker.touch()
  }

  property var known: new Map()
  property string placed: ""

  // What was still to be read when the dock goes comes too late.
  property bool alive: true

  function read() {
    if (!tracker.alive) return
    var known = new Map(), places = [], floating = false
    var mapped = []
    Hyprland.toplevels.values.forEach(function(t) {
      var ipc = t.lastIpcObject || {}
      if (t.workspace && ipc.at && ipc.size && !ipc.hidden && ipc.mapped !== false)
        places.push({ ws: t.workspace.id, monitor: t.monitor, at: [ipc.at[0], ipc.at[1]], size: [ipc.size[0], ipc.size[1]],
          fullscreen: ipc.fullscreen >= 2 })
      if (ipc.floating && t.wayland && t.wayland.activated) floating = true
      var record = tracker.record(t, ipc)
      if (!record) return
      var before = tracker.known.get(t)
      if (before && Object.keys(record).every(function(k) { return before[k] === record[k] })) record = before
      known.set(t, record)
      mapped.push(record)
    })
    tracker.known = known
    tracker.floating = floating
    var signature = JSON.stringify(places.map(function(p) { return [p.ws, p.monitor && p.monitor.id, p.at, p.size, p.fullscreen] }))
    if (signature !== tracker.placed) { tracker.placed = signature; tracker.places = places }
    tracker.mapped = Workspaces.reuse(tracker.mapped, mapped)
    tracker.minimized = Workspaces.reuse(tracker.minimized, mapped.filter(function(w) { return w.minimized === true }))
    tracker.windows = Workspaces.reuse(tracker.windows, mapped.filter(function(w) { return w.ws >= 1 }))
  }

  function record(t, ipc) {
    var w = t.wayland, pid = ipc.pid || 0
    var minimized = !!t.workspace && t.workspace.name === Windows.MINIMIZED_WORKSPACE
    if (w && w.parent && !minimized) return null
    if (!w || (!minimized && (!w.appId || !t.workspace || t.workspace.id < 1))) return pid > 1 ? { pid: pid } : null
    var address = String(t.address || "").toLowerCase()
    var out = {
      key: w.appId ? tracker.keyFor(w.appId) : "",
      ws: minimized ? 0 : t.workspace.id,
      monitor: t.monitor,
      output: t.monitor ? t.monitor.name : "",
      address: address && address.indexOf("0x") !== 0 ? "0x" + address : address,
      focused: !minimized && !!w.activated,
      pid: pid,
      toplevel: w,
      source: t
    }
    if (minimized) {
      out.minimized = true
      out.originWs = Windows.minimizedOrigin(Windows.ipcList(ipc.tags))
      out.title = Windows.clip(w.title || ipc.title || "", 128)
    }
    return out
  }

  // A window with its place and how recently it had the focus, for a preview.
  // Read when asked for: these change all the time.
  function withPlace(w) {
    var ipc = w.source ? w.source.lastIpcObject || {} : {}
    return Object.assign({}, w, { at: ipc.at || null, size: ipc.size || null,
      focusHistory: typeof ipc.focusHistoryID === "number" ? ipc.focusHistoryID : -1 })
  }

  // Hyprland says that a window moved, but not where to. Nobody asked while the
  // dock had no use for it.
  onWatchPlacesChanged: if (watchPlaces) refresh()
  function refresh() { soon.restart() }
  Timer { id: soon; interval: 120; onTriggered: Hyprland.refreshToplevels() }
  // Nor does it say when a floating window is dragged about or resized, so look
  // for as long as one has the focus.
  property bool floating: false
  Timer {
    interval: 1000
    repeat: true
    running: tracker.watchPlaces && tracker.floating && tracker.awake
    onTriggered: Hyprland.refreshToplevels()
  }

  // ---- asking for attention -------------------------------------------------

  // One timer for the next request to settle or pulse to end, on every dock.
  property var attention: ({ requests: {}, urgent: {}, nextAt: 0 })
  readonly property var urgent: attention.urgent

  function checkAttention(event, data) {
    var now = Date.now()
    var next = Windows.updateAttention(tracker.attention, tracker.windows, now, event, data)
    if (next === tracker.attention) return
    var reschedule = next.nextAt !== tracker.attention.nextAt || !attentionTimer.running
    tracker.attention = next
    if (!next.nextAt) attentionTimer.stop()
    else if (reschedule) {
      attentionTimer.interval = Math.max(1, next.nextAt - now)
      attentionTimer.restart()
    }
  }
  Timer { id: attentionTimer; onTriggered: tracker.checkAttention() }
  // The windows can be up to date before Hyprland's event arrives.
  onWindowsChanged: if (attention.focus || Object.keys(attention.requests).length) checkAttention()

  readonly property var placeEvents: ["openwindow", "closewindow", "movewindowv2", "changefloatingmode",
    "fullscreen", "workspacev2", "activewindowv2", "moveworkspacev2"]
  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (event.name === "urgent" || event.name === "activewindowv2" || event.name === "closewindow")
        tracker.checkAttention(event.name, event.data)
      else if (event.name === "activespecial" || event.name === "activespecialv2" || event.name === "dpms")
        Hyprland.refreshMonitors()
      if (tracker.watchPlaces ? tracker.placeEvents.indexOf(event.name) >= 0
          : event.name === "fullscreen" || event.name === "openwindow"
            || ((event.name === "movewindowv2" || event.name === "closewindow")
              && (tracker.minimized.length || String(event.data || "").indexOf(Windows.MINIMIZED_WORKSPACE) >= 0)))
        tracker.refresh()
    }
  }

  // ---- actions --------------------------------------------------------------

  function at(w) { return "window = \"address:" + w.address + "\"" }
  function addressable(w) { return !!w && /^0x[0-9a-f]+$/i.test(w.address) }
  function dispatch(name, args) { Hyprland.dispatch("hl.dsp." + name + "({ " + args + " })") }

  function goTo(ws) {
    if (!Workspaces.canVisit(ws)) return false
    tracker.acted()
    if (Number(ws) !== tracker.activeWs) tracker.dispatch("focus", "workspace = \"" + Number(ws) + "\"")
    return true
  }

  function raise(w) {
    tracker.dispatch("focus", tracker.at(w))
    tracker.dispatch("window.alter_zorder", "mode = \"top\", " + tracker.at(w))
  }

  function focusWindow(w) {
    if (!w) return
    tracker.acted()
    if (tracker.addressable(w)) tracker.raise(w)
    else w.toplevel.activate()
  }

  function moveTo(list, ws) {
    if (!Workspaces.isSpaceId(ws)) return
    tracker.acted()
    list.forEach(function(w) {
      if (tracker.addressable(w)) tracker.dispatch("window.move", "workspace = \"" + ws + "\", follow = false, " + tracker.at(w))
    })
  }

  // Closes the windows this item had when it was picked, wherever they went.
  function close(item, ws) {
    Windows.liveWindows(item.windows, tracker.windows, item.key, ws).forEach(function(w) { w.toplevel.close() })
  }

  // Omarchy tags a minimized window with the workspace it left.
  function untag(w, except) {
    var tags = w.source && w.source.lastIpcObject ? Windows.ipcList(w.source.lastIpcObject.tags) : []
    Windows.minimizedOriginTags(tags).forEach(function(tag) {
      if (tag !== except) tracker.dispatch("window.tag", "tag = \"-" + tag + "\", " + tracker.at(w))
    })
  }

  function minimize(w) {
    if (!tracker.addressable(w) || !Workspaces.canVisit(w.ws)) return
    tracker.acted()
    var tag = "omarchy-minimized-from-" + Number(w.ws)
    tracker.untag(w, tag)
    tracker.dispatch("window.tag", "tag = \"+" + tag + "\", " + tracker.at(w))
    tracker.dispatch("window.move", "workspace = \"" + Windows.MINIMIZED_WORKSPACE + "\", follow = false, " + tracker.at(w))
    // Focus would otherwise follow the window onto special:minimized.
    if (Number(w.ws) === tracker.activeWs) tracker.dispatch("focus", "workspace = \"" + Number(w.ws) + "\"")
    tracker.refresh()
  }

  function minimizeFocused() {
    tracker.minimize(tracker.windows.find(function(w) { return w.focused }))
  }

  function restore(w, ws) {
    var live = Windows.liveMinimized(w, tracker.minimized)
    var target = Workspaces.canVisit(ws) ? Number(ws) : tracker.activeWs
    // Activating a window that is still on special:minimized would show that
    // whole workspace, so only move one that can be moved first.
    if (!tracker.addressable(live) || !Workspaces.canVisit(target)) return
    tracker.acted()
    tracker.dispatch("window.set_prop", "prop = \"no_anim\", value = \"1\", " + tracker.at(live))
    tracker.dispatch("window.move", "workspace = \"" + target + "\", follow = false, " + tracker.at(live))
    if (tracker.still.indexOf(live.address) < 0) tracker.still = tracker.still.concat([live.address])
    animateAgain.restart()
    tracker.untag(live)
    tracker.raise(live)
    tracker.refresh()
  }

  function closeMinimized(w) {
    var live = Windows.liveMinimized(w, tracker.minimized)
    if (live) live.toplevel.close()
  }

  // Restored windows whose animations are still off. Never leave one that way.
  property var still: []
  function flushStill() {
    animateAgain.stop()
    tracker.still.forEach(function(address) {
      tracker.dispatch("window.set_prop", "prop = \"no_anim\", value = \"unset\", window = \"address:" + address + "\"")
    })
    tracker.still = []
  }
  Component.onDestruction: { alive = false; flushStill() }
  Timer { id: animateAgain; interval: 400; onTriggered: tracker.flushStill() }
}
