import QtQuick
import Quickshell
import Quickshell.Io
import "../core/Folders.js" as Folders

// App icons, from the set the desktop uses or one for the dock alone
// (Settings > Icons). Files are looked up by scripts/find-icons.sh as names
// come up, a set for the dock alone is drawn by scripts/icon-set.sh.
Item {
  id: icons

  // "" follows the desktop, "original" is every app's own icon.
  property string set: ""
  property bool ready: false

  readonly property string drawnDir: Quickshell.env("HOME") + "/.local/state/omarchy/current/icons/"
  // { name: file }, "" for a name without an icon.
  property var files: ({})
  // The same for the dock's own set, which goes first.
  property var own: ({})
  // Icons are redrawn in place on a theme switch. A new address makes the
  // images load them again.
  property int revision: 0

  function source(name) {
    var file = icons.own[name] || icons.file(name)
    return file ? Folders.fileUrl(file) + "?v=" + icons.revision : ""
  }

  function file(name) {
    if (name.charAt(0) === "/") return name
    if (name.indexOf("file://") === 0) return decodeURIComponent(name.slice(7))
    var known = icons.files[name]
    if (known === undefined && name && finder.names.indexOf(name) < 0) icons.want(name)
    return known || ""
  }

  // Whether a set draws this name in the theme's colors.
  function draws(name) {
    if (icons.set) return icons.set !== "original" && !!icons.own[name]
    return icons.file(name).indexOf(icons.drawnDir) === 0
  }

  // The icon of an app that goes by these names, best first: the first one the
  // set draws, else the first one there is.
  function forNames(names) {
    if (icons.set !== "original") {
      var drawn = names.find(icons.draws)
      if (drawn) return icons.source(drawn)
    }
    var own = names.find(function(n) { return icons.source(n) })
    if (own) return icons.source(own)
    return names.every(function(n) { return icons.files[n] !== undefined }) ? icons.source("application-x-executable") : ""
  }

  // ---- looking them up --------------------------------------------------------

  property var wanted: ({})
  function want(name) {
    icons.wanted[name] = true
    Qt.callLater(icons.look)
  }
  function look() {
    var names = Object.keys(icons.wanted)
    if (!names.length || finder.running) return
    icons.wanted = ({})
    finder.names = names
    finder.command = ["bash", icons.script("find-icons.sh")].concat(names)
    finder.running = true
  }
  function script(name) {
    return decodeURIComponent(Qt.resolvedUrl("../scripts/" + name).toString().replace(/^file:\/\//, ""))
  }

  // Look every known name up again: a theme or a set changed, or an app came.
  function refresh() {
    Object.keys(icons.files).forEach(function(n) { icons.wanted[n] = true })
    Qt.callLater(icons.look)
  }

  Process {
    id: finder
    property var names: []
    stdout: StdioCollector { id: found }
    onExited: {
      var next = Object.assign({}, icons.files)
      finder.names.forEach(function(n) { next[n] = "" })
      found.text.split("\n").forEach(function(line) {
        var tab = line.indexOf("\t")
        if (tab > 0) next[line.slice(0, tab)] = line.slice(tab + 1)
      })
      if (JSON.stringify(next) !== JSON.stringify(icons.files)) icons.files = next
      icons.look()
    }
  }

  // ---- a set for the dock alone -----------------------------------------------

  // The names to pick from in the settings, "original" included.
  property var sets: []
  function listSets() { lister.running = true }
  Process {
    id: lister
    command: ["bash", icons.script("icon-set.sh"), "list"]
    stdout: StdioCollector { id: listed }
    onExited: icons.sets = listed.text.split("\n").filter(function(s) { return s.length > 0 })
  }

  onSetChanged: icons.draw()
  onReadyChanged: icons.draw()
  function draw() {
    if (icons.ready) drawer.submit(icons.set ? ["timeout", "-k", "1", "20", "bash", icons.script("icon-set.sh"), icons.set] : null)
    if (!icons.set) icons.own = ({})
  }
  Worker {
    id: drawer
    stdout: StdioCollector { id: drawn; waitForEnd: true }
    onDone: function(ok) {
      if (!ok || !icons.set) return
      var next = {}
      drawn.text.split("\n").forEach(function(line) {
        var tab = line.indexOf("\t")
        if (tab > 0) next[line.slice(0, tab)] = line.slice(tab + 1)
      })
      icons.revision++
      icons.own = next
    }
  }

  // ---- changes ------------------------------------------------------------------

  Connections {
    target: DesktopEntries
    function onApplicationsChanged() { icons.refresh() }
  }
  // Omarchy writes this once it has redrawn the icons for a theme.
  FileView {
    path: Quickshell.env("HOME") + "/.local/state/omarchy/current/icons.revision"
    watchChanges: true
    preload: false
    blockAllReads: true
    printErrors: false
    onFileChanged: { icons.revision++; icons.refresh(); icons.draw() }
  }
}
