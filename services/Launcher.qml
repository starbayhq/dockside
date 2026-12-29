import QtQuick
import Quickshell

// The apps button: Hatchway where it is installed, else Omarchy's own app
// grid, loaded from Omarchy's files the first time it is asked for. If that
// fails (Omarchy moved it), the Omarchy menu opens instead.
Item {
  id: launcher

  required property var dock
  property string omarchyPath: ""
  readonly property string shellDir: "file://" + (omarchyPath || "/usr/share/omarchy") + "/shell/"

  function openMenu() {
    if (locked) return
    dock.releaseKeyboard()
    Quickshell.execDetached(["omarchy-menu", "toggle", "root"])
  }
  function toggle() {
    if (locked) return
    // The grid already has the keyboard. Asking Hatchway again here can
    // open a second launcher, or reopen the grid after Escape.
    if (gridOpen || pending) { dismiss(); return }
    dock.releaseKeyboard()
    hatchway.submit(["timeout", "-k", "1", "4", "omarchy-shell", "hatchway", "toggle"])
  }
  readonly property bool locked: dock.sessionLocked
  readonly property bool gridOpen: !!grid.item?.opened
  readonly property bool pending: hatchway.current || !!hatchway.queued
  onLockedChanged: if (locked) dismiss()
  function dismiss() {
    if (pending) hatchway.submit(null)
    if (gridOpen) grid.item.close()
  }

  // Fails when there is no Hatchway to answer.
  Worker {
    id: hatchway
    onDone: function(ok) { if (!ok && !launcher.locked) launcher.toggleGrid() }
  }

  property bool failed: false
  function toggleGrid() {
    if (launcher.failed) launcher.openMenu()
    else if (grid.item) grid.item.toggle()
    else library.active = true
  }
  function giveUp(name) {
    console.warn("[dockside] Omarchy's " + name + " did not load, so the apps button opens the menu")
    launcher.failed = true
    launcher.openMenu()
  }

  // The callbacks Omarchy's AppGrid uses for its context menu and drag.
  function launchEntry(entry) {
    dock.trackLaunch(entry.id)
    library.item.launch(entry.id, library.item.entryName(entry))
  }
  function isPinned(key) { return dock.pinned(key) }
  function setPinned(key, keep) {
    if (key && keep !== dock.pinned(key)) dock.togglePin(key)
  }
  function moveExternalDrag(screen, x, y) {
    dock.dockWindows.forEach(function(w) {
      if (w) w.gridPoint = w.screen === screen ? Qt.point(x, y) : null
    })
  }
  function endExternalDrag() {
    dock.dockWindows.forEach(function(w) { if (w) w.gridPoint = null })
  }
  function dropExternalDrag(screen, x, y, key) {
    var w = dock.dockWindows.find(function(w) { return w && w.screen === screen })
    var slot = w ? w.gridSlotAt(Qt.point(x, y)) : -1
    if (slot >= 0 && key && dock.entry(key)) dock.pinBefore(key, w.pins[slot], w.pins[slot - 1])
    endExternalDrag()
  }

  // The apps the grid lists, and how it starts and removes them.
  Loader {
    id: library
    active: false
    source: launcher.shellDir + "services/AppLibrary.qml"
    onStatusChanged: if (status === Loader.Error) launcher.giveUp("AppLibrary.qml")
    onLoaded: grid.active = true
  }
  Loader {
    id: grid
    active: false
    source: launcher.shellDir + "plugins/dock/AppGrid.qml"
    onStatusChanged: if (status === Loader.Error) launcher.giveUp("AppGrid.qml")
    onLoaded: {
      item.appLibrary = library.item
      if ("dock" in item) item.dock = launcher
      if (!launcher.locked) item.open()
    }
  }
}
