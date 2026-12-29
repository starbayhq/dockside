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

  // Keep a place in each parent without retaining its listing.
  property var trail: []
  property var returnTo: null
  readonly property bool nested: trail.length > 0
  readonly property string here: nested ? trail[trail.length - 1].path : folderItem ? folderItem.path : ""
  function enter(entry) {
    pop.trail = pop.trail.concat([{ name: entry.name, path: entry.path, node: entry.node,
      keyboard: byKey, view, offset: selection.offset() }])
  }
  // depth 0 is the folder itself.
  function goTo(depth) {
    pop.returnTo = pop.trail[depth]
    pop.trail = pop.trail.slice(0, depth)
  }
  function back() { if (pop.nested) pop.goTo(pop.trail.length - 1) }

  // Enter mustn't open Files while the keyboard selection is pending.
  onHereChanged: selection.reset(!!returnTo?.keyboard)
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
  // Keep the keyboard, selection and scroll position while Quick Look
  // borrows the space. Disable the controls behind it.
  property Item preview: null
  readonly property bool previewOnly: !!preview && preview.solo
  readonly property real screenH: dockWindow.screen ? dockWindow.screen.height : 1080

  // Where the folder icon's center falls, from the left edge: the overlay lines
  // it up with the icon.
  readonly property real anchorX: view === "fan" ? fanAnchorX : width / 2

  visible: !!folderItem
  width: view === "fan" ? fanWidth : card.width
  height: view === "fan" ? fanHeight : card.height

  readonly property alias rows: selection.rows
  readonly property alias selectedEntry: selection.selectedEntry
  readonly property alias byKey: selection.byKey
  property alias lookEntry: selection.lookEntry
  FolderSelection {
    id: selection
    popup: pop
    pane: pop.view === "fan" ? null : card.grid ? gridView : listView
    columns: card.grid ? card.cols : 1
    pageSize: card.grid ? card.shownRows : pop.view === "list" ? card.shownLines : pop.fanShown
  }
  onEntriesChanged: {
    // Even an empty listing consumes a pending return to a parent.
    const restore = loading ? null : returnTo
    if (restore) returnTo = null
    selection.updateRows(entries, restore)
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
    returnTo = null
    trail = []
    selection.reset(false)
    if (!folderItem) return
    grow = 0
    growAnim.restart()
    selection.forceActiveFocus()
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
    readonly property bool selected: !!entry && pop.selectedEntry === entry
    Accessible.role: Accessible.ListItem
    Accessible.name: entry ? Folders.fileLabel(entry.name) : ""
    Accessible.selectable: !!entry
    Accessible.selected: selected
    Accessible.focused: pop.byKey && selected && selection.activeFocus
    Accessible.onPressAction: if (visible && enabled && !pop.held) picked()
    signal picked()
    // A download can replace a file without changing its path.
    property var pressedEntry
    onPressed: {
      pressedEntry = entry
      if (entry) selection.select(entry, false)
    }
    onEntryChanged: {
      if (!Folders.sameFolderEntry(entry, pressedEntry)) pressedEntry = undefined
      selection.rowChanged(mouse)
    }
    onClicked: if (pressedEntry !== undefined && Folders.sameFolderEntry(entry, pressedEntry)) picked()
    // The FileThumb the drag shows.
    property Item thumb: null
    property size dragSize: Qt.size(pop.dockWindow.iconSize, pop.dockWindow.iconSize)
    property bool carried: false
    readonly property bool taken: !!entry && (pressed || carried)
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onContainsMouseChanged: selection.point(mouse)
    onPositionChanged: function(event) { selection.point(mouse, event) }
    Drag.dragType: Drag.Automatic
    Drag.supportedActions: Qt.CopyAction
    // A drop back into Dockside can check the version we picked up.
    // Other apps still receive the ordinary file URL.
    readonly property string docksideVersion: carried && entry ? entry.key || entry.link || entry.node || "" : ""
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
    visible: pop.view === "fan" && !pop.previewOnly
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
            Rectangle { anchors.fill: parent; radius: parent.radius; visible: blade.highlight; color: Look.selectedBackground }
            border.width: 1
            border.color: bladeMouse.selected && pop.byKey ? Look.accent : Look.edge
            Label {
              id: bladeName
              anchors.centerIn: parent
              width: Math.min(implicitWidth, pop.fanLabelMax - Look.px(20))
              elide: Text.ElideMiddle
              text: pop.loading ? pop.dock.t("folder.loading")
                : blade.more ? pop.dock.t("folder.openIn", pop.folder ? pop.folder.name : "") : blade.entry ? Folders.fileLabel(blade.entry.name) : ""
              color: blade.more ? Look.accent : blade.highlight ? Look.selectedForeground : Look.foreground
            }
          }
          Item {
            width: pop.fanIcon
            height: pop.fanIcon
            FileThumb {
              id: bladeIcon
              anchors.fill: parent
              visible: !blade.more
              entry: blade.entry ? pop.entries[blade.index] || blade.entry : null
              files: pop.files
              cache: false
              scale: blade.highlight ? 1.08 : 1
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
        readonly property bool highlight: more ? bladeMouse.containsMouse : bladeMouse.selected
        FileMouse {
          id: bladeMouse
          Accessible.role: blade.more ? Accessible.Button : Accessible.ListItem
          Accessible.name: bladeName.text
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

  // Grid and list share the same file, thumbnail and pointer behavior.
  // Each view only lays out the picture and the name.
  component FileCell: Rectangle {
    id: cell
    required property int index
    readonly property var entry: pop.rows[index] || null
    readonly property alias picture: icon
    readonly property alias caption: name
    radius: Style.cornerRadius
    color: cellMouse.selected ? Look.selectedBackground : "transparent"
    border.width: cellMouse.selected && pop.byKey ? Math.max(1, Look.px(2)) : 0
    border.color: Look.accent
    FileThumb {
      id: icon
      entry: pop.entries[cell.index] || cell.entry
      files: pop.files
      cache: false
      height: width
    }
    Label {
      id: name
      text: cell.entry ? Folders.fileLabel(cell.entry.name) : ""
      color: cellMouse.selected ? Look.selectedForeground : Look.foreground
    }
    FileMouse {
      id: cellMouse
      anchors.fill: parent
      entry: cell.entry
      enabled: !!entry
      thumb: icon
      onPicked: pop.open(cell.entry)
    }
  }

  // Wide rather than tall, at most about half the display's height; past that it
  // scrolls.
  Card {
    id: card
    visible: pop.view !== "fan" && !pop.previewOnly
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
    // A bar or display resize can put the same file in a different row.
    onColsChanged: if (grid && pop.byKey) Qt.callLater(selection.reveal)
    onViewHChanged: if (pop.byKey) Qt.callLater(selection.reveal)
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
      FontMetrics { id: titles; font.family: Look.fontFamily; font.pixelSize: Math.round(Style.font.title) }
      Row {
        id: path
        x: Look.px(16)
        width: Math.max(0, parent.width - 2 * x)
        height: parent.height
        clip: true
        spacing: Look.px(8)
        readonly property real separator: Look.px(12)
        readonly property real room: width - (pop.nested ? backButton.width + spacing : 0)
          - (count.text ? count.width + spacing : 0)
        readonly property string rootName: pop.folder ? pop.folder.name || pop.folder.path : ""
        Label {
          id: backButton
          visible: pop.nested
          width: Look.px(20)
          height: path.height
          verticalAlignment: Text.AlignVCenter
          horizontalAlignment: Text.AlignHCenter
          text: Icons.glyph("back")
          color: backMouse.containsMouse ? Look.accent : Look.foreground
          opacity: backMouse.containsMouse ? 1 : 0.7
          Accessible.role: Accessible.Button
          Accessible.name: pop.dock.t("folder.back", Folders.fileLabel(pop.trail[pop.trail.length - 2]?.name || path.rootName))
          Accessible.onPressAction: if (visible && enabled) pop.back()
          MouseArea {
            id: backMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: pop.back()
          }
        }
        Repeater {
          model: pop.folder ? Folders.breadcrumbs(path.rootName, pop.trail, path.room,
            path.separator + 2 * path.spacing, Look.px(84), name => titles.advanceWidth(name)) : []
          delegate: Row {
            id: crumb
            required property var modelData
            required property int index
            readonly property bool last: modelData.depth === pop.trail.length
            height: path.height
            spacing: path.spacing
            Label {
              visible: crumb.index > 0
              width: path.separator
              horizontalAlignment: Text.AlignHCenter
              anchors.verticalCenter: parent.verticalCenter
              opacity: 0.5
              text: crumb.modelData.skipped ? "…" : "›"
              Accessible.ignored: true
            }
            Label {
              width: crumb.modelData.width
              height: path.height
              verticalAlignment: Text.AlignVCenter
              elide: Text.ElideMiddle
              text: crumb.modelData.name
              size: Style.font.title
              color: crumbMouse.containsMouse ? Look.accent : Look.foreground
              opacity: crumb.last || crumbMouse.containsMouse ? 1 : 0.55
              Accessible.role: crumb.last ? Accessible.StaticText : Accessible.Button
              Accessible.name: text
              Accessible.onPressAction: if (visible && enabled && !crumb.last) pop.goTo(crumb.modelData.depth)
              MouseArea {
                id: crumbMouse
                anchors.fill: parent
                enabled: !crumb.last
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: pop.goTo(crumb.modelData.depth)
              }
            }
          }
        }
        Label {
          id: count
          visible: text !== ""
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
      onMovementStarted: selection.scrolling()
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
      model: pop.view === "grid" ? pop.rows.length : 0
      delegate: FileCell {
        id: tile
        width: card.cell
        height: card.cellH
        picture.anchors.horizontalCenter: tile.horizontalCenter
        picture.y: Look.px(8)
        picture.width: Look.px(50)
        picture.sourceSize: Qt.size(Math.min(128, tile.picture.width * 2), Math.min(128, tile.picture.width * 2))
        caption.anchors.top: tile.picture.bottom
        caption.anchors.topMargin: Look.px(4)
        caption.anchors.horizontalCenter: tile.horizontalCenter
        caption.width: tile.width - Look.px(8)
        caption.horizontalAlignment: Text.AlignHCenter
        caption.wrapMode: Text.WrapAnywhere
        caption.maximumLineCount: 2
        caption.elide: Text.ElideRight
        caption.size: Style.font.bodySmall
      }
    }

    ListView {
      id: listView
      onMovementStarted: selection.scrolling()
      visible: !card.grid
      x: card.pad
      y: card.bodyY
      width: card.width - card.pad * 2
      height: card.viewH
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      cacheBuffer: 0
      model: pop.view === "list" ? pop.rows.length : 0
      delegate: FileCell {
        id: line
        width: listView.width
        height: card.rowH
        picture.x: Look.px(10)
        picture.anchors.verticalCenter: line.verticalCenter
        picture.width: Look.px(22)
        picture.sourceSize: Qt.size(64, 64)
        caption.x: Look.px(42)
        caption.anchors.verticalCenter: line.verticalCenter
        caption.width: line.width - line.caption.x - Look.px(10)
        caption.elide: Text.ElideMiddle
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
      readonly property real room: Math.max(0, width - Look.px(18))
      HintButton {
        id: quick
        maxWidth: footer.room / 2
        title: pop.dock.t("folder.quickLook")
        key: pop.dock.t("key.space")
        visible: card.n > 0
        enabled: !!pop.selectedEntry || !!pop.lookEntry
        onClicked: selection.toggleLook()
      }
      HintButton {
        maxWidth: footer.room - (quick.visible ? quick.width : 0)
        title: pop.total > card.n ? pop.dock.t("folder.showAll", pop.total) : pop.dock.t("folder.openInFiles")
        key: pop.byKey ? "Ctrl+↵" : "↵"
        onClicked: pop.openFolder()
      }
    }
  }
}
