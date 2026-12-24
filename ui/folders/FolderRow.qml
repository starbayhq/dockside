import QtQuick
import ".."

// The folders on the dock. Loaded once there is one.
DockRow {
  id: row

  required property var dockWindow
  vertical: dockWindow.vertical
  readonly property int count: folders.count
  function itemAt(index) { return folders.itemAt(index) }

  Repeater {
    id: folders
    model: row.dockWindow.dock.config.folders
    delegate: FolderIcon {
      dockWindow: row.dockWindow
      visible: index < row.dockWindow.fit.folders
    }
  }
}
