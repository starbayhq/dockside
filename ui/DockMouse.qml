import QtQuick

// One press owns the gesture, even before the drag threshold. Rejecting
// a second button would also lose the release of the first one.
MouseArea {
  id: mouse

  required property var dockWindow
  signal picked()
  signal menu()
  signal newWindow()
  signal dragged(point at, bool first)
  signal dropped(point at)

  anchors.fill: parent
  hoverEnabled: true
  cursorShape: Qt.PointingHandCursor
  acceptedButtons: Qt.LeftButton | Qt.RightButton

  property int pressButton: Qt.NoButton
  property bool moved: false
  property point pressAt
  // A workspace label can slide during the press. Measure it in the
  // panel, but keep the threshold local for fixed buttons and icons.
  property Item pressSpace: mouse
  function farEnough(distance) { return distance > 6 }

  onPressed: function(event) {
    if (pressButton !== Qt.NoButton) return
    if (dockWindow.dragging) { event.accepted = false; return }
    pressButton = event.button
    pressAt = mapToItem(pressSpace, event.x, event.y)
    moved = false
  }
  onPositionChanged: function(event) {
    if (pressButton !== Qt.LeftButton || !(pressedButtons & Qt.LeftButton) || dockWindow.obscured) return
    const first = !moved
    if (first) {
      const p = mapToItem(pressSpace, event.x, event.y)
      if (!mouse.farEnough(Math.hypot(p.x - pressAt.x, p.y - pressAt.y))) return
      moved = true
    }
    dragged(mapToItem(dockWindow.contentItem, event.x, event.y), first)
  }
  onReleased: function(event) {
    if (event.button !== pressButton) return
    pressButton = Qt.NoButton
    if (moved) dropped(mapToItem(dockWindow.contentItem, event.x, event.y))
    else if (containsMouse && event.button === Qt.RightButton) menu()
    else if (containsMouse && event.button === Qt.MiddleButton) newWindow()
    else if (containsMouse) picked()
    moved = false
  }
  onCanceled: pressButton = Qt.NoButton
}
