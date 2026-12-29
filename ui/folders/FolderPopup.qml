pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Ui as Ui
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
    const pane = view === "grid" ? gridView : listView
    pop.trail = pop.trail.concat([{ name: entry.name, path: entry.path, node: entry.node,
      keyboard: byKey, view, offset: view === "fan" ? 0 : pane.contentY - pane.originY }])
  }
  // depth 0 is the folder itself.
  function goTo(depth) {
    pop.returnTo = pop.trail[depth]
    pop.trail = pop.trail.slice(0, depth)
  }
  function back() { if (pop.nested) pop.goTo(pop.trail.length - 1) }

  onHereChanged: {
    hoverPick.clear()
    // Enter mustn't open Files while the keyboard selection is pending.
    byKey = !!returnTo?.keyboard
    selectedEntry = null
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


  // The last file pointed at stays selected on the way to the Quick
  // Look button. A keyboard selection only yields to actual movement.
  property var selectedEntry: null
  property bool byKey: false
  property var lookEntry: null
  readonly property int selectableCount: view === "fan" ? Math.min(rows.length, fanShown) : rows.length
  // A partial scan or tight screen can temporarily turn a fan into a grid.
  // When the fan comes back the actual files may not have changed at all.
  onSelectableCountChanged: {
    if (selectedEntry && rows.indexOf(selectedEntry) >= selectableCount) selectedEntry = null
    // An unrelated rescan can replace the row objects while the same
    // preview stays open. Its path still identifies it in the new rows.
    if (lookEntry && previewIndex() >= selectableCount) lookEntry = null
  }
  function previewIndex() { return rows.findIndex(e => e.path === pop.lookEntry.path) }
  Ui.PointerMoveGate { id: gate; referenceItem: pop }

  // Crossing rows on the way to Quick Look (or into the preview to
  // scroll it) shouldn't replace the file the pointer rested on.
  Timer {
    id: hoverPick
    interval: 75
    property Item candidate: null
    function clear() { stop(); candidate = null }
    function consider(mouse) {
      if (!mouse.entry || !mouse.visible || pop.held) return
      if (!pop.byKey && !pop.lookEntry && !pop.selectedEntry) return pop.select(mouse.entry, false)
      if (!pop.byKey && mouse.entry === pop.selectedEntry) return clear()
      candidate = mouse
      restart()
    }
    function apply() {
      const mouse = candidate
      clear()
      if (mouse?.visible && mouse.containsMouse && mouse.entry && !pop.held) pop.select(mouse.entry, false)
    }
    onTriggered: apply()
  }

  function select(entry, keyboard) {
    hoverPick.clear()
    byKey = keyboard
    selectedEntry = entry
    if (lookEntry) lookEntry = entry
    if (keyboard) {
      gate.reset()
      Qt.callLater(pop.reveal)
    }
  }
  function reveal() {
    if (!byKey || !selectedEntry || view === "fan") return
    const index = rows.indexOf(selectedEntry)
    const fileView = card.grid ? gridView : listView
    fileView.forceLayout()
    if (index >= 0 && index < fileView.count) fileView.positionViewAtIndex(index, ListView.Contain)
  }
  function restoreScroll(path, offset) {
    if (!visible || here !== path || loading || view === "fan" || (byKey && selectedEntry)) return
    const pane = view === "grid" ? gridView : listView
    pane.forceLayout()
    Util.clampContentY(pane, pane.originY + offset)
  }
  function toggleLook() { lookEntry = lookEntry ? null : selectedEntry }
  // A wheel or touch scroll may leave the selected file off screen.
  // Arrow-key navigation uses positionViewAtIndex and does not flick.
  function scrolling() {
    if (byKey) {
      byKey = false
      selectedEntry = null
    }
  }

  // Both views use a count so a new scan of a full page can reuse the
  // visible delegates. Thumbnail-only changes leave the rows alone.
  property var rows: []
  property var liveEntries: []
  onEntriesChanged: {
    liveEntries = entries
    // A settled empty listing looks just like the loading placeholder.
    // Consume the return even then, before an unrelated file appears.
    const restore = loading ? null : returnTo
    if (restore) returnTo = null
    if (!restore && Folders.sameFolderRows(rows, entries)) return
    const old = selectedEntry
    const fileView = view === "grid" ? gridView : listView
    const offset = restore ? (restore.view === view ? restore.offset : 0)
      : rows.length && entries.length && fileView ? fileView.contentY - fileView.originY : 0
    selectedEntry = null
    rows = entries
    if (restore?.keyboard) {
      const folder = rows.find((e, i) => i < selectableCount && e.dir
        && e.path === restore.path && e.node === restore.node)
      select(folder || null, true)
    } else if (old && !selectedEntry) {
      // Never let a replacement file inherit the old one's Enter key.
      const index = rows.findIndex(e => Folders.sameFolderEntry(e, old))
      if (index >= 0 && index < selectableCount) selectedEntry = rows[index]
    }
    if (byKey && selectedEntry) Qt.callLater(pop.reveal)
    // The grid's origin can change as the new column count settles.
    else if (offset > 0) Qt.callLater(pop.restoreScroll, here, offset)
    if (lookEntry) {
      const updated = entries.find((e, i) => i < selectableCount && e.path === pop.lookEntry.path)
      // Symlinks and directories have no preview key, but their metadata can change.
      if (!Folders.sameFolderEntry(updated, lookEntry)) lookEntry = updated || null
    }
  }
  // Up follows a fan away from a bottom dock. A top dock fans down.
  function navigate(key) {
    if (!selectableCount || loading) return false
    const grid = view === "grid"
    const page = grid ? card.shownRows : view === "list" ? card.shownLines : fanShown
    let across = 0, down = 0, index = rows.indexOf(selectedEntry)
    if (key === Qt.Key_Home) index = 0
    else if (key === Qt.Key_End) index = selectableCount - 1
    else {
      if (key === Qt.Key_Up) down = -1
      else if (key === Qt.Key_Down) down = 1
      else if (key === Qt.Key_PageUp) down = -Math.max(1, page - 1)
      else if (key === Qt.Key_PageDown) down = Math.max(1, page - 1)
      else if (grid && key === Qt.Key_Left) across = -1
      else if (grid && key === Qt.Key_Right) across = 1
      else return false
      if (view === "fan" && !fan.down) down = -down
      // A save invalidates Enter, but the visible preview is still
      // the starting point for the next arrow or page key.
      if (index < 0 && byKey && lookEntry) index = previewIndex()
      index = Folders.fileStep(index, selectableCount, grid ? card.cols : 1, across, down)
    }
    select(rows[index], true)
    return true
  }

  // Without a keyboard selection Enter still opens the folder itself.
  Item {
    id: keys
    focus: true
    Keys.onPressed: function(event) {
      if (pop.held || !pop.visible) return
      // Keep plain Page Up and Page Down for browsing the folder.
      if (pop.preview && event.modifiers === Qt.ControlModifier && pop.preview.scrollText(event.key)) {
        event.accepted = true
        return
      }
      if (event.key === Qt.Key_Space) {
        if (!event.isAutoRepeat) {
          if (!pop.lookEntry) hoverPick.apply()
          pop.toggleLook()
        }
      } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
        if (!event.isAutoRepeat) {
          if (event.modifiers & Qt.ControlModifier) pop.openFolder()
          else if (!pop.loading && !pop.byKey) pop.openFolder()
          else if (!pop.loading && pop.selectedEntry) pop.open(pop.selectedEntry)
        }
      } else if (event.key === Qt.Key_Escape) {
        if (pop.lookEntry) pop.lookEntry = null
        else pop.dockWindow.closeFolder()
      } else if (pop.nested && (event.key === Qt.Key_Backspace
          || (event.key === Qt.Key_Left && event.modifiers & Qt.AltModifier))) {
        pop.back()
      } else if (event.modifiers & (Qt.AltModifier | Qt.ControlModifier | Qt.MetaModifier) || !pop.navigate(event.key)) return
      event.accepted = true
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
    returnTo = null
    trail = []
    byKey = false
    selectedEntry = null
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
    readonly property bool selected: !!entry && pop.selectedEntry === entry
    Accessible.role: Accessible.ListItem
    Accessible.name: entry ? Folders.fileLabel(entry.name) : ""
    Accessible.selectable: !!entry
    Accessible.selected: selected
    Accessible.focused: pop.byKey && selected && keys.activeFocus
    Accessible.onPressAction: if (visible && enabled && !pop.held) picked()
    signal picked()
    // A download can replace a file without changing its path.
    property var pressedEntry
    onPressed: {
      pressedEntry = entry
      if (entry) pop.select(entry, false)
    }
    onEntryChanged: {
      if (hoverPick.candidate === mouse) hoverPick.clear()
      if (!Folders.sameFolderEntry(entry, pressedEntry)) pressedEntry = undefined
      // An entry under a stationary pointer may change on rescan. Keep
      // an open preview on its path until the pointer actually moves.
      if (containsMouse && !pop.byKey) pop.selectedEntry = entry
    }
    onClicked: if (pressedEntry !== undefined && Folders.sameFolderEntry(entry, pressedEntry)) picked()
    // The FileThumb the drag shows.
    property Item thumb: null
    property size dragSize: Qt.size(pop.dockWindow.iconSize, pop.dockWindow.iconSize)
    property bool carried: false
    readonly property bool taken: !!entry && (pressed || carried)
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onContainsMouseChanged: {
      if (containsMouse && !pop.byKey) hoverPick.consider(mouse)
      else if (hoverPick.candidate === mouse) hoverPick.clear()
    }
    onPositionChanged: function(event) {
      if (entry && gate.moved(mouse, event)) hoverPick.consider(mouse)
    }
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
              entry: blade.entry ? pop.liveEntries[blade.index] || blade.entry : null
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
    onColsChanged: if (grid && pop.byKey) Qt.callLater(pop.reveal)
    onViewHChanged: if (pop.byKey) Qt.callLater(pop.reveal)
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
      onMovementStarted: pop.scrolling()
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
      delegate: Rectangle {
        id: cell
        required property int index
        readonly property var entry: pop.rows[index] || null
        readonly property bool selected: cellMouse.selected
        width: card.cell
        height: card.cellH
        radius: Style.cornerRadius
        color: selected ? Look.selectedBackground : "transparent"
        border.width: selected && pop.byKey ? Math.max(1, Look.px(2)) : 0
        border.color: Look.accent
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
      onMovementStarted: pop.scrolling()
      visible: !card.grid
      x: card.pad
      y: card.bodyY
      width: card.width - card.pad * 2
      height: card.viewH
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      cacheBuffer: 0
      model: pop.view === "list" ? pop.rows.length : 0
      delegate: Rectangle {
        id: line
        required property int index
        readonly property var entry: pop.rows[index] || null
        readonly property bool selected: lineMouse.selected
        width: listView.width
        height: card.rowH
        radius: Style.cornerRadius
        color: selected ? Look.selectedBackground : "transparent"
        border.width: selected && pop.byKey ? Math.max(1, Look.px(2)) : 0
        border.color: Look.accent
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
      readonly property real room: Math.max(0, width - Look.px(18))
      HintButton {
        id: quick
        maxWidth: footer.room / 2
        title: pop.dock.t("folder.quickLook")
        key: pop.dock.t("key.space")
        visible: card.n > 0
        enabled: !!pop.selectedEntry || !!pop.lookEntry
        onClicked: pop.toggleLook()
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
