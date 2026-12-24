import QtQuick

// The pointer on an app or a folder. A press that moves becomes a drag, which
// the dock window carries on; one that doesn't is a click.
MouseArea {
  id: mouse

  required property var dockWindow
  signal picked()
  signal menu()
  signal dragged(point at)

  anchors.fill: parent
  hoverEnabled: true
  cursorShape: Qt.PointingHandCursor
  acceptedButtons: Qt.LeftButton | Qt.RightButton

  property point pressAt
  property bool moved: false
  function at(event) { return mapToItem(dockWindow.contentItem, event.x, event.y) }

  onPressed: function(event) { pressAt = Qt.point(event.x, event.y); moved = false }
  onPositionChanged: function(event) {
    if (!(pressedButtons & Qt.LeftButton)) return
    if (moved) dockWindow.dragAt = at(event)
    else if (Math.hypot(event.x - pressAt.x, event.y - pressAt.y) > 6) {
      moved = true
      dragged(at(event))
    }
  }
  onReleased: function(event) {
    if (moved) dockWindow.endDrag(at(event))
    else if (containsMouse && event.button === Qt.RightButton) menu()
    else if (containsMouse) picked()
    moved = false
  }
  onCanceled: { if (moved) dockWindow.cancelDrag(); moved = false }
  // The app closed, or was taken off the dock, with its icon in the hand. Later,
  // as the drag's end lays out the row this icon is just leaving.
  Component.onDestruction: if (moved && dockWindow) Qt.callLater(dockWindow.cancelDrag)
}
