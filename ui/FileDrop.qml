import QtQuick
import Quickshell
import "../core/Folders.js" as Folders
import "../services"

// Files dragged onto the dock: over a folder they are copied into it, and a
// single folder dropped anywhere else goes on the dock itself.
DropArea {
  id: drop

  required property var dockWindow
  // The folder icon under the files.
  property Item target: null
  // A settings reload can destroy that icon before the drop arrives.
  property string targetPath: ""
  property var paths: []
  readonly property bool active: containsDrag && paths.length > 0
  readonly property string newFolder: active && !targetPath
    ? Folders.newFolder(paths, dockWindow.dock.config.folders, Quickshell.env("HOME")) : ""
  readonly property bool adds: !!newFolder && directory.confirmed === newFolder

  // A hover check only supplies the hint. Check again at release and
  // finish each drop in order even if the next drag has already begun.
  onNewFolderChanged: if (!directory.pending.length) directory.check()
  Worker {
    id: directory
    property string confirmed: ""
    property var pending: []
    function check() {
      confirmed = ""
      const next = pending[0], path = next?.path || drop.newFolder
      if (!path) { submit(null); return }
      const command = next?.version
        ? ["bash", "-c", '[[ -d $1 && $(stat -c %d-%i -- "$1") == "$2" ]]', "dockside", path, next.version]
        : ["test", "-d", path]
      submit(["timeout", "-k", "0.3", "3"].concat(command))
    }
    function add(path, version) {
      if (!path) return false
      if (pending.some(p => p.path === path && p.version === version)) return true
      pending.push({ path: path, version: version })
      if (pending.length === 1) check()
      return true
    }
    onDone: function(ok) {
      if (!pending.length) {
        if (ok) confirmed = drop.newFolder
        return
      }
      const request = pending.shift()
      if (ok) drop.dockWindow.dock.addFolder(request.path)
      check()
    }
  }

  function clear() { paths = []; target = null; targetPath = "" }
  function folderAt(event) {
    return dockWindow.folderAt(mapToItem(dockWindow.contentItem, event.x, event.y))
  }
  function track(event) {
    const here = folderAt(event)
    if (!target && targetPath && here?.path !== targetPath) {
      clear()
      event.accepted = false
      return
    }
    target = here
    targetPath = here?.path || ""
    event.accept(Qt.CopyAction)
  }
  onEntered: function(drag) {
    clear()
    paths = dockWindow.obscured || !(drag.supportedActions & Qt.CopyAction) ? [] : Folders.droppedPaths(drag.urls)
    if (paths.length) track(drag)
    else drag.accepted = false
  }
  onPositionChanged: function(drag) { if (paths.length) track(drag); else drag.accepted = false }
  onExited: clear()
  onDropped: function(event) {
    const dock = dockWindow.dock, here = folderAt(event)
    if (!active || dockWindow.obscured || (here?.path || "") !== targetPath) event.accepted = false
    else {
      event.accept(Qt.CopyAction)
      const version = event.source?.docksideVersion
      if (here) dock.files.copyInto(here.folder, paths, version)
      else if (!directory.add(newFolder, version)) event.accepted = false
    }
    clear()
  }
}
