import QtQuick

// The pointer on an app or a folder. A press that moves becomes a drag, which
// the dock window carries on; one that doesn't is a click.
MouseArea {
  id: mouse

  required property var dockWindow
  signal picked()
  signal newWindow()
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
    else if (containsMouse && event.button === Qt.MiddleButton) newWindow()
    else if (containsMouse) picked()
    moved = false
  }
  // Its icon went away or lost its place while it was in the hand. Later, as the
  // drag's end lays out the row, which is just changing.
  function letGo() {
    if (moved && dockWindow) Qt.callLater(dockWindow.cancelDrag)
    moved = false
  }
  onCanceled: letGo()
  Component.onDestruction: letGo()
}
