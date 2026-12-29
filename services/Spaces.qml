import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "../core/Workspaces.js" as Workspaces

// What Omarchy keeps about workspaces: which ten belong to each display, each
// one's layout, and moving a whole workspace to another number.
Item {
  id: spaces

  readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy"

  // { display: which block of ten it has }.
  property var blocks: ({})
  FileView {
    path: spaces.stateDir + "/monitors/workspaces"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: spaces.blocks = Workspaces.parseMonitorBlocks(text())
    onLoadFailed: spaces.blocks = ({})
  }

  // ---- layouts ------------------------------------------------------------------

  // The workspaces whose layout is shown; empty reads nothing.
  property var layoutIds: []
  // { id: mode } as saved with Super + L, with the default as "default".
  property var saved: ({})

  // Read as Omarchy's bar reads it: what was saved, else what Hyprland says.
  function layoutOf(id) {
    var saved = spaces.saved[id] || spaces.saved["default"]
    if (saved) return saved
    var ws = Hyprland.workspaces.values.find(function(w) { return w.id === Number(id) })
    return (ws && ws.lastIpcObject && ws.lastIpcObject.tiledLayout) || "dwindle"
  }

  Instantiator {
    model: spaces.layoutIds.length ? spaces.layoutIds.concat(["default"]) : []
    delegate: FileView {
      required property var modelData
      path: spaces.stateDir + "/workspace-layouts/" + modelData + ".lua"
      watchChanges: true
      printErrors: false
      onFileChanged: reload()
      onLoaded: spaces.save(modelData, Workspaces.savedLayout(text()))
      onLoadFailed: spaces.save(modelData, "")
    }
  }
  function save(id, mode) {
    if ((spaces.saved[id] || "") === mode) return
    var next = Object.assign({}, spaces.saved)
    if (mode) next[id] = mode
    else delete next[id]
    spaces.saved = next
    Hyprland.refreshWorkspaces()
  }
  Connections {
    target: spaces.layoutIds.length ? Hyprland : null
    // Workspaces with no layout of their own follow Hyprland's.
    function onRawEvent(event) { if (event.name === "configreloaded") Hyprland.refreshWorkspaces() }
  }

  // ---- moving one -----------------------------------------------------------------

  // The workspaces on the move, from the one dragged to the one whose number it
  // takes. Empty at rest.
  property var path: []
  readonly property bool reordering: path.length > 0
  property int settleTime: 180
  signal started()
  // With the same path, or an empty one if nothing moved.
  signal finished(var path)

  function reorder(path, monitor) {
    if (spaces.reordering || path.length < 2 || !monitor) return false
    spaces.path = path
    spaces.started()
    // Hyprland runs the whole move at once (scripts/reorder.lua), then says so.
    var file = decodeURIComponent(Qt.resolvedUrl("../scripts/reorder.lua").toString().replace(/^file:\/\//, ""))
    answer.token = Date.now().toString(36)
    answer.restart()
    Hyprland.dispatch(`assert(loadfile(${JSON.stringify(file)}))({ ${path.map(Number).join(", ")} }, "${answer.token}", ${JSON.stringify(monitor)})`)
    return true
  }
  function landed(ok) {
    answer.stop()
    answer.token = ""
    if (ok) {
      spaces.saved = Workspaces.rotateSlots(spaces.saved, spaces.path)
      Quickshell.execDetached(["omarchy-shell", "-q", "omarchy.workspaces", "refresh"])
    }
    Hyprland.refreshMonitors()
    Hyprland.refreshWorkspaces()
    Hyprland.refreshToplevels()
    settle.ok = ok
    settle.restart()
  }
  // Without an answer the move is taken for failed.
  Timer { id: answer; property string token: ""; interval: 3000; onTriggered: spaces.landed(false) }
  // Let the slide finish and Hyprland's three replies arrive before the
  // sections show the new numbers.
  Timer {
    id: settle
    property bool ok: false
    interval: Math.max(50, spaces.settleTime)
    onTriggered: {
      var path = spaces.path
      spaces.path = []
      spaces.finished(ok ? path : [])
    }
  }
  Connections {
    target: spaces.reordering ? Hyprland : null
    function onRawEvent(event) {
      if (event.name !== "custom" || !answer.token) return
      if (event.data === "dockside " + answer.token + " ok") spaces.landed(true)
      else if (event.data === "dockside " + answer.token + " failed") spaces.landed(false)
    }
  }
}
