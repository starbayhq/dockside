import QtQuick
import Quickshell
import Quickshell.Io

// ~/.config/dockside/config.json, which people also edit by hand. It holds only
// what was changed, and keeps keys this version doesn't know.
Item {
  id: settings

  readonly property string path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/dockside/config.json"
  // What the file says, with the changes still on their way to it.
  property var value: ({})
  // Read once, or known not to be there.
  property bool loaded: false
  property bool exists: false
  // It has a mistake in it that saving would wipe out.
  property bool broken: false
  signal failed()

  property var saved: ({})
  property var pending: ({})
  property var written: null
  property bool saveFailed: false

  // A slider changes many times a second: those share one save. `now` returns
  // only once the change is on disk.
  function change(patch, now) {
    if (!settings.loaded || settings.broken) { settings.failed(); return false }
    settings.pending = settings.merge(settings.pending, patch)
    settings.value = settings.merge(settings.saved, settings.pending)
    if (now) return settings.save(true)
    if (!soon.running) soon.start()
    return true
  }
  function waiting() { return Object.keys(settings.pending).length > 0 }
  // Without a prototype, a key named __proto__ is a key like any other.
  function merge(a, b) { return Object.assign(Object.create(null), a, b) }

  function save(now) {
    soon.stop()
    if (!settings.waiting()) return true
    // The file may have changed a moment ago, before anything said so.
    file.reload()
    file.waitForJob()
    // Emptied or gone, maybe only until an editor has written it again.
    if (gone.running && now) settings.keep({})
    if (gone.running) soon.start()
    if (gone.running || settings.broken || !settings.waiting()) return false
    var next = settings.merge(settings.saved, settings.pending)
    var text = JSON.stringify(next, null, 2) + "\n"
    settings.pending = ({})
    settings.saveFailed = false
    settings.written = text
    // Atomic, through a link, and with the file's mode as it was (QSaveFile).
    file.setText(text)
    if (settings.saveFailed) {
      settings.written = null
      settings.value = settings.saved
      settings.failed()
      return false
    }
    settings.take(next, true)
    return true
  }

  // Of the changes that wait to be saved, only these go on.
  function keep(rest) {
    var lost = Object.keys(rest).length < Object.keys(settings.pending).length
    settings.pending = rest
    settings.value = settings.merge(settings.saved, rest)
    if (lost) settings.failed()
  }

  function take(next, exists) {
    gone.stop()
    settings.broken = false
    settings.exists = exists
    // Whoever changed the same setting in the file meant it.
    var rest = settings.merge(settings.pending), before = settings.saved
    Object.keys(rest).forEach(function(k) {
      if (JSON.stringify(next[k]) !== JSON.stringify(before[k])) delete rest[k]
    })
    settings.saved = next
    settings.keep(rest)
    settings.loaded = true
  }
  // What it said before still counts, and nothing is saved over what it says now.
  function refuse() {
    gone.stop()
    settings.broken = true
    settings.keep({})
    settings.loaded = true
  }

  function read(text) {
    if (text === settings.written) return
    settings.written = text
    if (!text.trim()) { settings.missing(true); return }
    try {
      var next = JSON.parse(text)
      if (!next || typeof next !== "object" || Array.isArray(next)) throw new Error("it must be a {…} object")
    } catch (e) {
      settings.refuse()
      console.warn("[dockside] ignoring " + settings.path + " until it is fixed: " + e.message)
      return
    }
    settings.take(next, true)
  }
  // An editor may empty or replace the file for a moment while it saves.
  function missing(exists) {
    if (settings.loaded && settings.exists) gone.restart()
    else settings.take({}, exists)
  }

  Component.onDestruction: settings.save()
  Timer { id: soon; interval: 200; onTriggered: settings.save() }
  Timer { id: gone; interval: 1000; onTriggered: settings.take({}, false) }

  FileView {
    id: file
    path: settings.path
    watchChanges: true
    atomicWrites: true
    blockWrites: true
    // The dock can't show before it knows its settings, so don't wait a frame.
    blockLoading: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: settings.read(text())
    onLoadFailed: function(error) {
      settings.written = null
      if (error === FileViewError.FileNotFound) settings.missing(false)
      else settings.refuse()
    }
    onSaveFailed: settings.saveFailed = true
  }
}
