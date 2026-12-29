import QtQuick

// The apps kept in the dock, the same ones on every workspace. One that is open
// here shows with its windows instead, and is back in its place once it closes.
// Loaded with the first of them. A click starts the app, or goes to it on another
// display; a right click opens its menu; dragged along the row an app changes its
// place, and off the dock it leaves.
DockRow {
  id: row

  required property var dockWindow
  readonly property var dock: dockWindow.dock
  vertical: dockWindow.vertical

  KeyedModel { id: keys }
  readonly property var kept: dock.pins
  onKeptChanged: keys.sync(kept)
  Component.onCompleted: keys.sync(kept)

  // Where the dragged one goes, among those that show.
  readonly property int from: dockWindow.dragPin
  readonly property int to: {
    if (from < 0 || dockWindow.dropsOff) return from
    const p = dockWindow.along(mapFromItem(dockWindow.contentItem, dockWindow.dragAt.x, dockWindow.dragAt.y))
    // The plan is still the one from before the drag, but an app can have opened.
    const count = Math.min(dockWindow.visiblePins, dockWindow.pins.length)
    return Math.max(0, Math.min(count - 1, Math.floor(p / dockWindow.cellSize)))
  }
  function shift(index) {
    if (from < 0) return 0
    if (index === from) return to - from
    if (index > from && index <= to) return -1
    return index < from && index >= to ? 1 : 0
  }

  Repeater {
    model: keys
    delegate: Item {
      id: icon

      required property string key
      // Among those that show, or -1.
      readonly property int place: row.dockWindow.pins.indexOf(key)
      readonly property bool shown: place >= 0 && place < row.dockWindow.visiblePins
      readonly property bool hovered: mouse.containsMouse && shown && !row.dockWindow.dragging
      onHoveredChanged: if (hovered) row.dockWindow.hoverIcon(icon, mouse.Accessible.name); else row.dockWindow.leaveIcon(icon)

      // 0 gone, 1 in place, at the pace of an icon in ui/Section.qml: as an app
      // opens, one trades places with the other and the dock keeps its size.
      property real grow: shown ? 1 : 0
      Behavior on grow {
        enabled: row.dockWindow.animateSections
        NumberAnimation { duration: row.dock.duration(220); easing.type: Easing.OutCubic }
      }
      visible: grow > 0
      enabled: shown
      opacity: grow
      scale: 0.6 + 0.4 * grow
      width: row.vertical ? row.dockWindow.cellWidth : row.dockWindow.cellSize * grow
      height: row.vertical ? row.dockWindow.cellSize * grow : row.dockWindow.cellHeight

      property real moved: shown ? row.shift(place) * row.dockWindow.cellSize : 0
      Behavior on moved {
        // Dropped, it is where it belongs already.
        enabled: row.from >= 0
        NumberAnimation { duration: row.dock.duration(140); easing.type: Easing.OutCubic }
      }
      transform: Translate {
        x: row.vertical ? 0 : icon.moved
        y: row.vertical ? icon.moved : 0
      }

      DockArt {
        dockWindow: row.dockWindow
        hovered: icon.hovered
        opacity: row.from >= 0 && row.from === icon.place ? 0.25 : 1
        SmoothIcon {
          anchors.fill: parent
          pixels: row.dockWindow.pixels
          source: row.dock.iconFor(icon.key)
        }
      }

      LaunchDot {
        dockWindow: row.dockWindow
        launching: row.dock.isLaunching(icon.key)
        readonly property real cross: row.dockWindow.leading ? row.dockWindow.indicatorMargin
          : row.dockWindow.slotSize - row.dockWindow.indicatorMargin - width
        visible: icon.shown && (launching || row.dock.windows.some(function(w) { return w.key === icon.key }))
        x: row.vertical ? cross : Math.round((parent.width - width) / 2)
        y: row.vertical ? Math.round((parent.height - height) / 2) : cross
      }

      IconMouse {
        id: mouse
        dockWindow: row.dockWindow
        Accessible.name: row.dock.nameFor(icon.key)
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        onPicked: row.dock.openPin(icon.key, row.dockWindow.monitorWs)
        onNewWindow: row.dock.launch(icon.key)
        onMenu: row.dockWindow.menus.openPin(icon, icon.key)
        onPickedUp: function(at) { row.dockWindow.startDrag(at, { key: icon.key }) }
      }
    }
  }
}
