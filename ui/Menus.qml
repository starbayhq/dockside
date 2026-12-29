import QtQuick
import qs.Commons as Commons
import "../core/Agents.js" as Agents
import "../core/Config.js" as Config
import "../core/Fit.js" as Fit
import "../core/Folders.js" as Folders
import "../core/Windows.js" as Windows
import "../core/Workspaces.js" as Workspaces

// What the dock's menus hold: the one on a right click (ui/ContextMenu.qml
// shows it) and the list behind », of what doesn't fit (ui/OverflowMenu.qml).
//
// A menu can stay open while its window closes, another takes its place or the
// icon it hangs on moves out of sight, so it is tied to what it is about, not to
// the icon, and looks that up again before doing anything.
Item {
  id: menus

  required property var dockWindow
  readonly property var dock: dockWindow.dock

  // { text, run } rows, with
  //   icon            what it does (core/Icons.js)
  //   checked()       whether this is the current choice
  //   toplevel        a window whose check mark follows focus
  //   header          no row but a title, or a line when empty
  //   submenu, back   other rows, shown in this menu's place
  //   state, count…   for agents (ui/ContextMenu.qml)
  property var entries: []
  property Item anchor: null
  // Anchor the list to » for overflow, or to the dock for keyboard access.
  // A context menu borrows that anchor. Back returns to the same list.
  property Item listAnchor: null
  readonly property bool overflowOpen: !!listAnchor
  readonly property bool contextOpen: !!anchor && entries.length > 0
  readonly property bool open: overflowOpen || contextOpen

  // What it is about: an app, a pin, a folder, a minimized window, or
  // nothing that can go away.
  property var owner: null

  function show(anchor, entries, owner) {
    dockWindow.hovered = null
    dockWindow.closePreview()
    menus.entries = entries
    menus.owner = owner || null
    menus.anchor = anchor
    if (anchor !== menus.listAnchor) menus.listAnchor = null
  }
  function close() {
    menus.listAnchor = null
    menus.closeContext()
  }
  function closeContext() {
    menus.anchor = null
    menus.owner = null
    if (menus.entries.length) menus.entries = []
  }

  // ---- still about something? -------------------------------------------------

  // Only a menu with an owner needs to follow window or workspace changes.
  Connections {
    target: menus.owner ? menus.dockWindow : null
    function onSectionsChanged() { menus.check() }
    function onPinsChanged() { menus.check() }
    // "Restore here" and a pin's new window refer to this display's
    // current workspace. Don't move a different action under the pointer.
    function onMonitorWsChanged() {
      if (menus.owner?.window || menus.owner?.pin) menus.close()
    }
  }
  Connections {
    target: menus.owner ? menus.dock : null
    function onConfigChanged() { if (menus.owner?.folder) menus.check() }
    function onMinimizedWindowsChanged() { menus.check() }
    function onWindowsChanged() { menus.checkWindows() }
  }

  function check() {
    var o = menus.owner
    if (!o) return
    if (o.folder) { if (!o.current()) menus.close(); return }
    if (o.window) {
      var live = Windows.liveMinimized(o.window, menus.dock.minimizedWindows)
      if (!live) menus.close()
      else if (live.originWs !== o.window.originWs) menus.openMinimized(menus.anchor, live)
      else if (o.output !== menus.restoreOutput) menus.close()
      return
    }
    if (o.pin) { if (!menus.dockWindow.pins.includes(o.key)) menus.close(); return }
    var section = menus.dockWindow.sections.find(function(s) { return s.id === o.ws })
    if (!section || !section.items.some(function(i) { return i.key === o.key })) menus.close()
  }
  // The same windows must still be here even while the Minimize submenu
  // has replaced the app's rows.
  function checkWindows() {
    var o = menus.owner
    if (!o || !o.choices) return
    if (!Windows.sameChoices(o.choices, menus.dock.windows, o.key, o.ws)) menus.close()
  }

  // ---- an app -------------------------------------------------------------------

  function openApp(anchor, item, ws) {
    var d = menus.dock
    function live(rows) { return Windows.liveWindows(rows, d.windows, item.key, ws) }
    var choices = Windows.windowChoices(item.windows)
    choices.forEach(function(row, i) { if (!row.title) row.title = d.t("menu.window", i + 1) })
    var out = [{ header: d.t("menu.windows") }].concat(choices.map(function(row) {
      return { text: row.title, toplevel: row.toplevel, run: function() { d.focusWindow(live([row])[0]) } }
    }), menus.agentEntries(item, ws, choices.length === 1), [{ header: "" }])

    if (d.entry(item.key)) out.push({
      text: d.t("menu.newWindow", dockWindow.workspaceLabel(ws)), icon: "openNew",
      run: function() { if (dockWindow.goTo(ws)) d.launch(item.key) }
    }, menus.keepRow(item.key))
    function minimize(rows) { live(rows).forEach(function(w) { d.minimizeWindow(w) }) }
    out.push(choices.length === 1 ? { text: d.t("menu.minimize"), icon: "minimize", run: function() { minimize(choices) } } : {
      text: d.t("menu.minimize"), icon: "minimize",
      submenu: choices.map(function(row) {
        return { text: row.title, toplevel: row.toplevel, run: function() { minimize([row]) } }
      }).concat([{ header: "" }, { text: d.t("menu.minimizeAll", choices.length), icon: "minimize", run: function() { minimize(choices) } }])
    }, {
      text: choices.length === 1 ? d.t("menu.close") : d.t("menu.closeAll", choices.length),
      icon: choices.length === 1 ? "close" : "closeAll",
      run: function() { d.closeWindows(item, ws) }
    })
    menus.show(anchor, out, { key: item.key, ws: ws, choices: choices })
  }

  function keepRow(key) {
    var d = menus.dock
    return { text: d.t("menu.keep"), icon: "pin", checked: () => d.pinned(key), run: function() { d.togglePin(key) } }
  }

  // At the front of the dock, it stands for all its windows, which are on other
  // displays.
  function openPin(anchor, key) {
    var d = menus.dock
    var windows = d.windows.filter(function(w) { return w.key === key }), here = dockWindow.monitorWs
    var choices = Windows.windowChoices(windows)
    var out = !choices.length ? [] : [{ header: d.t("menu.windows") }].concat(choices.map(function(row, i) {
      return { text: row.title || d.t("menu.window", i + 1), toplevel: row.toplevel, run: function() {
        d.focusWindow(Windows.liveWindows([row], d.windows, key, null)[0])
      } }
    }), [{ header: "" }])
    out.push({ text: windows.length ? d.t("menu.newWindow", dockWindow.workspaceLabel(here)) : d.t("menu.open"), icon: "openNew",
      run: function() { if (dockWindow.goTo(here)) d.launch(key) } }, menus.keepRow(key))
    dockWindow.closeFolder()
    menus.show(anchor, out, { pin: true, key: key, ws: null, choices: choices })
  }

  // The agents herdr runs in a terminal, or T3 Code's latest threads, each of
  // which opens where it runs. Threads of one project fold into a group.
  function agentEntries(item, ws, only) {
    var d = menus.dock
    var rows = d.agentSummary(item.windows).rows
    if (!rows.length) return []
    function entry(r, more) {
      var owner = item.windows.find(function(w) { return w.address === r.address })
      return Object.assign({ text: r.text, state: r.state, run: function() { d.openAgentRow(r, owner, ws) } }, more)
    }
    var herdr = rows[0].pane !== undefined
    var out = [{ header: "" }, { header: d.t(herdr ? "menu.agents" : "menu.threads") }]
    if (herdr) rows.forEach(function(r) { out.push(entry(r)) })
    else Agents.groupThreadRows(rows).forEach(function(g) {
      if (g.kind !== "group") { out.push(entry(g.row, { note: g.note, projectIcon: g.icon })); return }
      out.push({ text: g.title, groupId: g.id, projectIcon: g.icon, count: Commons.I18n.formatNumber(g.count),
        state: g.state, toggle: true })
      g.rows.forEach(function(r, i) {
        out.push(entry(r, { parentGroup: g.id, tree: i === g.rows.length - 1 ? "last" : "mid" }))
      })
    })
    // The app's only window is a click away already, so Enter opens a thread.
    if (only) out.find(function(e) { return e.run }).defaultAction = true
    return out
  }

  // ---- a minimized window -------------------------------------------------------

  // A dock can disappear with its screen. Compare the name the menu
  // showed, and let the binding settle before closing clears its owner.
  readonly property string restoreOutput: owner?.window && Workspaces.canVisit(owner.window.originWs)
    ? dock.dockForWorkspace(owner.window.originWs)?.screen?.name || "" : ""
  onRestoreOutputChanged: if (owner?.window && owner.output !== restoreOutput) Qt.callLater(menus.check)

  function openMinimized(anchor, win) {
    var d = menus.dock, here = dockWindow.monitorWs, from = win.originWs
    const destination = Workspaces.canVisit(from) ? d.dockForWorkspace(from) : null
    var out = win.title ? [{ header: win.title }] : []
    out.push({ text: d.t("menu.restoreHere"), icon: "window", defaultAction: true, run: function() { d.restoreMinimized(win, dockWindow.monitorWs) } })
    if (Workspaces.canVisit(from) && from !== here) {
      const label = destination && destination !== dockWindow && destination.screen
        ? d.t("menu.restoreOnDisplay", destination.workspaceLabel(from), destination.screen.name)
        : d.t("menu.restoreToSpace", dockWindow.workspaceLabel(from))
      out.push({ text: label, icon: "bring", run: function() { d.restoreMinimized(win, from) } })
    }
    out.push({ header: "" }, { text: d.t("menu.close"), icon: "close", run: function() { d.closeMinimized(win) } })
    dockWindow.closeFolder()
    menus.show(anchor, out, { window: win, output: destination?.screen?.name || "" })
  }

  // ---- a folder -----------------------------------------------------------------

  function openFolder(icon, anchor) {
    var d = menus.dock, folder = icon.folder, index = icon.index
    // Two shortcuts can share a path. A settings reload can put the
    // other one at this index while the menu is still on screen.
    const entry = { kind: "folder", index: index }
    const key = menus.overflowKey(entry, folder)
    function current() { return !!d.files && key === menus.overflowKey(entry, d.config.folders[index]) }
    function pick(name, values) {
      return values.map(function(value) {
        var patch = {}
        patch[name] = value
        return { text: d.t("folder." + name + "." + value), checked: () => folder[name] === value,
          run: function() { if (current()) d.editFolder(index, patch) } }
      })
    }
    dockWindow.closeFolder()
    menus.show(anchor || icon, [].concat(
      { header: d.t("folder.sortBy") }, pick("sort", Folders.FOLDER_SORTS),
      { header: d.t("folder.displayAs") }, pick("display", Folders.FOLDER_DISPLAYS),
      { header: d.t("folder.viewAs") }, pick("view", Folders.FOLDER_VIEWS),
      { header: "" },
      { text: d.t("folder.openInFiles"), icon: "reveal", run: function() { if (current()) d.files.open(folder.path) } },
      { text: d.t("folder.remove"), icon: "remove", run: function() { if (current()) d.editFolder(index, null) } }),
      { folder: true, current: current })
  }

  // ---- the dock itself ----------------------------------------------------------

  function openSettings(anchor) {
    var d = menus.dock
    function smart() { return d.config.autohide === "smart" }
    menus.show(anchor, [
      { text: d.t("settings.position"), icon: "move", submenu: d.positions.map(function(edge) {
        return { text: d.t("settings.option." + edge), checked: () => edge === dockWindow.position,
          run: function() { d.setOption("position", edge) } }
      }) },
      { text: d.t("menu.autohideSmart"), icon: "hide", checked: smart, run: function() { d.setOption("autohide", smart() ? "off" : "smart") } },
      { text: d.t("menu.settings"), icon: "settings", run: function() { d.settingsOpen = true } }
    ])
  }

  function submenu(entries, index) {
    var entry = entries[index]
    return [{ text: entry.text, icon: "back", back: entries, backIndex: index }, { header: "" }].concat(entry.submenu)
  }

  // ---- what doesn't fit -----------------------------------------------------------

  function toggleOverflow(anchor) {
    var opening = menus.listAnchor !== anchor
    menus.close()
    dockWindow.closeFolder()
    dockWindow.closePreview()
    dockWindow.hovered = null
    if (opening) menus.listAnchor = anchor
  }

  // The rows are places in the dock ({ kind, key, index }, Fit.hidden), and
  // this is what is there now.
  function overflowValue(entry) {
    if (entry.kind === "folder") return menus.dock.config.folders[entry.index]
    if (entry.kind === "pin") return dockWindow.pins[entry.index] && { key: dockWindow.pins[entry.index] }
    if (entry.kind === "minimized") return dockWindow.minimizedAt(entry.index)
    if (entry.kind === "app") {
      var section = dockWindow.sectionsById[entry.key]
      return section && section.items[entry.index]
    }
    return null
  }
  // Tells whether it is still the same one.
  function overflowKey(entry, item) {
    if (entry.index !== undefined && !item) return ""
    var key = [entry.kind, entry.key]
    if (entry.kind === "app" || entry.kind === "pin") key.push(item.key)
    // Two folders can share a path but not a name or its options.
    else if (entry.kind === "folder") key.push(item.path, item.name, item.icon, item.sort, item.display, item.view)
    else if (entry.kind === "minimized") key.push(item.address, item.key)
    return JSON.stringify(key)
  }
  function overflowIcon(entry, item) {
    if (!item) return ""
    if (entry.kind === "folder") return menus.dock.files?.folderIcon(item.icon) || ""
    return item.key ? menus.dock.iconFor(item.key) : ""
  }
  function overflowLabel(entry, item) {
    var d = menus.dock
    if (entry.kind === "button") return d.appsButtonName
    if (entry.kind === "workspace") return dockWindow.workspaceName(entry.key)
    if (!item) return ""
    if (entry.kind === "pin") return d.nameFor(item.key)
    if (entry.kind === "app") return d.t("overflow.app", dockWindow.workspaceLabel(entry.key), d.nameFor(item.key))
    if (entry.kind === "minimized") return Windows.minimizedTooltip(item.key ? d.nameFor(item.key) : "", item.title)
    return d.folderLabels[entry.index] || item.name || item.path
  }
  // context: a right click.
  function overflowRun(entry, context, value) {
    if (!menus.overflowOpen || menus.contextOpen) return
    var d = menus.dock
    // A focus change makes new objects between press and release, so go by the
    // key but act on what is there now.
    var item = menus.overflowValue(entry), key = menus.overflowKey(entry, value)
    if (!key || key !== menus.overflowKey(entry, item)) { menus.close(); return }
    // A folder takes the keyboard before it closes this list.
    if (!context && entry.kind !== "folder") menus.close()
    if (entry.kind === "app") {
      if (context) menus.openApp(menus.listAnchor, item, Number(entry.key))
      else d.activate(item)
    } else if (entry.kind === "pin") {
      if (context) menus.openPin(menus.listAnchor, item.key)
      else d.openPin(item.key, dockWindow.monitorWs)
    } else if (entry.kind === "minimized") {
      if (context) menus.openMinimized(menus.listAnchor, item)
      else d.restoreMinimized(item, dockWindow.monitorWs)
    } else if (entry.kind === "folder") {
      var icon = dockWindow.folderIcon(entry.index)
      if (!icon) menus.close()
      else if (context) menus.openFolder(icon, menus.listAnchor)
      else dockWindow.toggleFolder(icon)
    } else if (context) menus.openSettings(menus.listAnchor)
    else if (entry.kind === "workspace") dockWindow.goTo(Number(entry.key))
    else d.openApps()
  }
}
