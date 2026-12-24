import QtQuick
import Quickshell
import Quickshell.Io

// ~/.config/dockside/config.json, which people also edit by hand. It holds only
// what was changed, and keeps keys this version doesn't know.
Item {
  id: settings

  readonly property string configDir: Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config"
  readonly property string path: configDir + "/dockside/config.json"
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

  // A slider changes many times a second: those share one save. `now` says
  // whether all of the change is on disk; what isn't has been given up.
  function change(patch, now) {
    if (!settings.loaded || settings.broken) { settings.failed(); return false }
    settings.pending = settings.merge(settings.pending, patch)
    settings.value = settings.merge(settings.saved, settings.pending)
    if (!now) {
      if (!soon.running) soon.start()
      return true
    }
    settings.save()
    // What was saved before says nothing once the file is gone or broken.
    var unknown = gone.running || settings.broken
    var lost = Object.keys(patch).filter(function(k) { return unknown || !settings.same(settings.saved[k], patch[k]) })
    if (!lost.length) return true
    var rest = settings.merge(settings.pending)
    lost.forEach(function(k) { delete rest[k] })
    settings.keep(rest)
    return false
  }
  function waiting() { return Object.keys(settings.pending).length > 0 }
  // Without a prototype, a key named __proto__ is a key like any other.
  function merge(a, b) { return Object.assign(Object.create(null), a, b) }
  function same(a, b) { return JSON.stringify(a) === JSON.stringify(b) }

  function save() {
    if (!settings.waiting()) return
    // The file may have changed a moment ago, before anything said so. Only a
    // save by someone else in the millisecond from here on is lost.
    file.reload()
    file.waitForJob()
    // While the file is gone or empty, what waits goes on waiting (take).
    if (gone.running || settings.broken || !settings.waiting()) return
    soon.stop()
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
      return
    }
    // This may have made the folder, which has no watch on it until a reload.
    if (!settings.exists) again.restart()
    settings.take(next, true)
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
      if (!settings.same(next[k], before[k])) delete rest[k]
    })
    settings.saved = next
    settings.keep(rest)
    settings.loaded = true
    if (settings.waiting() && !soon.running) soon.start()
  }
  // What it said before still counts, and nothing is saved over what it says now.
  function refuse(why) {
    console.warn("[dockside] ignoring " + settings.path + " until it is fixed: " + why)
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
      settings.refuse(e.message)
      return
    }
    settings.take(next, true)
  }
  // An editor may empty or replace the file for a moment while it saves. If it
  // stays gone, the defaults count. If it stays empty, a save went wrong.
  function missing(empty) {
    gone.empty = empty
    if (!settings.loaded || !settings.exists) settings.take({}, empty)
    else if (!gone.running) gone.start()
  }

  Component.onDestruction: settings.save()
  Timer { id: soon; interval: 200; onTriggered: settings.save() }
  Timer {
    id: gone
    property bool empty: false
    interval: 1000
    onTriggered: empty ? settings.refuse("it is empty") : settings.take({}, false)
  }

  Timer { id: again; interval: 150; onTriggered: file.reload() }
  FileView {
    id: file
    path: settings.path
    watchChanges: true
    atomicWrites: true
    blockWrites: true
    // The dock can't show before it knows its settings, so don't wait a frame.
    blockLoading: true
    printErrors: false
    // A change that comes while an earlier one is still being read can go
    // unnoticed, so look once more.
    onFileChanged: { reload(); again.restart() }
    onLoaded: settings.read(text())
    onLoadFailed: function(error) {
      settings.written = null
      if (error === FileViewError.FileNotFound) settings.missing(false)
      else settings.refuse("it can't be read")
    }
    onSaveFailed: settings.saveFailed = true
  }
  // Without the file its folder may be missing too, and a folder that isn't
  // there can't be watched. So notice when it is made, from the one above.
  DirectoryWatch {
    path: gone.running || settings.loaded && !settings.exists && !settings.broken ? settings.configDir : ""
    onChanged: { file.reload(); again.restart() }
  }
}
