pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import ".."
import "../../core/Folders.js" as Folders
import "../../core/Icons.js" as Icons
import "../../services"

// What is in a folder, next to its icon: a fan of files curving away from it, a
// grid or a list, each with a way into the file manager. A click opens a file
// and closes the popup, or steps into a folder, which the path on top leads
// back out of.
Item {
  id: pop

  required property var dockWindow
  // The FolderIcon whose contents show, or null.
  property var folderItem: null
  readonly property var dock: dockWindow.dock
  readonly property var files: dock.files
  readonly property var folder: folderItem ? folderItem.folder : null
  readonly property var latest: nested ? (below.item ? below.item.result : null) : folderItem ? folderItem.listing : null
  // While a file is dragged out everything stays as it was: a folder that
  // changes would take the file, and with it the drag, away.
  property var held: null
  readonly property var listing: held || latest
  function carry() {
    held = listing
    dockWindow.draggingOut = true
  }
  function dropped() {
    held = null
    dockWindow.draggingOut = false
    dockWindow.closeFolder()
  }
  // A closed stack knows the total but only owns a sample. Reserve the
  // card's space without creating clickable or draggable sample rows.
  readonly property bool loading: !listing || !!listing.sample
  readonly property var entries: loading ? [] : listing.items
  readonly property int total: listing ? listing.count : 0
  readonly property bool partial: !!listing && listing.partial
  // The card has room for errors, an empty state and partial-scan notices.
  readonly property int fanIcon: Math.round(dockWindow.iconSize * 1.15)
  readonly property int fanStep: Math.round(fanIcon * 1.12)
  readonly property int fanShown: Math.min(Folders.FAN_MAX, total)
  readonly property int fanLabelMax: Look.px(220)
  readonly property int fanCurve: Math.round(fanIcon * 0.9)
  readonly property real fanAnchorX: fanLabelMax + Style.spacing.md + fanIcon / 2
  readonly property real fanWidth: fanAnchorX + fanIcon / 2 + fanCurve + Style.spacing.md
  // Include the rise of the file-manager pill rotated by six degrees.
  readonly property real fanHeight: (fanShown + 1) * fanStep + Math.ceil(fanAnchorX * Math.sin(Math.PI / 30))
  readonly property string view: {
    const preferred = folder ? Folders.folderView(folder.view, total, nested || partial || !total) : "grid"
    if (preferred === "fan" && (fanHeight > maxHeight || fanWidth > maxWidth)) return "grid"
    return preferred
  }

  // The subfolders stepped into, as { name, path }; the folder itself has none.
  property var trail: []
  readonly property bool nested: trail.length > 0
  readonly property string here: nested ? trail[trail.length - 1].path : folderItem ? folderItem.path : ""
  function enter(entry) { pop.trail = pop.trail.concat([{ name: entry.name, path: entry.path }]) }
  // depth 0 is the folder itself.
  function goTo(depth) { pop.trail = pop.trail.slice(0, depth) }
  function back() { if (pop.nested) pop.goTo(pop.trail.length - 1) }

  onHereChanged: {
    hoveredEntry = null
    lookEntry = null
  }
  // Only the current level needs a full listing and a watch. Restore the
  // icon's own path when going back, switching icons or closing the popup.
  Binding {
    target: pop.folderItem
    property: "nestedPath"
    value: pop.here
    when: pop.nested && !!pop.folderItem
  }
  Loader {
    id: below
    active: pop.nested
    sourceComponent: FolderListing {
      files: pop.files
      path: pop.here
      sort: pop.folder ? pop.folder.sort : "added"
      limit: Folders.SHOWN_MAX
    }
  }

  // The overlay supplies the space left between the dock and the bar.
  property real maxWidth: 1000
  property real maxHeight: 600
  readonly property real screenH: dockWindow.screen ? dockWindow.screen.height : 1080

  // Where the folder icon's center falls, from the left edge: the overlay lines
  // it up with the icon.
  readonly property real anchorX: view === "fan" ? fanAnchorX : width / 2

  visible: !!folderItem
  width: view === "fan" ? fanWidth : card.width
  height: view === "fan" ? fanHeight : card.height


  // The file under the pointer, for Quick Look; and the file shown there.
  property var hoveredEntry: null
  property var lookEntry: null
  // Both views use a count so a new scan of a full page can reuse the
  // visible delegates. Thumbnail-only changes leave the rows alone.
  property var rows: []
  property var liveEntries: []
  onEntriesChanged: {
    liveEntries = entries
    if (Folders.sameFolderRows(rows, entries)) return
    hoveredEntry = null
    rows = entries
    if (gridView && gridView.count) gridView.positionViewAtBeginning()
    if (listView && listView.count) listView.positionViewAtBeginning()
    if (lookEntry) {
      const updated = entries.find(function(e) { return e.path === pop.lookEntry.path })
      // Symlinks and directories have no preview key, but their metadata can change.
      if (!Folders.sameFolderEntry(updated, lookEntry)) lookEntry = updated || null
    }
  }
  function hover(entry, on) {
    if (on) {
      pop.hoveredEntry = entry
      // Quick Look follows a moving pointer. A rescan alone keeps the
      // preview on the same path, even when its row moves.
      if (pop.lookEntry) pop.lookEntry = entry
    }
    else if (pop.hoveredEntry === entry) pop.hoveredEntry = null
  }

  // Space shows or hides Quick Look of the file under the pointer; Escape
  // closes that, then the popup; Enter opens the folder in the file manager;
  // Backspace or Alt+Left steps back.
  Item {
    id: keys
    focus: true
    Keys.onPressed: function(event) {
      if (event.key === Qt.Key_Space) {
        pop.lookEntry = pop.lookEntry ? null : pop.hoveredEntry
        event.accepted = true
      } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
        pop.openFolder()
        event.accepted = true
      } else if (event.key === Qt.Key_Escape) {
        if (pop.lookEntry) pop.lookEntry = null
        else pop.dockWindow.closeFolder()
        event.accepted = true
      } else if (pop.nested && (event.key === Qt.Key_Backspace
          || (event.key === Qt.Key_Left && event.modifiers & Qt.AltModifier))) {
        pop.back()
        event.accepted = true
      }
    }
  }

  function open(entry) {
    if (entry.dir) return pop.enter(entry)
    pop.files.open(entry.path)
    pop.dockWindow.closeFolder()
  }
  function openFolder() {
    pop.files.open(pop.here)
    pop.dockWindow.closeFolder()
  }

  // Grows out of the dock each time it opens.
  property real grow: 0
  function startOpen() {
    held = null
    trail = []
    hoveredEntry = null
    lookEntry = null
    if (!folderItem) return
    grow = 0
    growAnim.restart()
    keys.forceActiveFocus()
  }
  onFolderItemChanged: startOpen()
  Component.onCompleted: if (folderItem) startOpen()
  // The pointer on a file: a click opens it, a drag takes it to whatever takes
  // files, a window or a folder on the dock. The popup stays until that ends.
  // A folder that changes can put another file under the same press: that is
  // neither opened nor taken.
  component FileMouse: MouseArea {
    id: mouse
    property var entry: null
    signal picked()
    // A download can replace a file without changing its path.
    property var pressedEntry
    onPressed: pressedEntry = entry
    onEntryChanged: {
      if (!Folders.sameFolderEntry(entry, pressedEntry)) pressedEntry = undefined
      if (containsMouse) pop.hoveredEntry = entry
    }
    onClicked: if (pressedEntry !== undefined && Folders.sameFolderEntry(entry, pressedEntry)) picked()
    // The FileThumb the drag shows.
    property Item thumb: null
    property size dragSize: Qt.size(pop.dockWindow.iconSize, pop.dockWindow.iconSize)
    property bool carried: false
    readonly property bool taken: !!entry && (pressed || carried)
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onContainsMouseChanged: if (entry) pop.hover(entry, containsMouse)
    Drag.dragType: Drag.Automatic
    Drag.supportedActions: Qt.CopyAction
    Drag.mimeData: taken ? { "text/uri-list": Folders.fileUrl(entry.path) + "\r\n" } : ({})
    Drag.imageSource: taken && thumb ? thumb.source : ""
    Drag.imageSourceSize: dragSize
    Drag.active: carried
    Drag.onDragFinished: pop.dropped()
    Component.onDestruction: if (carried && pop && pop.held) pop.dropped()
    DragHandler {
      id: drag
      target: null
      enabled: !!mouse.entry
      onActiveChanged: {
        const take = active && Folders.sameFolderEntry(mouse.entry, mouse.pressedEntry)
        if (take) pop.carry()
        mouse.carried = take
      }
    }
  }
  NumberAnimation { id: growAnim; target: pop; property: "grow"; to: 1; duration: pop.dock.duration(220); easing.type: Easing.OutCubic }

  // ---- fan

  Item {
    id: fan
    readonly property bool down: pop.dockWindow.position === "top"
    readonly property bool mirror: pop.dockWindow.position === "left"
    visible: pop.view === "fan"
    enabled: !pop.loading
    width: pop.fanWidth
    height: pop.fanHeight

    Repeater {
      model: fan.visible ? (pop.loading ? 1 : pop.fanShown + 1) : 0
      delegate: Item {
        id: blade
        required property int index
        // The last blade is the way into the file manager.
        readonly property bool more: index === pop.fanShown
        readonly property var entry: more || pop.loading ? null : pop.rows[index]
        readonly property real t: (index + 1) / (pop.fanShown + 1)
        width: fan.width
        height: pop.fanStep
        y: fan.down ? (index + 1) * pop.fanStep * pop.grow - height
          : fan.height - (index + 1) * pop.fanStep * pop.grow
        opacity: pop.grow

        Row {
          id: bladeRow
          readonly property real end: pop.fanAnchorX + pop.fanIcon / 2 + pop.fanCurve * blade.t * blade.t
          x: fan.mirror ? fan.width - end : end - width
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.spacing.md
          rotation: blade.t * (fan.down || fan.mirror ? -6 : 6)
          transformOrigin: fan.mirror ? Item.Left : Item.Right
          layoutDirection: fan.mirror ? Qt.RightToLeft : Qt.LeftToRight

          Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(pop.fanLabelMax, bladeName.implicitWidth + Look.px(20))
            height: Look.px(26)
            radius: Math.min(Style.cornerRadius, height / 2)
            color: Look.opaque
            Rectangle { anchors.fill: parent; radius: parent.radius; visible: bladeMouse.containsMouse; color: Look.selectedBackground }
            border.width: 1
            border.color: Look.edge
            Label {
              id: bladeName
              anchors.centerIn: parent
              width: Math.min(implicitWidth, pop.fanLabelMax - Look.px(20))
              elide: Text.ElideMiddle
              text: pop.loading ? pop.dock.t("folder.loading")
                : blade.more ? pop.dock.t("folder.openIn", pop.folder ? pop.folder.name : "") : blade.entry ? Folders.fileLabel(blade.entry.name) : ""
              color: blade.more ? Look.accent : bladeMouse.containsMouse ? Look.selectedForeground : Look.foreground
            }
          }
          Item {
            width: pop.fanIcon
            height: pop.fanIcon
            FileThumb {
              id: bladeIcon
              anchors.fill: parent
              visible: !blade.more
              entry: blade.entry ? pop.liveEntries[blade.index] || blade.entry : null
              files: pop.files
              cache: false
              scale: bladeMouse.containsMouse ? 1.08 : 1
              Behavior on scale { enabled: pop.dock.animates; ScaleAnimator { duration: pop.dock.duration(100) } }
            }
            Label {
              anchors.centerIn: parent
              visible: blade.more
              text: Icons.glyph("reveal")
              color: Look.accent
              size: pop.fanIcon * 0.5
            }
          }
        }
        FileMouse {
          id: bladeMouse
          x: bladeRow.x
          width: bladeRow.width
          height: parent.height
          entry: blade.entry
          thumb: bladeIcon
          dragSize: Qt.size(pop.fanIcon, pop.fanIcon)
          onPicked: blade.more ? pop.openFolder() : pop.open(blade.entry)
        }
      }
    }
  }

  // ---- grid and list

  // Wide rather than tall, at most about half the display's height; past that it
  // scrolls.
  Card {
    id: card
    visible: pop.view !== "fan"
    enabled: !pop.loading
    readonly property bool grid: pop.view === "grid"
    readonly property int pad: Look.px(8) + borderLeft
    readonly property int cell: Math.max(1, Math.min(Look.px(96), Math.floor(pop.maxWidth) - pad * 2))
    readonly property int cellH: Look.px(100)
    readonly property int rowH: Look.px(34)
    // Prefer at least four columns, but only when they fit on the display.
    readonly property real maxW: Math.min(pop.maxWidth, 1600, Math.max(pop.maxWidth * 0.62, cell * 4 + pad * 2))
    readonly property real roomH: Math.max(0, Math.min(pop.maxHeight, Math.max(Look.px(320), pop.screenH * 0.5))
      - header.height - footer.height - (borderTop + Look.px(8)) * 2)
    readonly property int n: pop.loading ? Math.min(pop.total, Folders.SHOWN_MAX) : pop.entries.length
    readonly property int cols: Math.max(1, Math.min(12, Math.floor((maxW - pad * 2) / cell), Math.max(4, Math.ceil(Math.sqrt(n * 2.6)))))
    readonly property int rows: Math.max(1, Math.ceil(n / cols))
    readonly property int shownRows: Math.max(1, Math.min(rows, Math.floor(roomH / cellH)))
    readonly property int shownLines: Math.max(1, Math.min(n, Math.floor(roomH / rowH)))
    readonly property real viewH: Math.min(roomH, n === 0 ? Look.px(80) : grid ? shownRows * cellH : shownLines * rowH)
    width: Math.min(pop.maxWidth, (grid ? cols * cell : Look.px(380)) + pad * 2)
    height: header.height + viewH + footer.height + (borderTop + Look.px(8)) * 2
    opacity: pop.grow
    transform: Translate {
      x: -pop.dockWindow.inwardX * (1 - pop.grow) * 20
      y: -pop.dockWindow.inwardY * (1 - pop.grow) * 20
    }

    // The mouse's back button steps back; the files take only clicks.
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.BackButton; onClicked: pop.back() }

    // ← Folder › Sub › Sub  count: each part but the last leads back to it.
    Item {
      id: header
      x: card.borderLeft
      y: card.borderTop
      width: card.width - card.borderLeft - card.borderRight
      height: Look.px(44)
      Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: Style.spacing.hairline; color: Look.line }
      Row {
        id: path
        x: Look.px(16)
        width: Math.min(implicitWidth, parent.width - Look.px(32))
        anchors.verticalCenter: parent.verticalCenter
        clip: true
        spacing: Look.px(8)
        Label {
          visible: pop.nested
          anchors.verticalCenter: parent.verticalCenter
          text: Icons.glyph("back")
          color: backMouse.containsMouse ? Look.accent : Look.foreground
          opacity: backMouse.containsMouse ? 1 : 0.7
          MouseArea {
            id: backMouse
            anchors.fill: parent
            anchors.margins: -Look.px(6)
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: pop.back()
          }
        }
        Repeater {
          model: pop.folder ? [pop.folder.name].concat(pop.trail.map(function(t) { return t.name })) : []
          delegate: Row {
            id: crumb
            required property string modelData
            required property int index
            readonly property bool last: index === pop.trail.length
            anchors.verticalCenter: parent.verticalCenter
            spacing: Look.px(8)
            Label { visible: crumb.index > 0; anchors.verticalCenter: parent.verticalCenter; opacity: 0.4; text: "›" }
            Label {
              anchors.verticalCenter: parent.verticalCenter
              width: Math.min(implicitWidth, Math.round(header.width / 4))
              elide: Text.ElideMiddle
              text: Folders.fileLabel(crumb.modelData)
              size: Style.font.title
              color: crumbMouse.containsMouse ? Look.accent : Look.foreground
              opacity: crumb.last || crumbMouse.containsMouse ? 1 : 0.55
              MouseArea {
                id: crumbMouse
                anchors.fill: parent
                enabled: !crumb.last
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: pop.goTo(crumb.index)
              }
            }
          }
        }
        Label {
          anchors.verticalCenter: parent.verticalCenter
          text: pop.total > 0 && !pop.partial ? String(pop.total) : ""
          size: Style.font.bodySmall
          opacity: 0.55
        }
      }
    }

    readonly property real bodyY: header.y + header.height + Look.px(8)
    Label {
      x: card.pad
      y: card.bodyY
      width: card.width - card.pad * 2
      height: card.viewH
      horizontalAlignment: Text.AlignHCenter
      verticalAlignment: Text.AlignVCenter
      wrapMode: Text.Wrap
      elide: Text.ElideRight
      visible: pop.loading || card.n === 0
      text: pop.loading ? pop.dock.t("folder.loading")
        : pop.listing.failed ? pop.dock.t("folder.failed")
        : pop.partial ? pop.dock.t("folder.partial") : pop.dock.t("folder.empty")
      opacity: 0.55
    }

    GridView {
      id: gridView
      visible: card.grid
      x: card.pad
      y: card.bodyY
      width: card.cols * card.cell
      height: card.viewH
      cellWidth: card.cell
      cellHeight: card.cellH
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      cacheBuffer: 0
      model: card.visible && card.grid ? pop.rows.length : 0
      delegate: Rectangle {
        id: cell
        required property int index
        readonly property var entry: pop.rows[index] || null
        readonly property bool selected: cellMouse.containsMouse
        width: card.cell
        height: card.cellH
        radius: Style.cornerRadius
        color: selected ? Look.selectedBackground : "transparent"
        FileThumb {
          id: cellIcon
          entry: pop.liveEntries[cell.index] || cell.entry
          files: pop.files
          cache: false
          anchors.horizontalCenter: parent.horizontalCenter
          y: Look.px(8)
          width: Look.px(50)
          height: width
          sourceSize: Qt.size(Math.min(128, width * 2), Math.min(128, width * 2))
        }
        Label {
          anchors.top: cellIcon.bottom
          anchors.topMargin: Look.px(4)
          anchors.horizontalCenter: parent.horizontalCenter
          width: parent.width - Look.px(8)
          horizontalAlignment: Text.AlignHCenter
          wrapMode: Text.WrapAnywhere
          maximumLineCount: 2
          elide: Text.ElideRight
          size: Style.font.bodySmall
          text: cell.entry ? Folders.fileLabel(cell.entry.name) : ""
          color: cell.selected ? Look.selectedForeground : Look.foreground
        }
        FileMouse {
          id: cellMouse
          anchors.fill: parent
          entry: cell.entry
          enabled: !!entry
          thumb: cellIcon
          onPicked: pop.open(cell.entry)
        }
      }
    }

    ListView {
      id: listView
      visible: !card.grid
      x: card.pad
      y: card.bodyY
      width: card.width - card.pad * 2
      height: card.viewH
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      cacheBuffer: 0
      model: card.visible && !card.grid ? pop.rows.length : 0
      delegate: Rectangle {
        id: line
        required property int index
        readonly property var entry: pop.rows[index] || null
        readonly property bool selected: lineMouse.containsMouse
        width: listView.width
        height: card.rowH
        radius: Style.cornerRadius
        color: selected ? Look.selectedBackground : "transparent"
        FileThumb {
          id: lineIcon
          entry: pop.liveEntries[line.index] || line.entry
          files: pop.files
          cache: false
          x: Look.px(10)
          anchors.verticalCenter: parent.verticalCenter
          width: Look.px(22)
          height: width
          sourceSize: Qt.size(64, 64)
        }
        Label {
          x: Look.px(42)
          anchors.verticalCenter: parent.verticalCenter
          width: parent.width - x - Look.px(10)
          elide: Text.ElideMiddle
          text: line.entry ? Folders.fileLabel(line.entry.name) : ""
          color: line.selected ? Look.selectedForeground : Look.foreground
        }
        FileMouse {
          id: lineMouse
          anchors.fill: parent
          entry: line.entry
          enabled: !!entry
          thumb: lineIcon
          onPicked: pop.open(line.entry)
        }
      }
    }

    // A thin bar for a view that scrolls.
    Rectangle {
      readonly property var view: card.grid ? gridView : listView
      visible: view.contentHeight > view.height + 1
      x: card.width - card.borderRight - width - 2
      y: view.y + view.height * view.visibleArea.yPosition
      width: 3
      height: Math.max(12, view.height * view.visibleArea.heightRatio)
      radius: Math.min(Style.cornerRadius, 1.5)
      color: Util.alpha(Look.foreground, 0.3)
    }

    Footer {
      id: footer
      x: card.borderLeft
      y: card.height - card.borderBottom - height
      width: header.width
      height: Look.px(38)
      title: pop.partial && card.n ? pop.dock.t("folder.partial") : ""
      HintButton {
        title: pop.dock.t("folder.quickLook")
        key: pop.dock.t("key.space")
        visible: card.n > 0
        enabled: !!pop.hoveredEntry || !!pop.lookEntry
      }
      HintButton {
        title: pop.total > card.n ? pop.dock.t("folder.showAll", pop.total) : pop.dock.t("folder.openInFiles")
        key: "↵"
        onClicked: pop.openFolder()
      }
    }
  }
}
