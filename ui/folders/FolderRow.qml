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
    // Normalizing any setting makes a new array. Keep the stack readers and
    // directory watches alive until the folder settings themselves change.
    readonly property string settings: JSON.stringify(row.dockWindow.dock.config.folders)
    model: JSON.parse(settings)
    delegate: FolderIcon { dockWindow: row.dockWindow }
  }
}
