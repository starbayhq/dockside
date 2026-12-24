import QtQuick

// The apps kept in the dock, the same ones on every workspace. Loaded with the
// first of them. A click goes to the app, or starts it; a right click opens its
// menu; dragged along the row an app changes its place, and off the dock it
// leaves.
DockRow {
  id: row

  required property var dockWindow
  readonly property var dock: dockWindow.dock
  vertical: dockWindow.vertical

  KeyedModel { id: keys }
  readonly property var pins: dock.pins
  onPinsChanged: keys.sync(pins)
  Component.onCompleted: keys.sync(pins)

  // Where the dragged one goes, among those that show.
  readonly property int from: dockWindow.dragPin
  readonly property int to: {
    if (from < 0 || dockWindow.dropsOff) return from
    const p = dockWindow.along(mapFromItem(dockWindow.contentItem, dockWindow.dragAt.x, dockWindow.dragAt.y))
    return Math.max(0, Math.min(dockWindow.fit.pins - 1, Math.floor(p / dockWindow.cellSize)))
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
      required property int index
      readonly property var windows: row.dock.windows.filter(function(w) { return w.key === icon.key })
      readonly property bool running: windows.length > 0 || row.dock.minimizedWindows.some(function(w) { return w.key === icon.key })
      readonly property bool hovered: mouse.containsMouse && !row.dockWindow.dragging
      onHoveredChanged: row.dockWindow.hoverIcon(hovered ? icon : null, row.dock.nameFor(key))

      visible: index < row.dockWindow.fit.pins
      width: row.dockWindow.cellWidth
      height: row.dockWindow.cellHeight

      property real moved: row.shift(index) * row.dockWindow.cellSize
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
        opacity: row.from === icon.index ? 0.25 : 1
        SmoothIcon {
          anchors.fill: parent
          pixels: row.dockWindow.pixels
          source: row.dock.iconFor(icon.key)
        }
      }

      // It is open.
      Rectangle {
        readonly property int dot: row.dockWindow.spacing.dot
        readonly property real cross: row.dockWindow.leading ? row.dockWindow.indicatorMargin
          : row.dockWindow.slotSize - row.dockWindow.indicatorMargin - dot
        visible: icon.running
        x: row.vertical ? cross : Math.round((parent.width - dot) / 2)
        y: row.vertical ? Math.round((parent.height - dot) / 2) : cross
        width: dot
        height: dot
        radius: row.dock.radius > 0 ? dot / 2 : 0
        color: row.dock.ink.text
      }

      IconMouse {
        id: mouse
        dockWindow: row.dockWindow
        onPicked: row.dock.openPin(icon.key, row.dockWindow.monitorWs)
        onMenu: row.dockWindow.menus.openPin(icon, icon.key)
        onDragged: function(at) { row.dockWindow.startDrag(at, icon.key, -1, -1, icon.index) }
      }
    }
  }
}
