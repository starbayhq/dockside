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

  Accessible.role: Accessible.Button
  Accessible.ignored: !enabled
  Accessible.onPressAction: if (visible && enabled && dockWindow.shown && !dockWindow.fitFrozen) picked()

  property point pressAt
  property int pressButton: Qt.NoButton
  property bool moved: false
  function at(event) { return mapToItem(dockWindow.contentItem, event.x, event.y) }

  // The first button owns the gesture. A second one can't end a drag or
  // turn it into a menu or a request for another window.
  onPressed: function(event) {
    // Keep our current grab even if the pointer is still on this icon.
    // Rejecting a second press here also loses the first release.
    if (pressButton !== Qt.NoButton) return
    if (dockWindow.dragging) { event.accepted = false; return }
    pressButton = event.button
    pressAt = Qt.point(event.x, event.y)
    moved = false
  }
  onPositionChanged: function(event) {
    if (pressButton !== Qt.LeftButton || !(pressedButtons & Qt.LeftButton)) return
    if (moved) dockWindow.dragAt = at(event)
    else if (Math.hypot(event.x - pressAt.x, event.y - pressAt.y) > 6) {
      moved = true
      dragged(at(event))
    }
  }
  onReleased: function(event) {
    if (event.button !== pressButton) return
    pressButton = Qt.NoButton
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
    pressButton = Qt.NoButton
    moved = false
  }
  onCanceled: letGo()
  Component.onDestruction: letGo()
}
