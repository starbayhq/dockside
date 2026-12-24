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
    settings.pending = Object.assign({}, settings.pending, patch)
    settings.value = Object.assign({}, settings.saved, settings.pending)
    if (now) return settings.save()
    if (!soon.running) soon.start()
    return true
  }

  function save() {
    soon.stop()
    if (!Object.keys(settings.pending).length) return true
    var next = Object.assign({}, settings.saved, settings.pending)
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

  function take(next, exists) {
    gone.stop()
    settings.broken = false
    settings.exists = exists
    settings.saved = next
    settings.value = Object.assign({}, next, settings.pending)
    settings.loaded = true
  }

  function read(text) {
    if (text === settings.written) return
    settings.written = text
    // An editor may empty the file for a moment while it saves.
    if (!text.trim()) { if (settings.loaded) gone.restart(); else settings.take({}, true); return }
    try {
      var next = JSON.parse(text)
      if (!next || typeof next !== "object" || Array.isArray(next)) throw new Error("it must be a {…} object")
      settings.take(next, true)
    } catch (e) {
      // What it said before still counts.
      gone.stop()
      settings.broken = true
      settings.loaded = true
      console.warn("[dockside] ignoring " + settings.path + " until it is fixed: " + e.message)
    }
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
      if (error !== FileViewError.FileNotFound) { settings.broken = true; settings.loaded = true }
      else if (settings.loaded) gone.restart()
      else settings.take({}, false)
    }
    onSaveFailed: settings.saveFailed = true
  }
}
