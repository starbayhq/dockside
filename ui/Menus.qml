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
  required property Item overflowButton
  readonly property var dock: dockWindow.dock

  // { text, run } rows, with
  //   icon            what it does (core/Icons.js)
  //   checked         the current choice
  //   header          no row but a title, or a line when empty
  //   submenu, back   other rows, shown in this menu's place
  //   state, count…   for agents (ui/ContextMenu.qml)
  property var entries: []
  property Item anchor: null
  property bool overflowOpen: false
  readonly property bool open: overflowOpen || (!!anchor && entries.length > 0)

  // What it is about: an app on its workspace, one kept in the dock, a minimized
  // window, or nothing that can go away.
  property var owner: null

  function show(anchor, entries, owner) {
    dockWindow.hovered = null
    dockWindow.closePreview()
    menus.entries = entries
    menus.owner = owner || null
    menus.overflowOpen = false
    menus.anchor = anchor
  }
  function close() {
    menus.overflowOpen = false
    menus.anchor = null
    menus.owner = null
    if (menus.entries.length) menus.entries = []
  }

  // ---- still about something? -------------------------------------------------

  // Only a menu with an owner needs to follow focus or workspace changes.
  Connections {
    target: menus.owner ? menus.dockWindow : null
    function onSectionsChanged() { menus.check() }
    function onPinsChanged() { menus.check() }
  }
  Connections {
    target: menus.owner ? menus.dock : null
    function onMinimizedWindowsChanged() { menus.check() }
    function onWindowsChanged() { menus.checkWindows() }
    function onFocusedWindowChanged() { menus.checkWindows() }
  }

  function check() {
    var o = menus.owner
    if (!o) return
    if (o.window) {
      var live = Windows.liveMinimized(o.window, menus.dock.minimizedWindows)
      if (!live) menus.close()
      else if (live.originWs !== o.window.originWs) menus.openMinimized(menus.anchor, live)
      return
    }
    if (o.pin) { if (!menus.dockWindow.pins.includes(o.pin)) menus.close(); return }
    var section = menus.dockWindow.sections.find(function(s) { return s.id === o.ws })
    if (!section || !section.items.some(function(i) { return i.key === o.key })) menus.close()
  }
  // The rows keep their order and titles; only the focus moves.
  function checkWindows() {
    var o = menus.owner, group = menus.entries[0]
    if (!o || !group || !group.choices) return
    var live = Windows.liveWindows(group.choices, menus.dock.windows, o.key, o.ws)
    if (live.length !== group.choices.length) { menus.close(); return }
    var focused = menus.dock.focusedWindow
    var next = menus.entries.map(function(e, i) {
      var row = i > 0 && i <= group.choices.length ? group.choices[i - 1] : null
      var checked = !!row && !!focused && row.toplevel === focused.toplevel
      return row && e.checked !== checked ? Object.assign({}, e, { checked: checked }) : e
    })
    if (next.some(function(e, i) { return e !== menus.entries[i] })) menus.entries = next
  }

  // ---- an app -------------------------------------------------------------------

  function openApp(anchor, item, ws) {
    var d = menus.dock
    function live(rows) { return Windows.liveWindows(rows, d.windows, item.key, ws) }
    var choices = Windows.windowChoices(item.windows)
    choices.forEach(function(row, i) { if (!row.title) row.title = d.t("menu.window", i + 1) })
    var out = [{ header: d.t("menu.windows"), choices: choices }].concat(choices.map(function(row) {
      return { text: row.title, checked: row.focused, run: function() { d.focusWindow(live([row])[0]) } }
    }), menus.agentEntries(item, ws, choices.length === 1), [{ header: "" }])

    if (d.entry(item.key)) out.push({
      text: d.t("menu.newWindow", Workspaces.spaceSlot(ws)), icon: "openNew",
      run: function() { if (d.goTo(ws)) d.launch(item.key) }
    }, menus.keepRow(item.key))
    function minimize(rows) { live(rows).forEach(function(w) { d.minimizeWindow(w) }) }
    out.push(choices.length === 1 ? { text: d.t("menu.minimize"), icon: "minimize", run: function() { minimize(choices) } } : {
      text: d.t("menu.minimize"), icon: "minimize",
      submenu: choices.map(function(row) {
        return { text: row.title, checked: row.focused, run: function() { minimize([row]) } }
      }).concat([{ header: "" }, { text: d.t("menu.minimizeAll", choices.length), icon: "minimize", run: function() { minimize(choices) } }])
    }, {
      text: choices.length === 1 ? d.t("menu.close") : d.t("menu.closeAll", choices.length),
      icon: choices.length === 1 ? "close" : "closeAll",
      run: function() { d.closeWindows(item, ws) }
    })
    menus.show(anchor, out, { key: item.key, ws: ws })
  }

  function keepRow(key) {
    var d = menus.dock
    return { text: d.t("menu.keep"), icon: "pin", checked: d.pinned(key), run: function() { d.togglePin(key) } }
  }

  // At the front of the dock, it stands for all its windows, which are on other
  // displays.
  function openPin(anchor, key) {
    var d = menus.dock
    function live() { return d.windows.filter(function(w) { return w.key === key }) }
    var windows = live(), here = dockWindow.monitorWs
    var choices = Windows.windowChoices(windows)
    var out = !choices.length ? [] : [{ header: d.t("menu.windows") }].concat(choices.map(function(row, i) {
      return { text: row.title || d.t("menu.window", i + 1), checked: row.focused, run: function() {
        var window = live().find(function(w) { return w.toplevel === row.toplevel })
        if (window) d.focusWindow(window)
      } }
    }), [{ header: "" }])
    out.push({ text: windows.length ? d.t("menu.newWindow", Workspaces.spaceSlot(here)) : d.t("menu.open"), icon: "openNew",
      run: function() { d.launch(key) } }, menus.keepRow(key))
    dockWindow.closeFolder()
    menus.show(anchor, out, { pin: key })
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

  function openMinimized(anchor, win) {
    var d = menus.dock, here = dockWindow.monitorWs, from = win.originWs
    var out = win.title ? [{ header: win.title }] : []
    out.push({ text: d.t("menu.restoreHere"), icon: "window", defaultAction: true, run: function() { d.restoreMinimized(win, here) } })
    if (Workspaces.canVisit(from) && from !== here)
      out.push({ text: d.t("menu.restoreToSpace", Workspaces.spaceSlot(from)), icon: "bring", run: function() { d.restoreMinimized(win, from) } })
    out.push({ header: "" }, { text: d.t("menu.close"), icon: "close", run: function() { d.closeMinimized(win) } })
    dockWindow.closeFolder()
    menus.show(anchor, out, { window: win })
  }

  // ---- a folder -----------------------------------------------------------------

  function openFolder(icon) {
    var d = menus.dock, folder = icon.folder, index = icon.index
    function current() { return d.config.folders[index] && d.config.folders[index].path === folder.path }
    function pick(name, values) {
      return values.map(function(value) {
        var patch = {}
        patch[name] = value
        return { text: d.t("folder." + name + "." + value), checked: folder[name] === value,
          run: function() { if (current()) d.editFolder(index, patch) } }
      })
    }
    dockWindow.closeFolder()
    menus.show(icon, [].concat(
      { header: d.t("folder.sortBy") }, pick("sort", Folders.FOLDER_SORTS),
      { header: d.t("folder.displayAs") }, pick("display", Folders.FOLDER_DISPLAYS),
      { header: d.t("folder.viewAs") }, pick("view", Folders.FOLDER_VIEWS),
      { header: "" },
      { text: d.t("folder.openInFiles"), icon: "reveal", run: function() { d.files.open(folder.path) } },
      { text: d.t("folder.remove"), icon: "remove", run: function() { if (current()) d.editFolder(index, null) } }))
  }

  // ---- the dock itself ----------------------------------------------------------

  function openSettings(anchor) {
    var d = menus.dock, smart = d.config.autohide === "smart"
    menus.show(anchor, [
      { text: d.t("settings.position"), icon: "move", submenu: d.positions.map(function(edge) {
        return { text: d.t("settings.option." + edge), checked: edge === dockWindow.position,
          run: function() { d.setOption("position", edge) } }
      }) },
      { text: d.t("menu.autohideSmart"), icon: "hide", checked: smart, run: function() { d.setOption("autohide", smart ? "off" : "smart") } },
      { text: d.t("menu.settings"), icon: "settings", run: function() { d.settingsOpen = true } }
    ])
  }

  function submenu(entries, index) {
    var entry = entries[index]
    return [{ text: entry.text, icon: "back", back: entries, backIndex: index }, { header: "" }].concat(entry.submenu)
  }

  // ---- what doesn't fit -----------------------------------------------------------

  function toggleOverflow() {
    var opening = !menus.overflowOpen
    menus.close()
    dockWindow.closeFolder()
    dockWindow.closePreview()
    dockWindow.hovered = null
    menus.overflowOpen = opening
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
    return entry.kind === "folder" ? menus.dock.files.folderIcon(item.icon) : item.key ? menus.dock.iconFor(item.key) : ""
  }
  function overflowLabel(entry, item) {
    var d = menus.dock
    if (entry.kind === "button") return d.t("overflow.apps")
    if (entry.kind === "workspace") return d.t("overflow.workspace", Workspaces.spaceSlot(entry.key))
    if (!item) return ""
    if (entry.kind === "pin") return d.nameFor(item.key)
    if (entry.kind === "app") return d.t("overflow.app", Workspaces.spaceSlot(entry.key), d.nameFor(item.key))
    if (entry.kind === "minimized") return Windows.minimizedTooltip(item.key ? d.nameFor(item.key) : "", item.title)
    return item.name || item.path
  }
  // context: a right click.
  function overflowRun(entry, context, value) {
    if (!menus.overflowOpen) return
    var d = menus.dock
    // A focus change makes new objects between press and release, so go by the
    // key but act on what is there now.
    var item = menus.overflowValue(entry), key = menus.overflowKey(entry, value)
    if (!key || key !== menus.overflowKey(entry, item)) { menus.close(); return }
    // Its own menu takes over the keyboard, so this one closes only for a click.
    if (!context) menus.close()
    if (entry.kind === "app") {
      if (context) menus.openApp(menus.overflowButton, item, Number(entry.key))
      else d.activate(item)
    } else if (entry.kind === "pin") {
      if (context) menus.openPin(menus.overflowButton, item.key)
      else d.openPin(item.key, dockWindow.monitorWs)
    } else if (entry.kind === "minimized") {
      if (context) menus.openMinimized(menus.overflowButton, item)
      else d.restoreMinimized(item, dockWindow.monitorWs)
    } else if (entry.kind === "folder") {
      var icon = dockWindow.folderIcon(entry.index)
      if (!icon) menus.close()
      else if (context) menus.openFolder(icon)
      else dockWindow.toggleFolder(icon)
    } else if (context) menus.openSettings(menus.overflowButton)
    else if (entry.kind === "workspace") d.goTo(Number(entry.key))
    else d.openApps()
  }
}
