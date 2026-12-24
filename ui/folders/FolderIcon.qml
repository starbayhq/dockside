import QtQuick
import ".."
import "../../core/Folders.js" as Folders
import "../../services"

// A folder on the dock: its icon, or its newest files piled up ("stack"). A
// click shows what is in it, a right click its menu, and dragged off the dock
// it leaves.
Item {
  id: icon

  required property var dockWindow
  required property var modelData
  required property int index
  readonly property var folder: modelData
  readonly property var dock: dockWindow.dock
  readonly property string path: dock.files.expandPath(folder.path)

  readonly property alias listing: files.result
  readonly property alias entries: files.entries
  readonly property bool stack: folder.display === "stack" && entries.length > 0

  width: dockWindow.cellWidth
  height: dockWindow.cellHeight

  readonly property bool open: dockWindow.openFolderItem === icon
  // Files are over it, to be copied into it.
  readonly property bool dropOver: dockWindow.fileDrop.target === icon
  readonly property bool hovered: mouse.containsMouse && !dockWindow.dragging
  onHoveredChanged: dockWindow.hoverIcon(hovered && !open ? icon : null, folder.name)

  // The folder below this one that the popup shows. It has a listing of its own.
  property string nestedPath: ""
  onOpenChanged: if (!open) nestedPath = ""

  FolderListing {
    id: files
    files: icon.dock.files
    path: icon.path
    sort: icon.folder.sort
    limit: icon.open && !icon.nestedPath ? Folders.SHOWN_MAX : icon.folder.display === "stack" ? 3 : 0
  }
  function openNow() { files.openNow() }

  DockArt {
    dockWindow: icon.dockWindow
    hovered: icon.hovered
    target: icon.dropOver
    opacity: icon.dockWindow.iconDragging && icon.dockWindow.dragFolder === icon.index ? 0.25 : 1

    SmoothIcon {
      pixels: icon.dockWindow.pixels
      anchors.fill: parent
      visible: !icon.stack
      source: icon.stack ? "" : icon.dock.files.folderIcon(icon.folder.icon)
    }

    // The newest on top, each turned a little. Even at its largest tilt the fan
    // stays within the icon, and with one size for all the corners of those
    // behind show around a square one in front.
    Repeater {
      model: icon.stack ? Math.min(3, icon.entries.length) : 0
      delegate: FileThumb {
        required property int index
        files: icon.dock.files
        entry: icon.entries[index]
        onDock: true
        anchors.centerIn: parent
        anchors.alignWhenCentered: false
        width: parent.width * (icon.entries.length > 1 ? 0.88 : 1)
        height: width
        sourceSize: Qt.size(Math.ceil(width * 2), Math.ceil(height * 2))
        z: 3 - index
        rotation: [0, -8, 7][index]
      }
    }
  }

  IconMouse {
    id: mouse
    dockWindow: icon.dockWindow
    onPicked: icon.dockWindow.toggleFolder(icon)
    onMenu: icon.dockWindow.menus.openFolder(icon)
    onDragged: function(at) { icon.dockWindow.startDrag(at, "", -1, icon.index, -1) }
  }
}
