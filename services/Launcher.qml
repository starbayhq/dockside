import QtQuick
import Quickshell
import Quickshell.Io

// The apps button: Hatchway where it is installed, else Omarchy's own app
// grid, loaded from Omarchy's files the first time it is asked for. If that
// fails (Omarchy moved it), the Omarchy menu opens instead.
Item {
  id: launcher

  property string omarchyPath: ""
  readonly property string shellDir: "file://" + (omarchyPath || "/usr/share/omarchy") + "/shell/"

  function openMenu() { Quickshell.execDetached(["omarchy-menu", "toggle", "root"]) }
  function toggle() { if (!hatchway.running) hatchway.running = true }

  // Fails when there is no Hatchway to answer.
  Process {
    id: hatchway
    command: ["omarchy-shell", "hatchway", "toggle"]
    onExited: function(code) { if (code !== 0) launcher.toggleGrid() }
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
    onLoaded: { item.appLibrary = library.item; item.open() }
  }
}
