pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Hyprland
import Quickshell.Wayland
import "../core/Windows.js" as Windows
import "../core/Workspaces.js" as Workspaces

// The open windows, and what the dock does with them.
//
// Changes to windows are read together, and a window that is still the same
// keeps its object. Focus follows Wayland directly, so switching windows
// leaves workspace sections, geometry and process ownership alone.
Item {
  id: tracker

  // Turns a window's app id into a desktop id (services/Apps.qml).
  required property var keyFor
  // Whether the dock hides from windows, and so needs to know where they are.
  property bool watchPlaces: false
  property bool dockShown: false
  // Not while nobody can see it.
  property bool awake: true

  // On normal workspaces: { key, ws, address, focused, pid, monitor, output, toplevel, source }.
  property var windows: []
  // Window membership changes much less often than the active handle.
  readonly property var byHandle: {
    const index = new Map()
    for (const w of windows) index.set(w.toplevel, w)
    return index
  }
  readonly property var focusedWindow: {
    const active = ToplevelManager.activeToplevel
    return active && active.activated ? byHandle.get(active) || null : null
  }
  // On Omarchy's special:minimized workspace, with the workspace they left as
  // originWs and their title.
  property var minimized: []
  // All of them and, for whoever looks for a process's window, the { pid } of
  // every other window.
  property var mapped: []
  // Where windows are: { ws, special, monitor, at, size, floating, fullscreen }, dialogs included.
  // Outside smart hiding, only fullscreen windows matter.
  property var places: []

  // The user did something with windows here, whatever else was under way.
  signal acted()

  readonly property int activeWs: {
    var m = Hyprland.focusedMonitor
    return m && m.activeWorkspace ? m.activeWorkspace.id : -1
  }

  // ---- reading them ---------------------------------------------------------

  function touch() { Qt.callLater(tracker.read) }

  Instantiator {
    id: rows
    model: Hyprland.toplevels
    delegate: QtObject {
      id: client
      required property var modelData
      // A refresh changes the IPC object for focus history alone. Only
      // changes to these fields should replace a window or its geometry.
      readonly property int pid: modelData.lastIpcObject?.pid || 0
      onPidChanged: if (pid > 0) tracker.finishOpen(modelData.address)
      readonly property string appId: modelData.wayland?.appId || ""
      readonly property string key: appId ? tracker.keyFor(appId) : ""
      readonly property bool minimized: modelData.workspace?.name === Windows.MINIMIZED_WORKSPACE
      readonly property int origin: minimized ? Windows.minimizedOrigin(Windows.ipcList(modelData.lastIpcObject?.tags)) : 0
      // objectAdded publishes the initial values. Before that, both
      // bindings can fire merely to change an undefined value to null.
      property bool ready: false
      Component.onCompleted: ready = true
      readonly property var record: tracker.record(modelData, pid, key, minimized, origin)
      onRecordChanged: if (ready) tracker.touch()

      readonly property bool fullscreen: {
        var ipc = modelData.lastIpcObject
        return !!ipc && ipc.fullscreen >= 2 && !ipc.hidden && ipc.mapped !== false
      }
      readonly property rect bounds: {
        if (!tracker.watchPlaces) return Qt.rect(0, 0, 0, 0)
        const ipc = modelData.lastIpcObject
        if (!ipc || ipc.hidden || ipc.mapped === false) return Qt.rect(0, 0, 0, 0)
        // Each lookup of an IPC sequence crosses the Qt/JavaScript boundary.
        const at = ipc.at, size = ipc.size
        return at && size ? Qt.rect(at[0], at[1], size[0], size[1]) : Qt.rect(0, 0, 0, 0)
      }
      readonly property bool floating: tracker.watchPlaces && !!modelData.lastIpcObject?.floating
      readonly property var place: modelData.workspace && (fullscreen || bounds.width > 0)
        ? { ws: modelData.workspace.id, special: modelData.workspace.id < 0 ? modelData.workspace.name : "",
            monitor: modelData.monitor, floating: floating, fullscreen: fullscreen,
            at: [bounds.x, bounds.y], size: [bounds.width, bounds.height] } : null
      onPlaceChanged: if (ready) tracker.touch()

      // Only watch focus on clients whose geometry can depend on it.
      // Reading the IPC snapshots on every ordinary tile switch is costly.
      readonly property bool movable: {
        if (!tracker.tracking) return false
        const ipc = modelData.lastIpcObject
        return !!ipc?.floating || !!ipc?.grouped?.length || modelData.workspace?.lastIpcObject?.tiledLayout === "scrolling"
      }
      readonly property bool moving: movable && Hyprland.activeToplevel === modelData
      onMovingChanged: {
        if (moving) tracker.movingRow = client
        else if (tracker.movingRow === client) tracker.movingRow = null
      }
    }
    // A new client often starts without either a Wayland handle or a PID.
    // Its bindings signal when there is something to publish.
    onObjectAdded: function(index, object) { if (object.record || object.place) tracker.touch() }
    onObjectRemoved: function(index, object) {
      if (tracker.movingRow === object) tracker.movingRow = null
      tracker.touch()
    }
  }

  // What was still to be read when the dock goes comes too late.
  property bool alive: true

  function read() {
    if (!tracker.alive) return
    var places = [], mapped = [], minimized = [], windows = []
    for (let i = 0; i < rows.count; i++) {
      const row = rows.objectAt(i)
      if (!row) continue
      const place = row.place
      if (place) places.push(place)
      const record = row.record
      if (!record) continue
      mapped.push(record)
      if (record.minimized) minimized.push(record)
      else if (record.ws >= 1) windows.push(record)
    }
    tracker.places = Workspaces.reuse(tracker.places, places)
    tracker.mapped = Workspaces.reuse(tracker.mapped, mapped)
    tracker.minimized = Workspaces.reuse(tracker.minimized, minimized)
    tracker.windows = Workspaces.reuse(tracker.windows, windows)
  }

  function record(t, pid, key, minimized, origin) {
    var w = t.wayland
    if (w && w.parent && !minimized) return null
    if (!w || (!minimized && (!key || !t.workspace || t.workspace.id < 1))) return pid > 1 ? { pid: pid } : null
    var address = String(t.address || "").toLowerCase()
    var out = {
      key: key,
      ws: minimized ? 0 : t.workspace.id,
      monitor: t.monitor,
      output: t.monitor ? t.monitor.name : "",
      address: address && address.indexOf("0x") !== 0 ? "0x" + address : address,
      get focused() { return !this.minimized && !!this.toplevel && !!this.toplevel.activated },
      pid: pid,
      toplevel: w,
      source: t
    }
    if (minimized) {
      out.minimized = true
      out.originWs = origin
      out.title = Windows.clip(w.title || t.lastIpcObject?.title || "", 128)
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
  readonly property bool tracking: watchPlaces && awake
  onTrackingChanged: if (tracking) refresh()
  function refresh() { soon.restart() }
  Timer { id: soon; interval: 120; onTriggered: Hyprland.refreshToplevels() }
  // During a hotplug a workspace can briefly lose its monitor. A fresh
  // client list alone won't tell Quickshell where that workspace went.
  Timer { id: displaysChanged; interval: 120; onTriggered: Hyprland.refreshWorkspaces() }

  // A new window needs a PID and placement. The shell often supplies both
  // on its own. While nothing needs hiding, wait out short-lived windows
  // and ask once for all those still missing from the last client list.
  readonly property var pendingOpens: new Set()
  readonly property bool placingWindows: tracking && collectOpens.running
  onDockShownChanged: if (dockShown && placingWindows) refresh()
  function addressKey(value) { return String(value).split(",", 1)[0].replace(/^0x/i, "").toLowerCase() }
  function finishOpen(address) {
    if (!pendingOpens.size || !pendingOpens.delete(addressKey(address))) return false
    if (!pendingOpens.size) collectOpens.stop()
    return true
  }
  Timer {
    id: collectOpens
    interval: 350
    onTriggered: {
      if (!tracker.pendingOpens.size) return
      tracker.pendingOpens.clear()
      Hyprland.refreshToplevels()
    }
  }

  // Focusing a tile or changing workspace normally leaves geometry alone.
  // A floating window can have moved since the last poll, and scrolling
  // and grouped layouts can move windows on focus alone. Check on entry
  // and exit so the last move before a focus switch is never missed.
  property QtObject movingRow: null
  onMovingRowChanged: if (tracking) refresh()
  // Nor does it say when a floating window is dragged about or resized, so look
  // for as long as one has the focus.
  Timer {
    interval: 1000
    repeat: true
    running: !!tracker.movingRow?.modelData?.lastIpcObject?.floating
    onTriggered: Hyprland.refreshToplevels()
  }

  // ---- asking for attention -------------------------------------------------

  // One timer for the next request to settle or pulse to end, on every dock.
  property var attention: ({ requests: {}, urgent: {}, nextAt: 0 })
  readonly property var urgent: attention.urgent
  readonly property bool hasRequests: Object.keys(attention.requests).length > 0

  function checkAttention(event, data) {
    const active = tracker.focusedWindow
    // Between requests only a disputed focus matters. Keep the hint on
    // the current state without publishing a new set of badges or timers.
    if (!hasRequests && event !== "urgent") {
      const address = active && event ? Windows.attentionAddress(event, data) : ""
      tracker.attention.focus = Windows.disputedFocus(tracker.attention.focus, active, event, address)
      return
    }
    var now = Date.now()
    var next = Windows.updateAttention(tracker.attention, tracker.windows, now, event, data, active)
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
  onWindowsChanged: if (hasRequests) checkAttention()
  onFocusedWindowChanged: if (hasRequests || attention.focus) checkAttention()

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      const name = event.name
      switch (name) {
      case "urgent": case "activewindowv2":
        tracker.checkAttention(name, event.data)
        break
      case "activespecial": case "activespecialv2": case "dpms":
        Hyprland.refreshMonitors()
        break
      case "openwindow":
        if (tracker.tracking && tracker.dockShown) tracker.refresh()
        else {
          tracker.pendingOpens.add(tracker.addressKey(event.data))
          if (!collectOpens.running) collectOpens.start()
        }
        break
      case "closewindow":
        if (tracker.hasRequests || tracker.attention.focus) tracker.checkAttention(name, event.data)
        if (tracker.finishOpen(event.data) && !tracker.minimized.length) break
        if (tracker.tracking || tracker.minimized.length) tracker.refresh()
        break
      case "movewindowv2":
        if (tracker.tracking || tracker.minimized.length || event.data.includes(Windows.MINIMIZED_WORKSPACE)) tracker.refresh()
        break
      case "fullscreen":
        tracker.refresh()
        break
      case "moveworkspacev2":
        // Moving a visible workspace can change the active workspace of
        // both outputs without a separate focus event for each of them.
        Qt.callLater(Hyprland.refreshMonitors)
        if (tracker.tracking) tracker.refresh()
        break
      case "monitoraddedv2": case "monitorremoved":
        displaysChanged.restart()
        if (tracker.tracking) tracker.refresh()
        break
      case "changefloatingmode": case "configreloaded":
        if (tracker.tracking) tracker.refresh()
        break
      }
    }
  }

  // ---- actions --------------------------------------------------------------

  function at(w) { return "window = \"address:" + w.address + "\"" }
  function addressable(w) { return !!w && /^0x[0-9a-f]+$/i.test(w.address) }
  function dispatch(name, args) { Hyprland.dispatch("hl.dsp." + name + "({ " + args + " })") }

  function goTo(ws, monitor) {
    if (!Workspaces.canVisit(ws)) return false
    tracker.acted()
    // A quick switch back can arrive before activeWs reflects the first
    // switch. Check where we are when Hyprland executes each request.
    Hyprland.dispatch(`function()
      local id, name = ${Number(ws)}, ${monitor ? JSON.stringify(monitor) : "nil"}
      local active = hl.get_active_workspace()
      if active and active.id == id and (not name or (active.monitor and active.monitor.name == name)) then return end
      if name then
        -- As in Omarchy's bar, a slot belongs to the display it was
        -- picked on, including one that has no workspace yet.
        if o and o.workspaces and o.workspaces.focus then
          hl.dispatch(o.workspaces.focus(${Workspaces.spaceSlot(ws)}, name))
          return
        end
        local monitor = hl.get_monitor(name)
        if not monitor then return end
        if not monitor.focused then hl.dispatch(hl.dsp.focus({ monitor = name })) end
      end
      hl.dispatch(hl.dsp.focus({ workspace = tostring(id) }))
    end`)
    return true
  }

  function focusWindow(w) { if (w) tracker.activate([w]) }

  function activate(list) {
    if (!list.length) return
    tracker.acted()
    // A newly mapped Wayland window may not have a Hyprland address yet.
    if (list.some(w => !tracker.addressable(w))) {
      const w = Windows.nextWindow(list)
      if (w.toplevel) w.toplevel.activate()
      return
    }
    tracker.focusGroup(list, 1, false)
  }

  // Walk the windows in icon order, including any apps in overflow.
  function cycleWorkspace(section, step, keepPointer) {
    if (!section || !Workspaces.canVisit(section.id)) return
    const list = []
    for (const item of section.items) for (const w of item.windows) {
      if (w.ws === section.id) list.push(w)
    }
    if (!list.length) return
    tracker.acted()
    tracker.focusGroup(list, step, keepPointer)
  }

  // Include the original workspace so Hyprland can skip any windows
  // that have moved by the time it receives the request.
  function windowArguments(list) {
    const choices = []
    for (const w of list) {
      if (tracker.addressable(w) && Workspaces.canVisit(w.ws))
        choices.push(`{ id = "${w.address}", ws = ${Number(w.ws)} }`)
    }
    return choices.join(", ")
  }

  // Two clicks or scroll steps can arrive before Wayland reports the first
  // focus change. Decide in Hyprland, where the previous step has completed.
  function focusGroup(list, step, keepPointer) {
    const choices = tracker.windowArguments(list)
    if (!choices) return
    Hyprland.dispatch(`function()
      local choices = { ${choices} }
      local active = (#choices > 1 or ${!!keepPointer}) and hl.get_active_window()
      local current = active and active.address
      local step = ${step < 0 ? -1 : 1}
      local at = step == 1 and 0 or 1
      for i, choice in ipairs(choices) do
        if choice.id == current then at = i break end
      end
      for i = 1, #choices do
        at = (at + step - 1) % #choices + 1
        local choice = choices[at]
        if choice.id == current then return end
        local target = hl.get_window("address:" .. choice.id)
        if target and target.mapped and target.workspace and target.workspace.id == choice.ws then
          -- Only a physical wheel needs the pointer to stay on the number.
          local cursor = ${keepPointer ? "hl.get_cursor_pos()" : "nil"}
          hl.dispatch(hl.dsp.focus({ window = target }))
          -- Raising a tile changes Alt+Tab order. Restoring can change
          -- whether a window floats before the dock hears about it.
          if target.floating then
            hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = target }))
          end
          local after = cursor and hl.get_cursor_pos()
          if cursor and after and (cursor.x ~= after.x or cursor.y ~= after.y) then
            hl.dispatch(hl.dsp.cursor.move({ x = cursor.x, y = cursor.y }))
          end
          return
        end
      end
    end`)
  }

  function moveTo(list, ws, monitor, fresh) {
    if (!Workspaces.canVisit(ws) || !monitor) return
    const choices = tracker.windowArguments(list)
    if (!choices) return
    tracker.acted()
    // Check a new slot once for the whole group, before the first window
    // creates it. Neither an unplug nor another client should redirect a drop.
    Hyprland.dispatch(`function()
      local id, name = ${Number(ws)}, ${JSON.stringify(monitor)}
      local before, monitor = hl.get_workspace(id), hl.get_monitor(name)
      if not monitor then return end
      if before and (${!!fresh} or not before.monitor or before.monitor.name ~= name) then return end
      if not before and o and o.workspaces and o.workspaces.workspace_id
         and o.workspaces.workspace_id(monitor, ${Workspaces.spaceSlot(ws)}) ~= id then return end
      for _, choice in ipairs({ ${choices} }) do
        local win = hl.get_window("address:" .. choice.id)
        if win and win.mapped and win.workspace and win.workspace.id == choice.ws then
          hl.dispatch(hl.dsp.window.move({ window = win, workspace = tostring(id), follow = false }))
        end
      end
      -- Hyprland creates an empty slot on the focused monitor. Bring
      -- only a workspace we just made to the dock that received the drop.
      if not before then
        local target = hl.get_workspace(id)
        if target and target.monitor and target.monitor.name ~= name then
          hl.dispatch(hl.dsp.workspace.move({ workspace = tostring(id), monitor = name }))
        end
      end
    end`)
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

  function minimizeFocused() { tracker.minimize(tracker.focusedWindow) }

  function restore(w, ws, output) {
    var live = Windows.liveMinimized(w, tracker.minimized)
    var target = Workspaces.canVisit(ws) ? Number(ws) : tracker.activeWs
    // Activating a window that is still on special:minimized would show that
    // whole workspace, so only move one that can be moved first.
    if (!tracker.addressable(live) || !Workspaces.canVisit(target)) return
    tracker.acted()
    tracker.dispatch("window.set_prop", "prop = \"no_anim\", value = \"1\", " + tracker.at(live))
    // A missing workspace is created on the focused display. Select its
    // home first, but leave an existing workspace wherever it is now.
    Hyprland.dispatch(`function()
      local id, name = ${target}, ${output ? JSON.stringify(output) : "nil"}
      local monitor = name and not hl.get_workspace(id) and hl.get_monitor(name)
      if monitor and not monitor.focused then hl.dispatch(hl.dsp.focus({ monitor = name })) end
      hl.dispatch(hl.dsp.window.move({ workspace = tostring(id), follow = false, ${tracker.at(live)} }))
    end`)
    if (tracker.still.indexOf(live.address) < 0) tracker.still = tracker.still.concat([live.address])
    animateAgain.restart()
    tracker.untag(live)
    tracker.focusGroup([{ address: live.address, ws: target }], 1, false)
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
