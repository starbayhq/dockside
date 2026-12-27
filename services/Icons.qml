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
  property var files: Object.create(null)
  // Only lookups still waiting for an answer read this counter.
  property int answers: 0
  readonly property var cache: ({ added: 0, previous: null })
  // The same for the dock's own set, which goes first.
  property var own: Object.create(null)
  // Icons are redrawn in place on a theme switch. A new address makes the
  // images load them again.
  property int revision: 0

  function source(name) {
    var file = icons.own[name] || icons.file(name)
    return file ? Folders.fileUrl(file) + "?v=" + icons.revision : ""
  }

  function file(name) {
    if (name.charAt(0) === "/") return name
    if (name.indexOf("file://") === 0) return Folders.droppedPaths([name])[0] || ""
    var files = icons.files
    if (files[name] !== undefined) return files[name]
    var previous = icons.cache.previous
    if (previous && previous[name] !== undefined) return files[name] = previous[name]
    var changed = icons.answers
    if (name && !finder.reading.has(name)) icons.want(name)
    return ""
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
      const drawn = names.find(icons.draws)
      if (drawn) return icons.source(drawn)
    }
    var own = names.find(function(n) { return icons.source(n) })
    if (own) return icons.source(own)
    return names.every(function(n) { return n.startsWith("file://") || icons.files[n] !== undefined })
      ? icons.source("application-x-executable") : ""
  }

  // ---- looking them up --------------------------------------------------------

  readonly property var wanted: new Set()
  function want(name) {
    if (icons.wanted.has(name)) return
    icons.wanted.add(name)
    Qt.callLater(icons.look)
  }
  function look() {
    if (!icons.wanted.size || finder.running) return
    var names = Array.from(icons.wanted)
    icons.wanted.clear()
    names.forEach(function(n) { finder.reading.add(n) })
    finder.command = ["bash", icons.script("find-icons.sh")].concat(names)
    finder.running = true
  }
  function script(name) {
    return decodeURIComponent(Qt.resolvedUrl("../scripts/" + name).toString().replace(/^file:\/\//, ""))
  }

  // Look every known name up again: a theme or a set changed, or an app came.
  function refresh() {
    // A lookup already in progress can still return the previous theme.
    Object.keys(icons.files).forEach(function(n) { icons.wanted.add(n) })
    finder.reading.forEach(function(n) { icons.wanted.add(n) })
    Qt.callLater(icons.look)
  }

  // Both readers emit one name and path per line. Build the new table off
  // screen and hand it over on exit, without keeping the whole stdout too.
  component IconPaths: SplitParser {
    property var paths: Object.create(null)
    property bool accepting: true
    onRead: function(line) {
      if (!accepting) return
      const tab = line.indexOf("\t")
      if (tab > 0) paths[line.slice(0, tab)] = line.slice(tab + 1)
    }
    function take() {
      const result = paths
      paths = Object.create(null)
      return result
    }
  }

  Process {
    id: finder
    readonly property var reading: new Set()
    stdout: IconPaths { id: found }
    onExited: {
      finder.command = []
      var next = found.take()
      finder.reading.forEach(function(n) { if (next[n] === undefined) next[n] = "" })
      finder.reading.clear()
      var changed = false, added = 0
      for (const name in next) {
        const before = icons.files[name]
        if (before === undefined) added++
        else if (before !== next[name]) changed = true
      }
      icons.cache.added += added
      if (added && icons.cache.added >= 256) {
        // A succession of one-off app IDs can otherwise grow the list forever.
        // Keep this batch. Live bindings copy their other names (even misses)
        // from the old table as the new one is published.
        icons.cache.added = 0
        icons.cache.previous = icons.files
        icons.files = next
        icons.cache.previous = null
      } else if (changed) {
        icons.files = Object.assign(Object.create(null), icons.files, next)
      } else if (added) {
        // A new app leaves every already resolved icon alone.
        Object.assign(icons.files, next)
        icons.answers++
      }
      Qt.callLater(icons.look)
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
    if (!icons.set) icons.own = Object.create(null)
  }
  Worker {
    id: drawer
    stdout: IconPaths { id: drawn; accepting: drawer.current }
    onRevisionChanged: drawn.take()
    onDone: function(ok) {
      const next = drawn.take()
      if (!ok || !icons.set) return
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
