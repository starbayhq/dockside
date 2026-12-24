import QtQuick
import Quickshell
import qs.Commons
import "../core/Folders.js" as Folders
import "../services"

// Files dragged onto the dock: over a folder they are copied into it, and a
// single folder dropped anywhere else goes on the dock itself.
DropArea {
  id: drop

  required property var dockWindow
  // The folder icon under the files.
  property Item target: null
  property var paths: []
  readonly property bool active: containsDrag && paths.length > 0
  readonly property string newFolder: active
    ? Folders.newFolder(paths, dockWindow.dock.config.folders, Quickshell.env("HOME")) : ""
  readonly property bool adds: active && !target && newFolder !== "" && directory.confirmed

  onNewFolderChanged: {
    directory.confirmed = false
    directory.submit(newFolder ? ["timeout", "3", "test", "-d", newFolder] : null)
  }
  Worker {
    id: directory
    property bool confirmed: false
    onDone: function(ok) { confirmed = ok }
  }

  function clear() { target = null; paths = [] }
  function track(event) {
    target = dockWindow.folderAt(mapToItem(dockWindow.contentItem, event.x, event.y))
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
    var dock = dockWindow.dock
    track(event)
    if (target) dock.files.copyInto(target.folder, paths)
    else if (!adds || !dock.addFolder(newFolder)) event.accepted = false
    clear()
  }
}
