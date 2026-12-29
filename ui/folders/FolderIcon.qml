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
  readonly property string label: dock.folderLabels[index] || folder.name || folder.path
  readonly property string path: dock.files.expandPath(folder.path)
  readonly property bool fits: index < dockWindow.visibleFolders
  visible: fits

  readonly property var listing: reader.item ? reader.item.result : null
  readonly property var entries: listing ? listing.items : []
  readonly property bool stacked: fits && folder.display === "stack"
  readonly property bool stack: stacked && entries.length > 0

  width: dockWindow.cellWidth
  height: dockWindow.cellHeight

  readonly property bool open: dockWindow.openFolderItem === icon
  // Files are over it, to be copied into it.
  readonly property bool dropOver: dockWindow.fileDrop.target === icon
  readonly property bool hovered: mouse.containsMouse && !dockWindow.dragging
  onHoveredChanged: if (hovered && !open) dockWindow.hoverIcon(icon, label); else dockWindow.leaveIcon(icon)

  // The folder below this one that the popup shows. It has a listing of its own.
  property string nestedPath: ""
  // Start the scan before the popup is built. A closed plain folder or
  // an overflow item needs neither workers nor the previous scan's buffers.
  property bool opening: false
  function openNow() {
    opening = true
    if (reader.item) reader.item.openNow()
  }
  onOpenChanged: {
    opening = false
    if (!open) nestedPath = ""
  }
  Loader {
    id: reader
    readonly property bool full: (icon.opening || icon.open) && !icon.nestedPath
    active: full || icon.stacked
    sourceComponent: FolderListing {
      files: icon.dock.files
      path: icon.path
      sort: icon.folder.sort
      limit: reader.full ? Folders.SHOWN_MAX : 3
    }
  }

  DockArt {
    dockWindow: icon.dockWindow
    hovered: icon.hovered
    target: icon.dropOver
    opacity: icon.dockWindow.pickup?.folder === icon.index ? 0.25 : 1

    SmoothIcon {
      pixels: icon.dockWindow.pixels
      anchors.fill: parent
      visible: !icon.stack
      source: icon.fits && !icon.stack ? icon.dock.files.folderIcon(icon.folder.icon) : ""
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
    Accessible.name: icon.label
    Accessible.description: icon.folder.path
    Accessible.expandable: true
    Accessible.expanded: icon.open
    onPicked: icon.dockWindow.toggleFolder(icon)
    onMenu: icon.dockWindow.menus.openFolder(icon)
    onPickedUp: function(at) { icon.dockWindow.startDrag(at, { folder: icon.index, path: icon.folder.path }) }
  }
}
